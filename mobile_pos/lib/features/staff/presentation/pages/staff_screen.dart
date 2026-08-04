import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/core.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/common_widgets.dart';
import '../../../../app/router/route_paths.dart';
import '../providers/staff_provider.dart';
import 'day_off_schedule_screen.dart';
import '../../../attendance/presentation/providers/attendance_provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../domain/entities/employee.dart';
import '../../../../core/errors/failures.dart';

/// Staff management screen
class StaffScreen extends ConsumerWidget {
  const StaffScreen({
    super.key,
    this.showAppBar = true,
  });

  final bool showAppBar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final employeesAsync = ref.watch(employeesProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final body = employeesAsync.when(
      data: (employees) {
        if (employees.isEmpty) {
          return EmptyStateWidget(
            message: context.tr('No staff yet'),
            subMessage: context.tr('Add your first team member to get started.'),
            icon: Icons.people_outline_rounded,
            action: ElevatedButton.icon(
              onPressed: () => context.push(AppRoutePaths.addStaff),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(context.tr('Add Staff')),
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: () => ref.refresh(employeesProvider.future),
          color: AppTheme.primary,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            itemCount: employees.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final employee = employees[index];
              return _EmployeeCard(employee: employee, isDark: isDark);
            },
          ),
        );
      },
      loading: () => const AppLoadingIndicator(),
      error: (error, _) => AppErrorWidget(
        message: error.toString(),
        onRetry: () => ref.refresh(employeesProvider),
      ),
    );

    if (!showAppBar) return body;

    return Scaffold(
      backgroundColor: isDark ? AppTheme.darkBg : AppTheme.lightBg,
      appBar: AppBar(
        title: Text(context.tr('Staff')),
        actions: [
          IconButton(
            onPressed: () => context.push(AppRoutePaths.addStaff),
            icon: const Icon(Icons.person_add_outlined),
            tooltip: context.tr('Add Staff'),
          ),
        ],
      ),
      body: body,
    );
  }
}

class _EmployeeCard extends StatelessWidget {
  const _EmployeeCard({required this.employee, required this.isDark});
  final dynamic employee;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isActive = employee.isActive as bool;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurface : AppTheme.lightSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isDark ? AppTheme.darkBorder : AppTheme.lightBorder),
      ),
      child: Row(
        children: [
          // Avatar
          Container(
            width: 46,
            height: 46,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [AppTheme.primary, Color(0xFF1A3BA0)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Center(
              child: Text(
                (employee.fullName as String).substring(0, 1).toUpperCase(),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),

          // Info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        employee.fullName as String,
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    StatusBadge(
                      label: isActive ? context.tr('Active') : context.tr('Inactive'),
                      color: isActive ? AppTheme.success : AppTheme.error,
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Icon(
                      Icons.badge_outlined,
                      size: 12,
                      color: isDark ? AppTheme.darkTextDisabled : AppTheme.lightTextDisabled,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      employee.employeeCode as String,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Icon(
                      Icons.work_outline_rounded,
                      size: 12,
                      color: isDark ? AppTheme.darkTextDisabled : AppTheme.lightTextDisabled,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        employee.position as String,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                if (employee.shiftName != null) ...[
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: 12,
                        color: isDark ? AppTheme.darkTextDisabled : AppTheme.lightTextDisabled,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '${employee.shiftName} (${employee.shiftStartTime ?? ''} - ${employee.shiftEndTime ?? ''})',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
                if (employee.specificDatesOff.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      const Icon(
                        Icons.event_busy_rounded,
                        size: 12,
                        color: Colors.deepOrange,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '${context.tr('Off Dates')}: ${employee.specificDatesOff.length} (${employee.specificDatesOff.take(2).join(', ')}${employee.specificDatesOff.length > 2 ? '...' : ''})',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.deepOrange,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
                if (employee.hireDate != null) ...[
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Icon(
                        Icons.calendar_today_rounded,
                        size: 12,
                        color: isDark ? AppTheme.darkTextDisabled : AppTheme.lightTextDisabled,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '${context.tr('Hired')}: ${DateFormat('MMM d, yyyy').format(employee.hireDate!)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          // Actions Menu Popup
          Consumer(
            builder: (context, ref, _) {
              final authState = ref.watch(authProvider);
              final user = authState.user;
              final isOwnerOrAdmin = user?.isOwnerOrAdmin ?? false;
              final isManager = user?.isManager ?? false;
              final canManage = isOwnerOrAdmin || isManager;

              return PopupMenuButton<String>(
                icon: Icon(
                  Icons.more_vert_rounded,
                  color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                  size: 20,
                ),
                onSelected: (value) {
                  if (value == 'edit') {
                    showDialog(
                      context: context,
                      builder: (context) => EditStaffDialog(employee: employee),
                    );
                  } else if (value == 'set_day_off') {
                    showDialog(
                      context: context,
                      builder: (context) => SetDayOffDialog(employee: employee is Employee ? employee : null),
                    );
                  } else if (value == 'edit_attendance') {
                    showDialog(
                      context: context,
                      builder: (context) => ManualAttendanceEditDialog(employee: employee),
                    );
                  } else if (value == 'toggle_active') {
                    _confirmToggleActive(context, ref);
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined, size: 18),
                        SizedBox(width: 8),
                        Text(context.tr('Edit Staff')),
                      ],
                    ),
                  ),
                  if (canManage)
                    PopupMenuItem(
                      value: 'set_day_off',
                      child: Row(
                        children: [
                          Icon(Icons.event_busy_rounded, size: 18, color: Colors.deepOrange),
                          SizedBox(width: 8),
                          Text(context.tr('Set Day Off')),
                        ],
                      ),
                    ),
                  if (isOwnerOrAdmin)
                    PopupMenuItem(
                      value: 'edit_attendance',
                      child: Row(
                        children: [
                          Icon(Icons.edit_calendar_outlined, size: 18),
                          SizedBox(width: 8),
                          Text(context.tr('Edit Attendance')),
                        ],
                      ),
                    ),
                  PopupMenuItem(
                    value: 'toggle_active',
                    child: Row(
                      children: [
                        Icon(isActive ? Icons.lock_outline : Icons.lock_open_outlined, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          isActive ? context.tr('Deactivate') : context.tr('Activate'),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  void _confirmToggleActive(BuildContext context, WidgetRef ref) {
    final isActive = employee.isActive as bool;
    ModernAlert.show(
      context,
      title: isActive ? context.tr('Deactivate Staff') : context.tr('Activate Staff'),
      message: isActive 
          ? '${context.tr('Are you sure you want to deactivate')} ${employee.fullName}? ${context.tr('They will no longer be able to log in.')}'
          : '${context.tr('Are you sure you want to activate')} ${employee.fullName}? ${context.tr('They will be allowed to log in.')}',
      confirmLabel: isActive ? context.tr('Deactivate') : context.tr('Activate'),
      cancelLabel: context.tr('Cancel'),
      icon: Icons.warning_amber_rounded,
      iconColor: isActive ? AppTheme.error : AppTheme.success,
      onConfirm: () async {
        if (isActive) {
          await ref.read(staffNotifierProvider.notifier).deactivateEmployee(employee.id);
        } else {
          final updated = (employee as Employee).copyWith(isActive: true);
          await ref.read(staffNotifierProvider.notifier).updateEmployee(updated, () {});
        }
        ref.refresh(employeesProvider);
      },
    );
  }
}

class EditStaffDialog extends ConsumerStatefulWidget {
  final dynamic employee;
  const EditStaffDialog({super.key, required this.employee});

  @override
  ConsumerState<EditStaffDialog> createState() => _EditStaffDialogState();
}

class _EditStaffDialogState extends ConsumerState<EditStaffDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _salaryController;
  late TextEditingController _phoneController;
  late TextEditingController _hireDateController;

  late String _salaryType;
  late bool _isActive;
  late DateTime? _selectedHireDate;

  List<String> _positions = ['Staff', 'Cashier', 'Manager'];
  List<String> _defaultPositions = ['Staff', 'Cashier'];
  List<String> _departments = ['General', 'Front House', 'Kitchen'];
  List<String> _defaultDepartments = ['General', 'Front House'];

  List<String> _allowedPositions = [];
  List<String> _allowedDepartments = [];

  late String _selectedPosition;
  late String _selectedDepartment;

  List<dynamic> _shifts = [];
  String? _selectedShiftId;
  bool _loadingShifts = false;
  bool _isOwner = false;
  bool _saving = false;
  String _startTime = '08:00';
  String _endTime = '17:00';

  @override
  void initState() {
    super.initState();
    final emp = widget.employee;
    _nameController = TextEditingController(text: emp.fullName);
    _salaryController = TextEditingController(text: emp.baseSalary.toString());
    _phoneController = TextEditingController(text: emp.phone ?? '');
    
    _salaryType = emp.salaryType;
    _isActive = emp.isActive;
    _selectedHireDate = emp.hireDate;
    _hireDateController = TextEditingController(
      text: _selectedHireDate != null 
          ? DateFormat('yyyy-MM-dd').format(_selectedHireDate!) 
          : '',
    );
    _selectedPosition = emp.position;
    _selectedDepartment = emp.department;
    _selectedShiftId = emp.shiftId;

    _loadSettingsAndShifts();
  }

  Future<void> _loadSettingsAndShifts() async {
    final prefs = await SharedPreferences.getInstance();
    final authState = ref.read(authProvider);
    final user = authState.user;
    _isOwner = (user?.isOwner ?? false) || (user?.isAdmin ?? false);

    setState(() {
      _positions = prefs.getStringList('erp_positions') ?? ['Staff', 'Cashier', 'Manager'];
      _defaultPositions = prefs.getStringList('erp_manager_default_positions') ?? ['Staff', 'Cashier'];
      _departments = prefs.getStringList('erp_departments') ?? ['General', 'Front House', 'Kitchen'];
      _defaultDepartments = prefs.getStringList('erp_manager_default_departments') ?? ['General', 'Front House'];

      if (!_isOwner) {
        _allowedPositions = List<String>.from(_defaultPositions);
        _allowedDepartments = List<String>.from(_defaultDepartments);
      } else {
        _allowedPositions = List<String>.from(_positions);
        _allowedDepartments = List<String>.from(_departments);
      }

      // Safeguard in case existing position/dept is not in current metadata lists
      if (!_allowedPositions.contains(_selectedPosition)) {
        _allowedPositions.add(_selectedPosition);
      }
      if (!_allowedDepartments.contains(_selectedDepartment)) {
        _allowedDepartments.add(_selectedDepartment);
      }
    });

    setState(() => _loadingShifts = true);
    try {
      final service = ref.read(attendanceServiceProvider);
      final shiftsList = await service.getAllShifts();
      setState(() {
        _shifts = shiftsList;
        if (_shifts.isNotEmpty) {
          dynamic sel;
          if (_selectedShiftId != null) {
            sel = _shifts.firstWhere(
              (s) => (s['_id'] ?? s['id'])?.toString() == _selectedShiftId?.toString(),
              orElse: () => _shifts.first,
            );
          } else {
            sel = _shifts.first;
          }
          if (sel != null) {
            _selectedShiftId = (sel['_id'] ?? sel['id'])?.toString();
            _startTime = sel['startTime'] ?? '08:00';
            _endTime = sel['endTime'] ?? '17:00';
          }
        }
      });
    } catch (e) {
      debugPrint('Error loading shifts: $e');
    } finally {
      setState(() => _loadingShifts = false);
    }
  }

  Future<void> _selectHireDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedHireDate ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        _selectedHireDate = picked;
        _hireDateController.text = DateFormat('yyyy-MM-dd').format(picked);
      });
    }
  }

  Future<void> _submit() async {
    if (_formKey.currentState?.validate() ?? false) {
      setState(() => _saving = true);
      String? finalShiftId = _selectedShiftId;

      try {
        if (_selectedShiftId != null && _shifts.isNotEmpty) {
          final selectedShift = _shifts.firstWhere(
            (s) => (s['_id'] ?? s['id'])?.toString() == _selectedShiftId?.toString(),
            orElse: () => null,
          );
          if (selectedShift != null) {
            final defaultStart = selectedShift['startTime'] ?? '00:00';
            final defaultEnd = selectedShift['endTime'] ?? '00:00';

            if (defaultStart != _startTime || defaultEnd != _endTime) {
              // Shift timings differ from the default shift settings, create a custom shift
              final service = ref.read(attendanceServiceProvider);
              final newShift = await service.createShift({
                'shiftName': '${selectedShift['shiftName'] ?? 'Shift'} (Custom)',
                'startTime': _startTime,
                'endTime': _endTime,
                'gracePeriodMinutes': selectedShift['gracePeriodMinutes'] ?? 15,
                'breakMinutes': selectedShift['breakMinutes'] ?? 60,
                'isActive': false, // Hide from standard shift list
              });
              finalShiftId = (newShift['_id'] ?? newShift['id'])?.toString() ?? _selectedShiftId;
            }
          }
        }
      } catch (e) {
        debugPrint('Error creating customized shift: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${context.tr('Failed to customize shift timing:')} $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
        setState(() => _saving = false);
        return;
      }
      
      final currentEmp = widget.employee as Employee;
      final updated = currentEmp.copyWith(
        fullName: _nameController.text.trim(),
        phone: _phoneController.text.trim(),
        position: _selectedPosition,
        department: _selectedDepartment,
        salaryType: _salaryType,
        baseSalary: double.tryParse(_salaryController.text) ?? 0.0,
        isActive: _isActive,
        hireDate: _selectedHireDate,
        shiftId: finalShiftId,
      );

      ref.read(staffNotifierProvider.notifier).updateEmployee(
        updated,
        () {
          setState(() => _saving = false);
          ref.refresh(employeesProvider);
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(context.tr('Staff record updated successfully!')),
              backgroundColor: Colors.green,
            ),
          );
        },
      );
    }
  }

  Future<void> _selectTime(bool isStart) async {
    final initialTime = _parseTimeString(isStart ? _startTime : _endTime);
    final picked = await showTimePicker(
      context: context,
      initialTime: initialTime,
    );
    if (picked != null) {
      setState(() {
        final formatted = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
        if (isStart) {
          _startTime = formatted;
        } else {
          _endTime = formatted;
        }
      });
    }
  }

  TimeOfDay _parseTimeString(String timeStr) {
    final parts = timeStr.split(':');
    if (parts.length == 2) {
      return TimeOfDay(
        hour: int.tryParse(parts[0]) ?? 8,
        minute: int.tryParse(parts[1]) ?? 0,
      );
    }
    return const TimeOfDay(hour: 8, minute: 0);
  }

  String _formatTimeForDisplay(String timeStr) {
    final time = _parseTimeString(timeStr);
    final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    final minute = time.minute.toString().padLeft(2, '0');
    final period = time.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:$minute $period';
  }

  Future<void> _addNewShift() async {
    final nameController = TextEditingController();
    String start = '08:00';
    String end = '17:00';
    
    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> selectDTime(bool isStart) async {
              final initialTime = _parseTimeString(isStart ? start : end);
              final picked = await showTimePicker(
                context: context,
                initialTime: initialTime,
              );
              if (picked != null) {
                setDialogState(() {
                  final formatted = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
                  if (isStart) {
                    start = formatted;
                  } else {
                    end = formatted;
                  }
                });
              }
            }

            return AlertDialog(
              title: Text(context.tr('Add Shift Template')),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: InputDecoration(
                      labelText: context.tr('Shift Name (e.g. Morning, Afternoon)'),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () => selectDTime(true),
                          child: InputDecorator(
                            decoration: InputDecoration(
                              labelText: context.tr('Start Time'),
                              prefixIcon: Icon(Icons.login_rounded),
                              border: OutlineInputBorder(),
                            ),
                            child: Text(_formatTimeForDisplay(start)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: InkWell(
                          onTap: () => selectDTime(false),
                          child: InputDecorator(
                            decoration: InputDecoration(
                              labelText: context.tr('End Time'),
                              prefixIcon: Icon(Icons.logout_rounded),
                              border: OutlineInputBorder(),
                            ),
                            child: Text(_formatTimeForDisplay(end)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(context.tr('Cancel')),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final name = nameController.text.trim();
                    if (name.isEmpty) return;
                    
                    try {
                      final service = ref.read(attendanceServiceProvider);
                      final newShift = await service.createShift({
                        'shiftName': name,
                        'startTime': start,
                        'endTime': end,
                        'gracePeriodMinutes': 15,
                        'breakMinutes': 60,
                        'isActive': true,
                      });
                      
                      setState(() {
                        _shifts.add(newShift);
                        _selectedShiftId = newShift['_id'] ?? newShift['id'];
                        _startTime = start;
                        _endTime = end;
                      });
                      
                      if (mounted) Navigator.pop(context);
                    } catch (e) {
                      debugPrint('Error creating shift template: $e');
                    }
                  },
                  child: Text(context.tr('Add Template')),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _salaryController.dispose();
    _phoneController.dispose();
    _hireDateController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.edit_note, color: Colors.blue),
          const SizedBox(width: 8),
          Expanded(child: Text('${context.tr('Edit')} ${widget.employee.fullName}')),
        ],
      ),
      content: _loadingShifts 
          ? const SizedBox(
              height: 100, 
              child: Center(child: CircularProgressIndicator())
            )
          : SingleChildScrollView(
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Active Toggle Switch
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.tr('Login Authorization')),
                      subtitle: Text(
                        _isActive
                            ? context.tr('Active (Allowed to log in)')
                            : context.tr('Inactive (Access Blocked)'),
                      ),
                      value: _isActive,
                      activeColor: Colors.green,
                      onChanged: (val) {
                        setState(() => _isActive = val);
                      },
                    ),
                    const Divider(),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _nameController,
                      decoration: InputDecoration(
                        labelText: context.tr('Full Name'),
                        prefixIcon: Icon(Icons.person_outline),
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _phoneController,
                      decoration: InputDecoration(
                        labelText: context.tr('Phone Number'),
                        prefixIcon: Icon(Icons.phone_outlined),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _hireDateController,
                      readOnly: true,
                      onTap: _selectHireDate,
                      decoration: InputDecoration(
                        labelText: context.tr('Hire Date'),
                        prefixIcon: Icon(Icons.calendar_today),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Shifts Dropdown
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: _selectedShiftId,
                            decoration: InputDecoration(
                              labelText: context.tr('Assigned Shift Duration'),
                              prefixIcon: Icon(Icons.schedule),
                              border: OutlineInputBorder(),
                            ),
                            items: _shifts.where((s) {
                              final sId = (s['_id'] ?? s['id'])?.toString();
                              return s['isActive'] == true || sId == _selectedShiftId;
                            }).map((s) {
                              final sId = (s['_id'] ?? s['id'])?.toString();
                              final name = s['shiftName'] ?? 'Shift';
                              final start = s['startTime'] ?? '00:00';
                              final end = s['endTime'] ?? '00:00';
                              return DropdownMenuItem<String>(
                                value: sId,
                                child: Text('$name ($start - $end)'),
                              );
                            }).toList(),
                            onChanged: (v) {
                              setState(() {
                                _selectedShiftId = v;
                                if (v != null) {
                                  final sel = _shifts.firstWhere(
                                    (s) => (s['_id'] ?? s['id'])?.toString() == v,
                                    orElse: () => null,
                                  );
                                  if (sel != null) {
                                    _startTime = sel['startTime'] ?? '08:00';
                                    _endTime = sel['endTime'] ?? '17:00';
                                  }
                                }
                              });
                            },
                          ),
                        ),
                        if (_isOwner) ...[
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.add_circle, color: Colors.blue),
                            tooltip: context.tr('Add Custom Shift Template'),
                            onPressed: _addNewShift,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (_selectedShiftId != null) ...[
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () => _selectTime(true),
                              child: InputDecorator(
                                decoration: InputDecoration(
                                  labelText: context.tr('Shift Start Time'),
                                  prefixIcon: Icon(Icons.login_rounded),
                                  border: OutlineInputBorder(),
                                ),
                                child: Text(
                                  _formatTimeForDisplay(_startTime),
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: InkWell(
                              onTap: () => _selectTime(false),
                              child: InputDecorator(
                                decoration: InputDecoration(
                                  labelText: context.tr('Shift End Time'),
                                  prefixIcon: Icon(Icons.logout_rounded),
                                  border: OutlineInputBorder(),
                                ),
                                child: Text(
                                  _formatTimeForDisplay(_endTime),
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Position Dropdown
                    DropdownButtonFormField<String>(
                      value: _selectedPosition,
                      decoration: InputDecoration(
                        labelText: context.tr('Position'),
                        prefixIcon: Icon(Icons.work_outline),
                        border: OutlineInputBorder(),
                      ),
                      items: _allowedPositions.map((pos) {
                        return DropdownMenuItem<String>(
                          value: pos,
                          child: Text(pos),
                        );
                      }).toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _selectedPosition = v);
                      },
                    ),
                    const SizedBox(height: 16),

                    // Department Dropdown
                    DropdownButtonFormField<String>(
                      value: _selectedDepartment,
                      decoration: InputDecoration(
                        labelText: context.tr('Department'),
                        prefixIcon: Icon(Icons.business_outlined),
                        border: OutlineInputBorder(),
                      ),
                      items: _allowedDepartments.map((dept) {
                        return DropdownMenuItem<String>(
                          value: dept,
                          child: Text(dept),
                        );
                      }).toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _selectedDepartment = v);
                      },
                    ),
                    const SizedBox(height: 16),

                    // Salary Type Dropdown
                    DropdownButtonFormField<String>(
                      value: _salaryType,
                      decoration: InputDecoration(
                        labelText: context.tr('Salary Type'),
                        prefixIcon: Icon(Icons.payments_outlined),
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        DropdownMenuItem(value: 'monthly', child: Text(context.tr('Monthly'))),
                        DropdownMenuItem(value: 'daily', child: Text(context.tr('Daily'))),
                      ],
                      onChanged: (v) => setState(() => _salaryType = v!),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _salaryController,
                      decoration: InputDecoration(
                        labelText: context.tr('Base Salary'),
                        prefixIcon: Icon(Icons.attach_money),
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.number,
                      validator: (v) => double.tryParse(v ?? '') == null ? 'Invalid amount' : null,
                    ),
                  ],
                ),
              ),
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('Cancel')),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _submit,
          child: _saving 
              ? const SizedBox(
                  height: 16, 
                  width: 16, 
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)
                )
              : Text(context.tr('Save Changes')),
        ),
      ],
    );
  }
}

class ManualAttendanceEditDialog extends ConsumerStatefulWidget {
  final dynamic employee;
  const ManualAttendanceEditDialog({super.key, required this.employee});

  @override
  ConsumerState<ManualAttendanceEditDialog> createState() => _ManualAttendanceEditDialogState();
}

class _ManualAttendanceEditDialogState extends ConsumerState<ManualAttendanceEditDialog> {
  late DateTime _selectedDate;
  bool _fetchingRecord = false;
  bool _saving = false;
  Map<String, dynamic>? _existingRecord;

  // Use TimeOfDay for unambiguous AM/PM selection
  TimeOfDay? _checkInTime;
  TimeOfDay? _checkOutTime;
  // For night shifts: checkout time is on the NEXT calendar day (e.g. 17:00–01:00)
  bool _checkOutNextDay = false;

  late TextEditingController _noteController;
  String _selectedStatus = 'PRESENT';

  /// Format a TimeOfDay as 12h AM/PM string for display
  String _formatTime12h(TimeOfDay t) {
    final hour = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final minute = t.minute.toString().padLeft(2, '0');
    final period = t.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:$minute $period';
  }

  /// Format a TimeOfDay as HH:mm (24h) for ISO string construction
  String _formatTime24h(TimeOfDay t) {
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _pickCheckInTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _checkInTime ?? const TimeOfDay(hour: 8, minute: 0),
      helpText: 'Select Check-In Time',
    );
    if (picked != null) setState(() => _checkInTime = picked);
  }

  Future<void> _pickCheckOutTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _checkOutTime ?? const TimeOfDay(hour: 17, minute: 0),
      helpText: 'Select Check-Out Time',
    );
    if (picked != null) setState(() => _checkOutTime = picked);
  }

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.now();
    _noteController = TextEditingController();
    
    // Fetch initial record for today
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fetchDailyRecord();
    });
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _fetchDailyRecord() async {
    setState(() {
      _fetchingRecord = true;
      _existingRecord = null;
    });

    try {
      final service = ref.read(attendanceServiceProvider);
      final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
      final record = await service.getAttendanceByStaffAndDate(widget.employee.id, dateStr);

      if (mounted) {
        setState(() {
          _existingRecord = record;
          if (record != null) {
            _selectedStatus = record['attendanceStatus'] ?? 'PRESENT';
            _noteController.text = record['note'] ?? '';

            DateTime? inTime;
            if (record['checkInTime'] != null) {
              inTime = DateTime.parse(record['checkInTime']).toLocal();
            } else if (record['checkIn'] != null) {
              inTime = DateTime.parse(record['checkIn']).toLocal();
            }
            _checkInTime = inTime != null ? TimeOfDay(hour: inTime.hour, minute: inTime.minute) : null;

            DateTime? outTime;
            if (record['checkOutTime'] != null) {
              outTime = DateTime.parse(record['checkOutTime']).toLocal();
            } else if (record['checkOut'] != null) {
              outTime = DateTime.parse(record['checkOut']).toLocal();
            }
            _checkOutTime = outTime != null ? TimeOfDay(hour: outTime.hour, minute: outTime.minute) : null;

            // Auto-detect next-day checkout: if outTime is on a different calendar day than inTime
            if (outTime != null && inTime != null) {
              _checkOutNextDay = outTime.day != inTime.day ||
                  (outTime.hour < inTime.hour && outTime.hour < 12);
            } else {
              _checkOutNextDay = false;
            }
          } else {
            // Reset fields
            _selectedStatus = 'PRESENT';
            _checkInTime = null;
            _checkOutTime = null;
            _checkOutNextDay = false;
            _noteController.text = '';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${context.tr('Error loading record:')} $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _fetchingRecord = false;
        });
      }
    }
  }

  Future<void> _selectDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now(),
    );

    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
      _fetchDailyRecord();
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final service = ref.read(attendanceServiceProvider);
      final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);

      final payload = <String, dynamic>{
        'employeeId': widget.employee.id,
        'staffId': widget.employee.id,
        'attendanceDate': dateStr,
        'attendanceStatus': _selectedStatus,
        'note': _noteController.text.trim(),
      };

      if (_checkInTime != null) {
        payload['checkInTime'] = '${dateStr}T${_formatTime24h(_checkInTime!)}:00.000+07:00';
        payload['checkIn'] = payload['checkInTime'];
      } else {
        payload['checkInTime'] = null;
        payload['checkIn'] = null;
      }

      if (_checkOutTime != null) {
        // For night shifts crossing midnight, the checkout date is the next calendar day
        final checkOutDate = _checkOutNextDay
            ? DateFormat('yyyy-MM-dd').format(_selectedDate.add(const Duration(days: 1)))
            : dateStr;
        payload['checkOutTime'] = '${checkOutDate}T${_formatTime24h(_checkOutTime!)}:00.000+07:00';
        payload['checkOut'] = payload['checkOutTime'];
      } else {
        payload['checkOutTime'] = null;
        payload['checkOut'] = null;
      }

      await service.saveManualAttendance(payload);

      // Invalidate attendance providers to force reload of listings
      ref.invalidate(attendanceRecordsProvider);
      ref.invalidate(employeeAttendanceHistoryProvider(widget.employee.id));

      if (mounted) {
        Navigator.pop(context);
        ModernAlert.show(
          context,
          title: context.tr('Success!'),
          message: context.tr('Attendance saved successfully.'),
          icon: Icons.check_circle_outline,
          iconColor: Colors.green,
        );
      }
    } catch (e) {
      final display = e is Failure ? e.message : e.toString();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${context.tr('Error')}: $display'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _deleteRecord() async {
    if (_existingRecord == null || _existingRecord!['_id'] == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('Confirm Removal')),
        content: Text(ctx.tr('Are you sure you want to remove this attendance record?')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('Cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('Remove')),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _saving = true);
    try {
      final service = ref.read(attendanceServiceProvider);
      final recordId = _existingRecord!['_id'].toString();
      await service.deleteAttendance(recordId);

      ref.invalidate(attendanceRecordsProvider);
      ref.invalidate(employeeAttendanceHistoryProvider(widget.employee.id));

      if (mounted) {
        Navigator.pop(context);
        ModernAlert.show(
          context,
          title: context.tr('Removed'),
          message: context.tr('Attendance record removed successfully.'),
          icon: Icons.check_circle_outline,
          iconColor: Colors.green,
        );
      }
    } catch (e) {
      final display = e is Failure ? e.message : e.toString();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${context.tr('Error')}: $display'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.edit_calendar_rounded, color: AppTheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              context.tr('Edit Attendance'),
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Managing attendance for: ${widget.employee.fullName}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 16),
              
              // Date picker selector button
              InkWell(
                onTap: _fetchingRecord ? null : _selectDate,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade300),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_today, size: 18, color: Colors.blue),
                      const SizedBox(width: 10),
                      Text(
                        DateFormat('EEEE, MMMM d, yyyy').format(_selectedDate),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const Spacer(),
                      const Icon(Icons.arrow_drop_down, color: Colors.grey),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              if (_fetchingRecord)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: CircularProgressIndicator(),
                  ),
                )
              else ...[
                DropdownButtonFormField<String>(
                  value: _selectedStatus,
                  decoration: InputDecoration(
                    labelText: context.tr('Attendance Status'),
                    border: OutlineInputBorder(),
                  ),
                  items: ['PRESENT', 'ABSENT', 'LATE', 'HALF_DAY', 'LEAVE', 'HOLIDAY']
                      .map((role) => DropdownMenuItem(
                            value: role,
                            child: Text(role),
                          ))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedStatus = val);
                    }
                  },
                ),
                const SizedBox(height: 16),

                // ── Check-In Time picker ──────────────────────────────────
                InkWell(
                  onTap: _pickCheckInTime,
                  borderRadius: BorderRadius.circular(8),
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: context.tr('Check-In Time'),
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.login, color: Colors.green),
                      suffixIcon: _checkInTime != null
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () => setState(() => _checkInTime = null),
                            )
                          : null,
                    ),
                    child: Text(
                      _checkInTime != null
                          ? _formatTime12h(_checkInTime!)
                          : context.tr('Tap to select time'),
                      style: TextStyle(
                        color: _checkInTime != null ? null : Colors.grey,
                        fontWeight: _checkInTime != null ? FontWeight.w600 : FontWeight.normal,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // ── Check-Out Time picker ─────────────────────────────────
                InkWell(
                  onTap: _pickCheckOutTime,
                  borderRadius: BorderRadius.circular(8),
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: context.tr('Check-Out Time'),
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.logout, color: Colors.orange),
                      suffixIcon: _checkOutTime != null
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () => setState(() {
                                _checkOutTime = null;
                                _checkOutNextDay = false;
                              }),
                            )
                          : null,
                    ),
                    child: Text(
                      _checkOutTime != null
                          ? '${_formatTime12h(_checkOutTime!)}${_checkOutNextDay ? ' (+1 day)' : ''}'
                          : context.tr('Tap to select time'),
                      style: TextStyle(
                        color: _checkOutTime != null ? null : Colors.grey,
                        fontWeight: _checkOutTime != null ? FontWeight.w600 : FontWeight.normal,
                      ),
                    ),
                  ),
                ),

                // ── Next-day toggle (for night shifts crossing midnight) ──
                if (_checkOutTime != null) ...[
                  const SizedBox(height: 4),
                  InkWell(
                    onTap: () => setState(() => _checkOutNextDay = !_checkOutNextDay),
                    child: Row(
                      children: [
                        Checkbox(
                          value: _checkOutNextDay,
                          onChanged: (v) => setState(() => _checkOutNextDay = v ?? false),
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            context.tr('Check-out is next day (night shift crosses midnight)'),
                            style: const TextStyle(fontSize: 12, color: Colors.deepOrange),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                TextField(
                  controller: _noteController,
                  decoration: InputDecoration(
                    labelText: context.tr('Reason / Note'),
                    border: OutlineInputBorder(),
                    hintText: context.tr('Enter note or adjustment reason'),
                  ),
                  maxLines: 2,
                ),
                const SizedBox(height: 8),
                Text(
                  _existingRecord != null 
                      ? context.tr('Note: An attendance record already exists for this date. Saving will overwrite the record.')
                      : context.tr('Note: No record exists for this date. Saving will create a new manual log.'),
                  style: TextStyle(
                    fontSize: 11, 
                    color: _existingRecord != null ? Colors.orange.shade800 : Colors.blue.shade800,
                    fontStyle: FontStyle.italic
                  ),
                ),
              ],
            ],
          ),
        ),
      actions: [
        if (_existingRecord != null)
          TextButton(
            onPressed: _fetchingRecord || _saving ? null : _deleteRecord,
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(context.tr('Remove')),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('Cancel')),
        ),
        ElevatedButton(
          onPressed: _fetchingRecord || _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  height: 16,
                  width: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : Text(context.tr('Save')),
        ),
      ],
    );
  }
}
