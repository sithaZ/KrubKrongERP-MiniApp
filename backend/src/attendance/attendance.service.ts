import * as crypto from 'crypto';
import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
  OnModuleInit,
} from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model, Types } from 'mongoose';
import { Attendance, AttendanceStatus } from './attendance.entity';
import { CheckInDto } from './dto/check-in.dto';
import { CheckOutDto } from './dto/check-out.dto';
import { UpdateAttendanceDto } from './dto/update-attendance.dto';
import { CreateShiftDto } from './dto/create-shift.dto';
import { UpdateShiftDto } from './dto/update-shift.dto';
import { AssignShiftDto } from './dto/assign-shift.dto';
import { Employee } from '../employees/employee.entity';
import { ShopSettings } from './shop-settings.entity';
import { Shift } from './shift.entity';
import { Role } from '../common/enums/role.enum';
import { normalizeRole } from '../common/utils/role.utils';

type RequestUser = {
  userId: string;
  role?: string;
  companyId?: string | null;
};

const DEFAULT_SHIFT = {
  shiftName: 'Standard Day Shift',
  startTime: '08:00',
  endTime: '17:00',
  gracePeriodMinutes: 15,
  breakMinutes: 60,
  isActive: true,
};

@Injectable()
export class AttendanceService implements OnModuleInit {
  constructor(
    @InjectModel(Attendance.name)
    private attendanceModel: Model<Attendance>,
    @InjectModel(Employee.name)
    private employeeModel: Model<Employee>,
    @InjectModel(ShopSettings.name)
    private shopSettingsModel: Model<ShopSettings>,
    @InjectModel(Shift.name)
    private shiftModel: Model<Shift>,
  ) {}

  async onModuleInit() {
    try {
      const indexes = await this.shopSettingsModel.collection.indexes();
      const obsoleteShopNameIndex = indexes.find(
        (index) => index.name === 'shopName_1' && index.unique,
      );

      if (obsoleteShopNameIndex) {
        await this.shopSettingsModel.collection.dropIndex('shopName_1');
        console.log(
          'Dropped obsolete unique index shopName_1 from shopsettings collection.',
        );
      }
    } catch (error) {
      console.warn(
        'Unable to verify or drop obsolete shopsettings index:',
        error,
      );
    }
  }

  private getNormalizedRole(user: RequestUser) {
    return normalizeRole(user.role);
  }

  private toObjectId(value?: string | Types.ObjectId | null) {
    if (!value) return undefined;
    if (value instanceof Types.ObjectId) return value;
    if (!Types.ObjectId.isValid(value)) return undefined;
    return new Types.ObjectId(value);
  }

  private async getLegacyShopSettings() {
    return this.shopSettingsModel.findOne({
      $or: [{ companyId: { $exists: false } }, { companyId: null }],
    });
  }

  private async findShopSettingsForCompany(companyId?: string | Types.ObjectId | null) {
    const resolvedCompanyId = this.toObjectId(companyId);
    if (resolvedCompanyId) {
      const scoped = await this.shopSettingsModel.findOne({
        companyId: resolvedCompanyId,
      });
      if (scoped) {
        return scoped;
      }
    }

    return this.getLegacyShopSettings();
  }

  private async ensureShopSettingsForCompany(companyId?: string | Types.ObjectId | null) {
    const resolvedCompanyId = this.toObjectId(companyId);
    const existing = await this.findShopSettingsForCompany(resolvedCompanyId);
    if (existing) {
      if (resolvedCompanyId && !existing.companyId) {
        const alreadyCloned = await this.shopSettingsModel.findOne({
          companyId: resolvedCompanyId,
        });
        if (alreadyCloned) {
          return alreadyCloned;
        }

        const clonedSettings = new this.shopSettingsModel({
          shopName: existing.shopName,
          companyId: resolvedCompanyId,
          coordinates: existing.coordinates,
          radius: existing.radius,
          secretKey: existing.secretKey,
          ownerId: existing.ownerId,
          allowManagerSelfAttendance: existing.allowManagerSelfAttendance,
          allowStaffSelfAttendance: existing.allowStaffSelfAttendance,
        });
        await clonedSettings.save();
        return clonedSettings;
      }
      return existing;
    }

    const settings = new this.shopSettingsModel({
      shopName: resolvedCompanyId
        ? `Default Shop ${resolvedCompanyId.toString().slice(-6)}`
        : 'Default Shop',
      companyId: resolvedCompanyId,
      coordinates: { lat: 0, lng: 0 },
      radius: 50,
      secretKey: 'krobkrong_secret_123',
      ownerId: 'system',
    });
    await settings.save();
    return settings;
  }

  private buildAttendanceFilter(currentUser: RequestUser) {
    const normalizedRole = this.getNormalizedRole(currentUser);

    if (normalizedRole === Role.MANAGER) {
      if (!currentUser.companyId) {
        if (currentUser.role?.toUpperCase() === 'ADMIN') return {};
        throw new ForbiddenException('Manager account is missing company access');
      }

      return {
        companyId: new Types.ObjectId(currentUser.companyId),
      };
    }

    return null;
  }

  private async resolveCurrentEmployee(currentUser: RequestUser) {
    const employee = await this.employeeModel.findOne({
      userId: new Types.ObjectId(currentUser.userId),
    });

    if (!employee) {
      throw new NotFoundException(
        'Employee profile not found for the current account',
      );
    }

    return employee;
  }

  private async findAccessibleEmployee(employeeId: string, currentUser: RequestUser) {
    const normalizedRole = this.getNormalizedRole(currentUser);
    let employee = await this.employeeModel.findById(employeeId);

    if (!employee) {
      employee = await this.employeeModel.findOne({
        userId: new Types.ObjectId(employeeId),
      });
    }

    if (!employee || !employee.isActive) {
      throw new NotFoundException(
        'Active employee record not found. Please ensure you are registered as an employee.',
      );
    }

    // Admins and owners bypass company restriction
    if (normalizedRole === Role.OWNER || currentUser.role?.toUpperCase() === 'ADMIN' || currentUser.role?.toUpperCase() === 'OWNER') {
      return employee;
    }

    if (normalizedRole === Role.MANAGER) {
      if (
        !currentUser.companyId ||
        employee.companyId?.toString() !== currentUser.companyId
      ) {
        throw new ForbiddenException('You cannot access another company\'s attendance data');
      }

      return employee;
    }

    if (employee.userId?.toString() !== currentUser.userId) {
      throw new ForbiddenException('You can only access your own attendance data');
    }

    return employee;
  }

  private getTodayString(date = new Date()) {
    return new Intl.DateTimeFormat('en-CA', {
      timeZone: 'Asia/Phnom_Penh',
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
    }).format(date);
  }

  private parseTime(timeStr: string, baseDate: Date): Date {
    const dateStr = this.getTodayString(baseDate);
    return new Date(`${dateStr}T${timeStr}:00.000+07:00`);
  }

  private calculateDistance(lat1: number, lon1: number, lat2: number, lon2: number): number {
    const R = 6371e3; // Earth radius in meters
    const φ1 = (lat1 * Math.PI) / 180;
    const φ2 = (lat2 * Math.PI) / 180;
    const Δφ = ((lat2 - lat1) * Math.PI) / 180;
    const Δλ = ((lon2 - lon1) * Math.PI) / 180;

    const a = Math.sin(Δφ / 2) * Math.sin(Δφ / 2) +
              Math.cos(φ1) * Math.cos(φ2) *
              Math.sin(Δλ / 2) * Math.sin(Δλ / 2);
    const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));

    return R * c; // Distance in meters
  }

  // ───────────────────────────────────────────────────────────────────────────
  // SHIFT MANAGEMENT METHODS
  // ───────────────────────────────────────────────────────────────────────────
  async createShift(dto: CreateShiftDto) {
    const newShift = new this.shiftModel(dto);
    return newShift.save();
  }

  async findAllShifts() {
    let shifts = await this.shiftModel.find().exec();
    if (!shifts || shifts.length === 0) {
      const defaultMorning = await this.shiftModel.create({
        shiftName: 'Morning Shift',
        startTime: '08:00',
        endTime: '17:00',
        gracePeriodMinutes: 15,
        isActive: true,
      });
      const defaultEvening = await this.shiftModel.create({
        shiftName: 'Evening Shift',
        startTime: '16:00',
        endTime: '01:00',
        gracePeriodMinutes: 15,
        isActive: true,
      });
      shifts = [defaultMorning, defaultEvening];
    }
    return shifts;
  }

  async findShiftById(id: string) {
    const shift = await this.shiftModel.findById(id).exec();
    if (!shift) {
      throw new NotFoundException(`Shift with ID ${id} not found`);
    }
    return shift;
  }

  async updateShift(id: string, dto: UpdateShiftDto) {
    const shift = await this.shiftModel.findByIdAndUpdate(id, dto, { new: true }).exec();
    if (!shift) {
      throw new NotFoundException(`Shift with ID ${id} not found`);
    }
    return shift;
  }

  async assignShift(dto: AssignShiftDto) {
    const employee = await this.employeeModel.findById(dto.employeeId);
    if (!employee) {
      throw new NotFoundException(`Employee with ID ${dto.employeeId} not found`);
    }

    const shift = await this.shiftModel.findById(dto.shiftId);
    if (!shift) {
      throw new NotFoundException(`Shift with ID ${dto.shiftId} not found`);
    }

    employee.shiftId = new Types.ObjectId(shift.id);
    return employee.save();
  }

  // ───────────────────────────────────────────────────────────────────────────
  // ATTENDANCE RECORDING METHODS
  // ───────────────────────────────────────────────────────────────────────────
  async checkIn(dto: CheckInDto, currentUser: RequestUser) {
    // Resolve employeeId using staffId if employeeId was not provided
    const targetId = dto.staffId || dto.employeeId;
    if (!targetId) {
      throw new BadRequestException('staffId or employeeId is required to check in');
    }

    const employee = await this.findAccessibleEmployee(targetId, currentUser);
    const settings = await this.getShopSettingsForCompany(employee.companyId);
    let locationStatus: 'on_site' | 'remote' | 'unknown' = 'unknown';

    if (dto.selfCheckIn) {
      // ── SELF-ATTENDANCE FLOW ──
      // Validate that the owner has enabled self-attendance for this role
      const normalizedRole = this.getNormalizedRole(currentUser);
      const isManagerRole = normalizedRole === Role.MANAGER;
      const isStaffRole = normalizedRole === Role.EMPLOYEE;

      if (isManagerRole && !settings?.allowManagerSelfAttendance) {
        throw new ForbiddenException('Self-attendance is not enabled for managers. Please ask the shop owner to enable it in Settings.');
      }
      if (isStaffRole && !settings?.allowStaffSelfAttendance) {
        throw new ForbiddenException('Self-attendance is not enabled for staff. Please ask the shop owner to enable it in Settings.');
      }

      // GPS location is STILL required for self-attendance
      if (!dto.lat || !dto.lng) {
        throw new BadRequestException('GPS location is required for self-attendance. Please enable location services.');
      }

      if (settings) {
        const distance = this.calculateDistance(dto.lat, dto.lng, settings.coordinates.lat, settings.coordinates.lng);
        console.log(`Self Check-In: Client location: (${dto.lat}, ${dto.lng}), Pinned Shop: (${settings.coordinates.lat}, ${settings.coordinates.lng}), Calculated Distance: ${Math.round(distance)}m, Allowed Radius: ${settings.radius}m`);
        if (distance > settings.radius) {
          throw new BadRequestException(`You are currently too far from the shop (${Math.round(distance)}m). Please move closer (within ${settings.radius}m) to check in!`);
        }
        locationStatus = 'on_site';
      }
    } else {
      // ── STANDARD QR-BASED FLOW ──
      if (settings) {
        if (dto.qrToken) {
          // 1. Fallback check for the raw secretKey
          const isLegacy = dto.qrToken === settings.secretKey;
          let isValid = isLegacy;

          // 2. Check if it's the timestamp-embedded token (format: hash|timestamp)
          if (!isValid && dto.qrToken.includes('|')) {
            const parts = dto.qrToken.split('|');
            if (parts.length === 2) {
              const clientHash = parts[0];
              const clientTimestamp = parseInt(parts[1], 10);
              
              if (!isNaN(clientTimestamp)) {
                const nowSeconds = Math.floor(Date.now() / 1000);
                const age = nowSeconds - clientTimestamp;
                console.log(`QR Token Verification: Server Time = ${nowSeconds}, Token Time = ${clientTimestamp}, Age Diff = ${age}s (Allowed: -900s to 900s)`);
                
                // Allow a window of 15 minutes in either direction to account for client-server clock skew and 10-minute rotation cycle
                if (age >= -900 && age <= 900) {
                  const expected = crypto
                    .createHash('sha256')
                    .update(`${settings.secretKey}:${clientTimestamp}`)
                    .digest('hex');
                  
                  if (clientHash === expected) {
                    isValid = true;
                    console.log('QR Token hash matched successfully.');
                  } else {
                    console.log('QR Token hash mismatch. Client sent: ' + clientHash + ', expected: ' + expected);
                  }
                } else {
                  console.log(`QR Token rejected: Age difference ${age}s is outside the allowed 15 minutes window.`);
                }
              }
            }
          }

          // 3. Fallback to standard timeBlock-based TOTP hash (for absolute rotation compatibility)
          if (!isValid) {
            const timeBlock = Math.floor(Date.now() / 1000 / 30);
            
            const expectedCurrent = crypto
              .createHash('sha256')
              .update(`${settings.secretKey}:${timeBlock}`)
              .digest('hex');

            const expectedPrev = crypto
              .createHash('sha256')
              .update(`${settings.secretKey}:${timeBlock - 1}`)
              .digest('hex');

            const expectedNext = crypto
              .createHash('sha256')
              .update(`${settings.secretKey}:${timeBlock + 1}`)
              .digest('hex');

            if (
              dto.qrToken === expectedCurrent ||
              dto.qrToken === expectedPrev ||
              dto.qrToken === expectedNext
            ) {
              isValid = true;
            }
          }

          if (!isValid) {
            throw new BadRequestException('The scanned QR code is expired or invalid. Please scan the newly generated QR code!');
          }
        } else {
          throw new BadRequestException('QR token is required for standard check in');
        }

        if (dto.lat && dto.lng) {
          const distance = this.calculateDistance(dto.lat, dto.lng, settings.coordinates.lat, settings.coordinates.lng);
          console.log(`QR Check-In: Client location: (${dto.lat}, ${dto.lng}), Pinned Shop: (${settings.coordinates.lat}, ${settings.coordinates.lng}), Calculated Distance: ${Math.round(distance)}m, Allowed Radius: ${settings.radius}m`);
          if (distance > settings.radius) {
            throw new BadRequestException(`You are currently too far from the shop (${Math.round(distance)}m). Please move closer (within ${settings.radius}m) to check in!`);
          }
          locationStatus = 'on_site';
        }
      }
    }

    const now = new Date();
    const attendanceDate = this.getTodayString(now);

    // Prevent future attendance records (if system clock is somehow skewed or client injects future dates)
    const todayStr = this.getTodayString();
    if (attendanceDate > todayStr) {
      throw new BadRequestException('Cannot record attendance in the future');
    }

    // Prevent check-in on scheduled day off
    if (employee.specificDatesOff && employee.specificDatesOff.includes(attendanceDate)) {
      throw new BadRequestException('Today is your scheduled Day Off. No attendance check-in is required!');
    }

    // Prevent double check-in per day
    const existing = await this.attendanceModel.findOne({
      staffId: employee._id,
      attendanceDate,
    });

    if (existing) {
      throw new BadRequestException('You have already checked in for today. Have a great workday!');
    }

    // Resolve shift info (Assigned shift or Default shift)
    let shift: any = DEFAULT_SHIFT;
    if (employee.shiftId) {
      const assignedShift = await this.shiftModel.findById(employee.shiftId);
      if (assignedShift && assignedShift.isActive) {
        shift = assignedShift;
      }
    }

    // Calculate lateness based on employee's custom start time (if set) or shift start time
    const effectiveStartTimeStr = employee.customStartTime || shift.startTime;
    const effectiveStartTime = this.parseTime(effectiveStartTimeStr, now);
    const graceLimit = new Date(effectiveStartTime.getTime() + shift.gracePeriodMinutes * 60 * 1000);
    
    let lateMinutes = 0;
    let attendanceStatus = AttendanceStatus.PRESENT;

    if (now > graceLimit) {
      lateMinutes = Math.round((now.getTime() - effectiveStartTime.getTime()) / (60 * 1000));
      attendanceStatus = AttendanceStatus.LATE;
    }

    const attendance = new this.attendanceModel({
      employeeId: employee._id,
      staffId: employee._id,
      companyId: employee.companyId,
      workDate: attendanceDate,
      attendanceDate,
      checkIn: now,
      checkInTime: now,
      checkInLocation: dto.lat && dto.lng ? { lat: dto.lat, lng: dto.lng } : undefined,
      locationStatus,
      status: lateMinutes > 0 ? 'late' : 'present',
      attendanceStatus,
      lateMinutes,
      note: dto.note ?? '',
      source: dto.selfCheckIn ? 'mobile' : (dto.qrToken ? 'qr' : 'mobile'),
    });

    return attendance.save();
  }

  async checkOut(dto: CheckOutDto, currentUser: RequestUser) {
    const targetId = dto.staffId || dto.employeeId;
    if (!targetId) {
      throw new BadRequestException('staffId or employeeId is required to check out');
    }

    const employee = await this.findAccessibleEmployee(targetId, currentUser);
    const settings = await this.getShopSettingsForCompany(employee.companyId);
    
    if (settings && dto.lat && dto.lng) {
      const distance = this.calculateDistance(dto.lat, dto.lng, settings.coordinates.lat, settings.coordinates.lng);
      console.log(`Check-Out: Client location: (${dto.lat}, ${dto.lng}), Pinned Shop: (${settings.coordinates.lat}, ${settings.coordinates.lng}), Calculated Distance: ${Math.round(distance)}m, Allowed Radius: ${settings.radius}m`);
      if (distance > settings.radius) {
        throw new BadRequestException(`You are currently too far from the shop (${Math.round(distance)}m) to check out. Please move closer (within ${settings.radius}m)!`);
      }
    }

    const now = new Date();
    const attendanceDate = this.getTodayString(now);

    // Also compute yesterday's date string for cross-midnight night shifts
    // (e.g. staff checked in at 17:00 on day N, checks out at 01:00 on day N+1)
    const yesterdayDate = this.getTodayString(new Date(now.getTime() - 24 * 60 * 60 * 1000));

    let attendance = await this.attendanceModel.findOne({
      $or: [
        { staffId: employee._id, attendanceDate },
        { staffId: employee._id, workDate: attendanceDate },
        { employeeId: employee._id, attendanceDate },
        { employeeId: employee._id, workDate: attendanceDate },
      ]
    });

    // If no record for today, check if there's an OPEN record from yesterday
    // (checked in but not yet checked out — typical for night shifts crossing midnight)
    if (!attendance) {
      attendance = await this.attendanceModel.findOne({
        $or: [
          { staffId: employee._id, attendanceDate: yesterdayDate, checkOutTime: null, checkOut: null },
          { staffId: employee._id, workDate: yesterdayDate, checkOutTime: null, checkOut: null },
          { employeeId: employee._id, attendanceDate: yesterdayDate, checkOutTime: null, checkOut: null },
          { employeeId: employee._id, workDate: yesterdayDate, checkOutTime: null, checkOut: null },
        ]
      });
    }

    if (!attendance) {
      throw new NotFoundException("We couldn't find a check-in record for you today. Please check in first before checking out!");
    }

    // Self-healing legacy fields normalization
    if (!attendance.checkInTime && attendance.checkIn) {
      attendance.checkInTime = attendance.checkIn;
    }
    if (!attendance.staffId && attendance.employeeId) {
      attendance.staffId = attendance.employeeId;
    }
    if (!attendance.attendanceDate && attendance.workDate) {
      attendance.attendanceDate = attendance.workDate;
    }

    if (attendance.checkOutTime || attendance.checkOut) {
      throw new BadRequestException('You have already checked out for today. Have a restful evening!');
    }

    if (!attendance.checkInTime) {
      throw new BadRequestException('Cannot check out: missing check-in time record');
    }

    // Resolve shift info (Assigned shift or Default shift)
    let shift: any = DEFAULT_SHIFT;
    if (employee.shiftId) {
      const assignedShift = await this.shiftModel.findById(employee.shiftId);
      if (assignedShift && assignedShift.isActive) {
        shift = assignedShift;
      }
    }

    // Shift limits
    const shiftStartTime = this.parseTime(shift.startTime, attendance.checkInTime);
    const shiftEndTime = this.parseTime(shift.endTime, now);

    // Calculate worked hours (less break)
    const diffMs = now.getTime() - attendance.checkInTime.getTime();
    const totalHours = Math.max(0, diffMs / (1000 * 60 * 60));
    const breakHours = (shift.breakMinutes || 0) / 60;
    const netWorkedHours = Math.max(0, totalHours - breakHours);

    // Shift regular scheduled duration
    const shiftDurationMs = shiftEndTime.getTime() - shiftStartTime.getTime();
    const shiftDurationHours = Math.max(0, (shiftDurationMs / (1000 * 60 * 60)) - breakHours);

    // Work Hours (capped to standard shift duration) and Overtime Hours (extra hours)
    const workHours = Number(Math.min(netWorkedHours, shiftDurationHours).toFixed(2));
    const overtimeHours = Number(Math.max(0, netWorkedHours - shiftDurationHours).toFixed(2));

    // Calculate early leave minutes
    let earlyLeaveMinutes = 0;
    if (now < shiftEndTime) {
      earlyLeaveMinutes = Math.round((shiftEndTime.getTime() - now.getTime()) / (60 * 1000));
    }

    // Check if worked hours was too short to be considered half-day
    let finalStatus = attendance.status;
    let finalAttendanceStatus = attendance.attendanceStatus;

    if (netWorkedHours < shiftDurationHours / 2) {
      finalStatus = 'half_day';
      finalAttendanceStatus = AttendanceStatus.HALF_DAY;
    }

    attendance.checkOut = now;
    attendance.checkOutTime = now;
    attendance.checkOutLocation = dto.lat && dto.lng ? { lat: dto.lat, lng: dto.lng } : undefined;
    
    // Fill both old and new properties
    attendance.workedHours = workHours;
    attendance.workHours = workHours;
    attendance.overtimeHours = overtimeHours;
    attendance.earlyLeaveMinutes = earlyLeaveMinutes;
    attendance.status = finalStatus;
    attendance.attendanceStatus = finalAttendanceStatus;

    if (dto.note) {
      attendance.note = dto.note;
    }

    return attendance.save();
  }

  async getMyToday(currentUser: RequestUser) {
    const employee = await this.resolveCurrentEmployee(currentUser);
    const today = this.getTodayString();
    const isDayOff = employee.specificDatesOff && employee.specificDatesOff.includes(today);

    const record = await this.attendanceModel.findOne({
      staffId: employee._id,
      attendanceDate: today,
    });

    if (!record) {
      if (isDayOff) {
        return {
          checkedIn: false,
          isDayOff: true,
          status: 'day_off',
          attendanceStatus: AttendanceStatus.DAY_OFF,
          note: 'Scheduled Day Off',
        };
      }
      return { checkedIn: false, attendanceStatus: AttendanceStatus.ABSENT };
    }

    return record;
  }

  async getMe(currentUser: RequestUser) {
    const employee = await this.resolveCurrentEmployee(currentUser);
    return this.attendanceModel
      .find({ staffId: employee._id })
      .sort({ attendanceDate: -1, createdAt: -1 })
      .exec();
  }

  // ───────────────────────────────────────────────────────────────────────────
  // MANAGEMENT METHODS
  // ───────────────────────────────────────────────────────────────────────────
  async findAll(query: any, currentUser: RequestUser) {
    const normalizedRole = this.getNormalizedRole(currentUser);
    const filter: any = {};

    const isOwnerOrAdmin =
      currentUser.role?.toUpperCase() === 'OWNER' ||
      currentUser.role?.toUpperCase() === 'ADMIN';

    // RBAC check
    if (normalizedRole === Role.MANAGER && !isOwnerOrAdmin) {
      if (!currentUser.companyId) {
        throw new ForbiddenException('Manager account is missing company access');
      }
      filter.companyId = new Types.ObjectId(currentUser.companyId);
    } else if (!isOwnerOrAdmin) {
      throw new ForbiddenException('Only managers and owners can access global attendance records');
    }

    // Apply date filters
    if (query.date) {
      filter.attendanceDate = query.date;
    } else if (query.startDate || query.endDate) {
      // Date range filter (used by web_admin dashboard)
      filter.attendanceDate = {};
      if (query.startDate) filter.attendanceDate.$gte = query.startDate;
      if (query.endDate) filter.attendanceDate.$lte = query.endDate;
    }

    if (query.staff) {
      filter.staffId = new Types.ObjectId(query.staff);
    }

    if (query.status) {
      filter.attendanceStatus = query.status;
    }

    if (query.department) {
      const deptEmployees = await this.employeeModel.find({ department: query.department }, '_id');
      const ids = deptEmployees.map(e => e._id);
      filter.staffId = { $in: ids };
    }

    return this.attendanceModel
      .find(filter)
      .sort({ attendanceDate: -1, createdAt: -1 })
      .populate({
        path: 'staffId',
        populate: { path: 'shiftId' },
      })
      .populate({
        path: 'employeeId',
        populate: { path: 'shiftId' },
      })
      .exec();
  }

  async findOne(id: string, currentUser: RequestUser) {
    const attendance = await this.attendanceModel
      .findById(id)
      .populate({
        path: 'staffId',
        populate: { path: 'shiftId' },
      })
      .exec();
    if (!attendance) {
      throw new NotFoundException(`Attendance with ID ${id} not found`);
    }

    const employee = await this.employeeModel.findById(attendance.staffId);
    if (employee) {
      await this.findAccessibleEmployee(employee._id.toString(), currentUser);
    }

    return attendance;
  }

  async findByStaff(staffId: string, currentUser: RequestUser) {
    const employee = await this.findAccessibleEmployee(staffId, currentUser);
    return this.attendanceModel
      .find({ staffId: employee._id })
      .sort({ attendanceDate: -1, createdAt: -1 })
      .populate({
        path: 'staffId',
        populate: { path: 'shiftId' },
      })
      .exec();
  }

  async update(id: string, dto: UpdateAttendanceDto, currentUser: RequestUser) {
    const userRole = currentUser.role?.toUpperCase();
    const normalizedRole = this.getNormalizedRole(currentUser);
    if (userRole !== 'OWNER' && userRole !== 'ADMIN' && normalizedRole !== Role.MANAGER) {
      throw new ForbiddenException('Only owners, admins, and managers are allowed to edit or record manual attendance');
    }

    const attendance = await this.attendanceModel.findById(id);
    if (!attendance) {
      throw new NotFoundException('Attendance not found');
    }

    const targetStaffId = attendance.staffId || attendance.employeeId;
    const employee = await this.employeeModel.findById(targetStaffId);
    if (!employee) {
      throw new NotFoundException('Employee associated with this attendance not found');
    }

    // RBAC: check if manager/owner has access to this employee
    await this.findAccessibleEmployee(employee._id.toString(), currentUser);

    // Self-healing legacy fields normalization
    if (!attendance.checkInTime && attendance.checkIn) {
      attendance.checkInTime = attendance.checkIn;
    }
    if (!attendance.checkOutTime && attendance.checkOut) {
      attendance.checkOutTime = attendance.checkOut;
    }
    if (!attendance.staffId && attendance.employeeId) {
      attendance.staffId = attendance.employeeId;
    }
    if (!attendance.attendanceDate && attendance.workDate) {
      attendance.attendanceDate = attendance.workDate;
    }

    const oldCheckIn = attendance.checkInTime;
    const oldCheckOut = attendance.checkOutTime;
    const oldStatus = attendance.attendanceStatus;

    const now = new Date();

    if (dto.attendanceDate) {
      // Prevent future dates
      const todayStr = this.getTodayString();
      if (dto.attendanceDate > todayStr) {
        throw new BadRequestException('Cannot record attendance in the future');
      }
      attendance.workDate = dto.attendanceDate;
      attendance.attendanceDate = dto.attendanceDate;
    }

    if (dto.checkIn || dto.checkInTime) {
      const checkInDate = new Date((dto.checkInTime || dto.checkIn)!);
      attendance.checkIn = checkInDate;
      attendance.checkInTime = checkInDate;
    }

    if (dto.checkOut || dto.checkOutTime) {
      const checkOutDate = new Date((dto.checkOutTime || dto.checkOut)!);
      attendance.checkOut = checkOutDate;
      attendance.checkOutTime = checkOutDate;
    }

    // Central calculations if check-in or check-out was corrected
    if (dto.checkInTime || dto.checkIn || dto.checkOutTime || dto.checkOut) {
      let shift: any = DEFAULT_SHIFT;
      if (employee.shiftId) {
        const assignedShift = await this.shiftModel.findById(employee.shiftId);
        if (assignedShift && assignedShift.isActive) {
          shift = assignedShift;
        }
      }

      if (attendance.checkInTime) {
        // Use employee's custom start time if set, otherwise fall back to shift start time
        const effectiveStartTimeStr = employee.customStartTime || shift.startTime;
        const effectiveStartTime = this.parseTime(effectiveStartTimeStr, attendance.checkInTime);
        const graceLimit = new Date(effectiveStartTime.getTime() + shift.gracePeriodMinutes * 60 * 1000);
        
        if (attendance.checkInTime > graceLimit) {
          attendance.lateMinutes = Math.round((attendance.checkInTime.getTime() - effectiveStartTime.getTime()) / (60 * 1000));
        } else {
          attendance.lateMinutes = 0;
        }
      }

      if (attendance.checkInTime && attendance.checkOutTime) {
        const shiftStartTime = this.parseTime(shift.startTime, attendance.checkInTime);
        const shiftEndTime = this.parseTime(shift.endTime, attendance.checkOutTime);

        const diffMs = attendance.checkOutTime.getTime() - attendance.checkInTime.getTime();
        const totalHours = Math.max(0, diffMs / (1000 * 60 * 60));
        const breakHours = (shift.breakMinutes || 0) / 60;
        const netWorkedHours = Math.max(0, totalHours - breakHours);

        const shiftDurationMs = shiftEndTime.getTime() - shiftStartTime.getTime();
        const shiftDurationHours = Math.max(0, (shiftDurationMs / (1000 * 60 * 60)) - breakHours);

        attendance.workHours = Number(Math.min(netWorkedHours, shiftDurationHours).toFixed(2));
        attendance.workedHours = attendance.workHours;
        attendance.overtimeHours = Number(Math.max(0, netWorkedHours - shiftDurationHours).toFixed(2));

        if (attendance.checkOutTime < shiftEndTime) {
          attendance.earlyLeaveMinutes = Math.round((shiftEndTime.getTime() - attendance.checkOutTime.getTime()) / (60 * 1000));
        } else {
          attendance.earlyLeaveMinutes = 0;
        }
      }
    }

    // Direct DTO overrides if specifically passed by manager.
    // IMPORTANT: When a manager explicitly picks a status, it MUST be respected.
    // The manager's explicit choice always wins over auto-calculated lateMinutes.
    if (dto.attendanceStatus) {
      // Manager explicitly chose this status — apply it directly
      attendance.attendanceStatus = dto.attendanceStatus as AttendanceStatus;
      switch (dto.attendanceStatus) {
        case AttendanceStatus.PRESENT:
          attendance.status = 'present';
          // Manager overrode to PRESENT, so clear late minutes
          attendance.lateMinutes = 0;
          break;
        case AttendanceStatus.ABSENT:
          attendance.status = 'absent';
          break;
        case AttendanceStatus.HALF_DAY:
          attendance.status = 'half_day';
          break;
        case AttendanceStatus.LATE:
          attendance.status = 'late';
          break;
        case AttendanceStatus.LEAVE:
          attendance.status = 'present'; // no legacy equivalent
          break;
        case AttendanceStatus.HOLIDAY:
          attendance.status = 'present'; // no legacy equivalent
          break;
        default:
          attendance.status = 'present';
      }
    } else if (dto.status) {
      // Legacy status field — also respect manager's explicit choice
      attendance.status = dto.status;
      switch (dto.status) {
        case 'present':
          attendance.attendanceStatus = AttendanceStatus.PRESENT;
          attendance.lateMinutes = 0;
          break;
        case 'absent':
          attendance.attendanceStatus = AttendanceStatus.ABSENT;
          break;
        case 'half_day':
          attendance.attendanceStatus = AttendanceStatus.HALF_DAY;
          break;
        case 'late':
          attendance.attendanceStatus = AttendanceStatus.LATE;
          break;
        default:
          attendance.attendanceStatus = AttendanceStatus.PRESENT;
      }
    } else {
      // No explicit status in DTO — auto-resolve from recalculated lateMinutes
      if (attendance.lateMinutes > 0 && (attendance.status === 'present' || attendance.attendanceStatus === AttendanceStatus.PRESENT)) {
        attendance.status = 'late';
        attendance.attendanceStatus = AttendanceStatus.LATE;
      }
    }

    if (typeof dto.workHours === 'number') {
      attendance.workHours = dto.workHours;
      attendance.workedHours = dto.workHours;
    } else if (typeof dto.workedHours === 'number') {
      attendance.workedHours = dto.workedHours;
      attendance.workHours = dto.workedHours;
    }

    if (typeof dto.overtimeHours === 'number') {
      attendance.overtimeHours = dto.overtimeHours;
    }

    if (typeof dto.lateMinutes === 'number') {
      attendance.lateMinutes = dto.lateMinutes;
    }

    if (typeof dto.earlyLeaveMinutes === 'number') {
      attendance.earlyLeaveMinutes = dto.earlyLeaveMinutes;
    }

    if (dto.note !== undefined) {
      attendance.note = dto.note;
    }

    const isChanged =
      (dto.checkInTime && dto.checkInTime !== oldCheckIn?.toISOString()) ||
      (dto.checkOutTime && dto.checkOutTime !== oldCheckOut?.toISOString()) ||
      (dto.attendanceStatus && dto.attendanceStatus !== oldStatus);

    if (isChanged) {
      if (!attendance.correctionHistory) {
        attendance.correctionHistory = [];
      }
      attendance.correctionHistory.push({
        correctedBy: new Types.ObjectId(currentUser.userId),
        correctedAt: new Date(),
        oldCheckIn,
        newCheckIn: attendance.checkInTime,
        oldCheckOut,
        newCheckOut: attendance.checkOutTime,
        oldStatus,
        newStatus: attendance.attendanceStatus,
        reason: dto.note || 'Manual manager correction',
      });
      attendance.source = 'manual';
    }

    return attendance.save();
  }

  async remove(id: string, currentUser: RequestUser) {
    const normalizedRole = this.getNormalizedRole(currentUser);
    const isOwnerOrAdmin =
      currentUser.role?.toUpperCase() === 'OWNER' ||
      currentUser.role?.toUpperCase() === 'ADMIN';

    if (normalizedRole === Role.MANAGER && !isOwnerOrAdmin && !currentUser.companyId) {
      throw new ForbiddenException('Manager account is missing company access');
    } else if (!isOwnerOrAdmin && normalizedRole !== Role.MANAGER) {
      throw new ForbiddenException('Only owners, admins, and managers can remove attendance records');
    }

    const attendance = await this.attendanceModel.findById(id);
    if (!attendance) {
      throw new NotFoundException(`Attendance record with ID ${id} not found`);
    }

    const targetStaffId = attendance.staffId || attendance.employeeId;
    if (targetStaffId) {
      const employee = await this.employeeModel.findById(targetStaffId);
      if (employee) {
        await this.findAccessibleEmployee(employee._id.toString(), currentUser);
      }
    }

    await this.attendanceModel.findByIdAndDelete(id);
    return { message: 'Attendance record removed successfully', id };
  }

  // ───────────────────────────────────────────────────────────────────────────
  // STATISTICAL & REPORT ENDPOINTS
  // ───────────────────────────────────────────────────────────────────────────
  async getMonthlySummary(staffId: string, month: number, year: number, currentUser: RequestUser) {
    const employee = await this.findAccessibleEmployee(staffId, currentUser);

    const monthStr = month < 10 ? `0${month}` : `${month}`;
    const datePrefix = `${year}-${monthStr}`;

    const records = await this.attendanceModel.find({
      staffId: employee._id,
      attendanceDate: new RegExp(`^${datePrefix}`),
    }).exec();

    let totalPresentDays = 0;
    let totalAbsentDays = 0;
    let totalLateDays = 0;
    let totalLeaveDays = 0;
    let totalWorkHours = 0;
    let totalOvertimeHours = 0;

    for (const record of records) {
      if (record.attendanceStatus === AttendanceStatus.PRESENT) {
        totalPresentDays++;
      } else if (record.attendanceStatus === AttendanceStatus.LATE) {
        totalPresentDays++;
        totalLateDays++;
      } else if (record.attendanceStatus === AttendanceStatus.ABSENT) {
        totalAbsentDays++;
      } else if (record.attendanceStatus === AttendanceStatus.LEAVE) {
        totalLeaveDays++;
      } else if (record.attendanceStatus === AttendanceStatus.HALF_DAY) {
        totalPresentDays += 0.5;
      }

      totalWorkHours += record.workHours || 0;
      totalOvertimeHours += record.overtimeHours || 0;
    }

    return {
      totalPresentDays,
      totalAbsentDays,
      totalLateDays,
      totalLeaveDays,
      totalWorkHours: Number(totalWorkHours.toFixed(2)),
      totalOvertimeHours: Number(totalOvertimeHours.toFixed(2)),
    };
  }

  async getPayrollSummary(staffId: string, month: number, year: number, currentUser: RequestUser) {
    // Basic verification
    const employee = await this.findAccessibleEmployee(staffId, currentUser);

    const monthStr = month < 10 ? `0${month}` : `${month}`;
    const datePrefix = `${year}-${monthStr}`;

    const records = await this.attendanceModel.find({
      staffId: employee._id,
      attendanceDate: new RegExp(`^${datePrefix}`),
    }).exec();

    // Calculate calendar working days (weekdays: Mon-Fri) in that month
    let workingDays = 0;
    const daysInMonth = new Date(year, month, 0).getDate();
    for (let day = 1; day <= daysInMonth; day++) {
      const date = new Date(year, month - 1, day);
      const dayOfWeek = date.getDay();
      if (dayOfWeek !== 0 && dayOfWeek !== 6) { // Not Sunday (0) and not Saturday (6)
        workingDays++;
      }
    }

    let attendedDays = 0;
    let absentDays = 0;
    let leaveDays = 0;
    let totalHours = 0;
    let overtimeHours = 0;
    let lateMinutes = 0;

    for (const r of records) {
      if (r.attendanceStatus === AttendanceStatus.PRESENT || r.attendanceStatus === AttendanceStatus.LATE) {
        attendedDays++;
      } else if (r.attendanceStatus === AttendanceStatus.HALF_DAY) {
        attendedDays += 0.5;
      } else if (r.attendanceStatus === AttendanceStatus.ABSENT) {
        absentDays++;
      } else if (r.attendanceStatus === AttendanceStatus.LEAVE) {
        leaveDays++;
      }

      totalHours += r.workHours || 0;
      overtimeHours += r.overtimeHours || 0;
      lateMinutes += r.lateMinutes || 0;
    }

    return {
      workingDays,
      attendedDays,
      absentDays,
      totalHours: Number(totalHours.toFixed(2)),
      overtimeHours: Number(overtimeHours.toFixed(2)),
      lateMinutes,
      leaveDays,
    };
  }

  async getDashboardMetrics(currentUser: RequestUser) {
    const normalizedRole = this.getNormalizedRole(currentUser);
    const filter: any = {};

    const isOwnerOrAdmin =
      currentUser.role?.toUpperCase() === 'OWNER' ||
      currentUser.role?.toUpperCase() === 'ADMIN';

    if (normalizedRole === Role.MANAGER && !isOwnerOrAdmin) {
      if (!currentUser.companyId) {
        throw new ForbiddenException('Manager account is missing company access');
      }
      filter.companyId = new Types.ObjectId(currentUser.companyId);
    } else if (!isOwnerOrAdmin) {
      throw new ForbiddenException('Only managers and owners can view dashboard analytics');
    }

    // Resolve total active employees in the filter company
    const totalEmployees = await this.employeeModel.countDocuments({
      ...filter,
      isActive: true,
    });

    const today = this.getTodayString();

    // Query today's attendance records for the filter
    const todayRecords = await this.attendanceModel.find({
      ...filter,
      attendanceDate: today,
    }).exec();

    let totalEmployeesPresentToday = 0;
    let totalEmployeesLateToday = 0;
    let totalEmployeesAbsentToday = 0;

    for (const r of todayRecords) {
      if (r.attendanceStatus === AttendanceStatus.PRESENT) {
        totalEmployeesPresentToday++;
      } else if (r.attendanceStatus === AttendanceStatus.LATE) {
        totalEmployeesPresentToday++;
        totalEmployeesLateToday++;
      } else if (r.attendanceStatus === AttendanceStatus.HALF_DAY) {
        totalEmployeesPresentToday++;
      } else if (r.attendanceStatus === AttendanceStatus.ABSENT) {
        totalEmployeesAbsentToday++;
      }
    }

    // Those who haven't checked in are considered absent in metrics
    const notCheckedIn = Math.max(0, totalEmployees - todayRecords.length);
    totalEmployeesAbsentToday += notCheckedIn;

    const attendanceRate = totalEmployees > 0 
      ? Number(((totalEmployeesPresentToday / totalEmployees) * 100).toFixed(1))
      : 100;

    return {
      totalEmployeesPresentToday,
      totalEmployeesAbsentToday,
      totalEmployeesLateToday,
      attendanceRate,
    };
  }

  // ───────────────────────────────────────────────────────────────────────────
  // SHOP SETTINGS
  // ───────────────────────────────────────────────────────────────────────────
  async getShopSettings(currentUser: RequestUser) {
    return this.ensureShopSettingsForCompany(currentUser.companyId);
  }

  async getShopSettingsForCompany(companyId?: string | Types.ObjectId | null) {
    return this.ensureShopSettingsForCompany(companyId);
  }

  async updateShopSettings(dto: any, currentUser: RequestUser) {
    console.log('updateShopSettings input payload:', JSON.stringify(dto));
    let settings = await this.ensureShopSettingsForCompany(currentUser.companyId);
    Object.assign(settings, dto);
    if (currentUser.companyId) {
      settings.companyId = this.toObjectId(currentUser.companyId);
    }
    if (dto.coordinates) {
      // Explicitly tell Mongoose that coordinates field has been modified
      settings.markModified('coordinates');
    }
    const saved = await settings.save();
    console.log('Saved ShopSettings in DB:', JSON.stringify(saved));
    return saved;
  }

  async findByStaffAndDate(staffId: string, dateStr: string, currentUser: RequestUser) {
    const employee = await this.findAccessibleEmployee(staffId, currentUser);
    return this.attendanceModel.findOne({
      staffId: employee._id,
      attendanceDate: dateStr,
    }).exec();
  }

  async createManual(dto: any, currentUser: RequestUser) {
    const userRole = currentUser.role?.toUpperCase();
    if (userRole !== 'OWNER' && userRole !== 'ADMIN') {
      throw new ForbiddenException('Only owners and administrators are allowed to create or edit manual attendance');
    }

    const employeeId = dto.staffId || dto.employeeId;
    if (!employeeId) {
      throw new BadRequestException('employeeId or staffId is required');
    }

    const employee = await this.employeeModel.findById(employeeId);
    if (!employee) {
      throw new NotFoundException('Employee not found');
    }

    const attendanceDate = dto.attendanceDate || this.getTodayString();

    // Prevent future attendance records
    const todayStr = this.getTodayString();
    if (attendanceDate > todayStr) {
      throw new BadRequestException('Cannot record attendance in the future');
    }

    // Check if record already exists
    let attendance = await this.attendanceModel.findOne({
      staffId: employee._id,
      attendanceDate,
    });

    if (attendance) {
      // If it exists, update it
      return this.update(attendance._id.toString(), dto, currentUser);
    }

    // If it doesn't exist, create it
    let shift: any = DEFAULT_SHIFT;
    if (employee.shiftId) {
      const assignedShift = await this.shiftModel.findById(employee.shiftId);
      if (assignedShift && assignedShift.isActive) {
        shift = assignedShift;
      }
    }

    const checkInTime = dto.checkInTime ? new Date(dto.checkInTime) : undefined;
    const checkOutTime = dto.checkOutTime ? new Date(dto.checkOutTime) : undefined;

    let lateMinutes = 0;
    if (checkInTime) {
      const shiftStartTime = this.parseTime(shift.startTime, checkInTime);
      const graceLimit = new Date(shiftStartTime.getTime() + shift.gracePeriodMinutes * 60 * 1000);
      if (checkInTime > graceLimit) {
        lateMinutes = Math.round((checkInTime.getTime() - shiftStartTime.getTime()) / (60 * 1000));
      }
    }

    let workHours = 0;
    let earlyLeaveMinutes = 0;
    let overtimeHours = 0;

    if (checkInTime && checkOutTime) {
      const shiftStartTime = this.parseTime(shift.startTime, checkInTime);
      const shiftEndTime = this.parseTime(shift.endTime, checkOutTime);

      const diffMs = checkOutTime.getTime() - checkInTime.getTime();
      const totalHours = Math.max(0, diffMs / (1000 * 60 * 60));
      const breakHours = (shift.breakMinutes || 0) / 60;
      const netWorkedHours = Math.max(0, totalHours - breakHours);

      const shiftDurationMs = shiftEndTime.getTime() - shiftStartTime.getTime();
      const shiftDurationHours = Math.max(0, (shiftDurationMs / (1000 * 60 * 60)) - breakHours);

      workHours = Number(Math.min(netWorkedHours, shiftDurationHours).toFixed(2));
      overtimeHours = Number(Math.max(0, netWorkedHours - shiftDurationHours).toFixed(2));

      if (checkOutTime < shiftEndTime) {
        earlyLeaveMinutes = Math.round((shiftEndTime.getTime() - checkOutTime.getTime()) / (60 * 1000));
      }
    }

    const attendanceStatus = dto.attendanceStatus || (lateMinutes > 0 ? AttendanceStatus.LATE : AttendanceStatus.PRESENT);
    let status = 'present';
    if (attendanceStatus === AttendanceStatus.ABSENT) {
      status = 'absent';
    } else if (attendanceStatus === AttendanceStatus.HALF_DAY) {
      status = 'half_day';
    } else if (attendanceStatus === AttendanceStatus.LATE) {
      status = 'late';
    }

    attendance = new this.attendanceModel({
      employeeId: employee._id,
      staffId: employee._id,
      companyId: employee.companyId,
      workDate: attendanceDate,
      attendanceDate,
      checkIn: checkInTime,
      checkInTime,
      checkOut: checkOutTime,
      checkOutTime,
      locationStatus: 'on_site',
      status,
      attendanceStatus,
      lateMinutes,
      earlyLeaveMinutes,
      workHours,
      workedHours: workHours,
      overtimeHours,
      note: dto.note || '',
      source: 'manual',
      correctionHistory: [{
        correctedBy: new Types.ObjectId(currentUser.userId),
        correctedAt: new Date(),
        newCheckIn: checkInTime,
        newCheckOut: checkOutTime,
        newStatus: attendanceStatus,
        reason: dto.note || 'Manual owner record creation',
      }],
    });

    return attendance.save();
  }
}
