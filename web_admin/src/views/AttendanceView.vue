<template>
  <section class="page-shell attendance-page">
    <!-- ─── Page Header ─── -->
    <div class="page-header">
      <div>
        <h2>Attendance Dashboard</h2>
        <p>Monitor daily check-ins, review attendance records, and correct mistakes when needed.</p>
      </div>
      <button class="erp-btn-secondary" type="button" @click="refreshAll" :disabled="isLoading">
        <svg :class="{ 'refresh-spin': isLoading }" xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M21 12a9 9 0 0 0-9-9 9.75 9.75 0 0 0-6.74 2.74L3 8"/><path d="M3 3v5h5"/><path d="M3 12a9 9 0 0 0 9 9 9.75 9.75 0 0 0 6.74-2.74L21 16"/><path d="M16 16h5v5"/></svg>
        Refresh
      </button>
    </div>

    <!-- ─── Error Banner ─── -->
    <div v-if="errorMessage" class="erp-card error-banner">
      <strong>Error:</strong> {{ errorMessage }}
    </div>

    <!-- ─── Today's Metrics Cards ─── -->
    <div class="metrics-grid">
      <div class="metric-card metric-present">
        <div class="metric-body">
          <span class="metric-label">Present Today</span>
          <span class="metric-value">{{ metrics.totalPresent }}</span>
        </div>
        <div class="metric-icon">
          <svg xmlns="http://www.w3.org/2000/svg" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M22 11.08V12a10 10 0 1 1-5.93-9.14"/><polyline points="22 4 12 14.01 9 11.01"/></svg>
        </div>
      </div>

      <div class="metric-card metric-late">
        <div class="metric-body">
          <span class="metric-label">Late Today</span>
          <span class="metric-value">{{ metrics.totalLate }}</span>
        </div>
        <div class="metric-icon">
          <svg xmlns="http://www.w3.org/2000/svg" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><polyline points="12 6 12 12 16 14"/></svg>
        </div>
      </div>

      <div class="metric-card metric-absent">
        <div class="metric-body">
          <span class="metric-label">Absent Today</span>
          <span class="metric-value">{{ metrics.totalAbsent }}</span>
        </div>
        <div class="metric-icon">
          <svg xmlns="http://www.w3.org/2000/svg" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><line x1="15" y1="9" x2="9" y2="15"/><line x1="9" y1="9" x2="15" y2="15"/></svg>
        </div>
      </div>

      <div class="metric-card metric-rate">
        <div class="metric-body">
          <span class="metric-label">Attendance Rate</span>
          <span class="metric-value">{{ metrics.attendanceRate }}%</span>
        </div>
        <div class="metric-icon">
          <svg xmlns="http://www.w3.org/2000/svg" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><line x1="18" y1="20" x2="18" y2="10"/><line x1="12" y1="20" x2="12" y2="4"/><line x1="6" y1="20" x2="6" y2="14"/></svg>
        </div>
      </div>
    </div>

    <!-- ─── Filter Toolbar ─── -->
    <div class="erp-card toolbar-card">
      <div class="toolbar-grid">
        <div class="form-group">
          <label>Search</label>
          <input
            v-model="searchTerm"
            type="text"
            placeholder="Employee name or code"
            class="erp-input"
          />
        </div>

        <div class="form-group">
          <label>Status</label>
          <select v-model="statusFilter" class="erp-select">
            <option value="">All Statuses</option>
            <option value="present">Present</option>
            <option value="late">Late</option>
            <option value="absent">Absent</option>
            <option value="half_day">Half Day</option>
          </select>
        </div>

        <div class="form-group">
          <label>From</label>
          <input v-model="startDateFilter" type="date" class="erp-input" @change="fetchAttendance" />
        </div>

        <div class="form-group">
          <label>To</label>
          <input v-model="endDateFilter" type="date" class="erp-input" @change="fetchAttendance" />
        </div>
      </div>
    </div>

    <!-- ─── Data Table ─── -->
    <div class="erp-card table-card">
      <div class="table-scroll">
        <table class="erp-table attendance-dash-table">
          <thead>
            <tr>
              <th>Employee</th>
              <th>Code</th>
              <th>Date</th>
              <th>Check In</th>
              <th>Check Out</th>
              <th>Late</th>
              <th>Worked</th>
              <th>Status</th>
              <th>Source</th>
              <th>Note</th>
              <th>Actions</th>
            </tr>
          </thead>

          <tbody>
            <!-- Loading skeleton -->
            <template v-if="isLoading">
              <tr
                v-for="row in skeletonRows"
                :key="`attendance-skeleton-${row}`"
                class="skeleton-row"
                aria-hidden="true"
              >
                <td colspan="11">
                  <div class="table-skeleton-line"></div>
                </td>
              </tr>
            </template>

            <!-- Empty state -->
            <tr v-else-if="filteredAttendance.length === 0" class="state-row">
              <td colspan="11">
                <div class="empty-state-box">
                  <svg xmlns="http://www.w3.org/2000/svg" width="36" height="36" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"><path d="M17.5 19H9a7 7 0 1 1 6.71-9h1.79a4.5 4.5 0 1 1 0 9Z"/></svg>
                  <p>No attendance records match your filters.</p>
                </div>
              </td>
            </tr>

            <!-- Data rows -->
            <tr v-else v-for="record in filteredAttendance" :key="record._id">
              <td>
                <div class="user-cell">
                  <div class="user-avatar">
                    {{ getEmployeeName(record).charAt(0).toUpperCase() }}
                  </div>
                  <span :title="getEmployeeName(record)">
                    {{ getEmployeeName(record) }}
                  </span>
                </div>
              </td>

              <td class="muted">{{ getEmployeeCode(record) }}</td>

              <td class="date-time-cell">{{ formatWorkDate(record) }}</td>

              <td class="date-time-cell" :title="formatDateTime(record.checkIn || record.checkInTime)">
                {{ formatTime(record.checkIn || record.checkInTime) }}
              </td>

              <td class="date-time-cell" :title="formatDateTime(record.checkOut || record.checkOutTime)">
                {{ formatTime(record.checkOut || record.checkOutTime) }}
              </td>

              <td>
                <span v-if="(record.lateMinutes || 0) > 0" class="late-badge">
                  {{ record.lateMinutes }} min
                </span>
                <span v-else class="muted">-</span>
              </td>

              <td>
                <span class="hours-display">
                  {{ Number(record.workedHours || record.workHours || 0).toFixed(1) }}h
                </span>
              </td>

              <td>
                <span class="status-pill" :class="resolveStatus(record)">
                  <span class="dot"></span>
                  {{ formatStatus(resolveStatus(record)) }}
                </span>
              </td>

              <td>
                <span class="source-tag" :class="record.source || 'qr'">
                  {{ (record.source || 'qr').toUpperCase() }}
                </span>
              </td>

              <td class="note-cell" :title="record.note || '-'">
                {{ record.note || '-' }}
              </td>

              <td>
                <div class="actions-inline">
                  <button @click="openEditModal(record)" class="erp-btn-soft" type="button">
                    Edit
                  </button>
                </div>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>

    <!-- ─── Edit Modal ─── -->
    <div v-if="showModal" class="modal-overlay">
      <div class="modal-content">
        <div class="modal-header">
          <div>
            <h3>Edit Attendance</h3>
            <p class="modal-subtitle">
              Correct attendance record if employee forgot to check in or check out.
            </p>
          </div>

          <button @click="closeModal" class="close-btn" type="button">✕</button>
        </div>

        <form @submit.prevent="saveAttendance" class="modal-form">
          <div class="form-row">
            <div class="form-group">
              <label>Check In</label>
              <input v-model="formData.checkIn" type="datetime-local" class="erp-input" />
            </div>

            <div class="form-group">
              <label>Check Out</label>
              <input v-model="formData.checkOut" type="datetime-local" class="erp-input" />
            </div>
          </div>

          <div class="form-row">
            <div class="form-group">
              <label>Status</label>
              <select v-model="formData.status" class="erp-select">
                <option value="present">Present</option>
                <option value="late">Late</option>
                <option value="absent">Absent</option>
                <option value="half_day">Half Day</option>
              </select>
            </div>

            <div class="form-group">
              <label>Worked Hours</label>
              <input v-model.number="formData.workedHours" type="number" min="0" step="0.01" class="erp-input" />
            </div>
          </div>

          <div class="form-group">
            <label>Note</label>
            <textarea
              v-model="formData.note"
              rows="4"
              placeholder="e.g. Corrected by admin"
              class="erp-textarea"
            ></textarea>
          </div>

          <div class="helper-box">
            <strong>Tip:</strong> Use this only when an employee forgot to check in, check out, or entered attendance incorrectly.
          </div>

          <div class="modal-footer">
            <button
              type="button"
              @click="deleteAttendance"
              class="erp-btn-danger"
              :disabled="isSaving || isDeleting"
            >
              {{ isDeleting ? 'Removing...' : 'Remove Attendance' }}
            </button>
            <div class="footer-right-actions">
              <button type="button" @click="closeModal" class="erp-btn-secondary">Cancel</button>
              <button type="submit" class="erp-btn" :disabled="isSaving || isDeleting">
                {{ isSaving ? 'Saving...' : 'Save Changes' }}
              </button>
            </div>
          </div>
        </form>
      </div>
    </div>
  </section>
</template>

<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue'
import { ApiError, apiFetch } from '../lib/adminApi'

// ─── Types ──────────────────────────────────────────────────────────────────────

type EmployeeRef = {
  _id?: string
  fullName?: string
  employeeCode?: string
  position?: string
  department?: string
}

type AttendanceRecord = {
  _id: string
  employeeId: EmployeeRef | string
  staffId?: EmployeeRef | string
  workDate: string
  attendanceDate?: string
  checkIn?: string
  checkOut?: string
  checkInTime?: string
  checkOutTime?: string
  status: 'present' | 'late' | 'absent' | 'half_day'
  attendanceStatus?: string
  workedHours: number
  workHours?: number
  lateMinutes?: number
  overtimeHours?: number
  earlyLeaveMinutes?: number
  note?: string
  source?: 'qr' | 'manual' | 'mobile'
}

type DashboardMetrics = {
  totalEmployeesPresentToday: number
  totalEmployeesAbsentToday: number
  totalEmployeesLateToday: number
  attendanceRate: number
}

// ─── State ──────────────────────────────────────────────────────────────────────

const attendance = ref<AttendanceRecord[]>([])
const isLoading = ref(true)
const isSaving = ref(false)
const isDeleting = ref(false)
const showModal = ref(false)
const currentAttendanceId = ref('')
const errorMessage = ref('')
const skeletonRows = Array.from({ length: 6 }, (_, index) => index)

const searchTerm = ref('')
const statusFilter = ref('')

const getCambodiaTodayStr = (): string => {
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Phnom_Penh',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(new Date())
}

const todayStr = getCambodiaTodayStr()
const startDateFilter = ref(todayStr)
const endDateFilter = ref(todayStr)

const metrics = ref({
  totalPresent: 0,
  totalLate: 0,
  totalAbsent: 0,
  attendanceRate: 0,
})

const formData = ref({
  checkIn: '',
  checkOut: '',
  status: 'present' as 'present' | 'late' | 'absent' | 'half_day',
  workedHours: 0,
  note: '',
})

// ─── Helpers ────────────────────────────────────────────────────────────────────

const resolveEmployeeRef = (record: AttendanceRecord): EmployeeRef | null => {
  // staffId is populated first (preferred), fallback to employeeId
  const ref = record.staffId || record.employeeId
  if (typeof ref === 'object' && ref !== null) return ref
  return null
}

const getEmployeeName = (record: AttendanceRecord): string => {
  const ref = resolveEmployeeRef(record)
  return ref?.fullName || 'Unknown Employee'
}

const getEmployeeCode = (record: AttendanceRecord): string => {
  const ref = resolveEmployeeRef(record)
  return ref?.employeeCode || '-'
}

const resolveStatus = (record: AttendanceRecord): string => {
  // attendanceStatus uses uppercase enum, status uses lowercase
  const raw = record.attendanceStatus || record.status || 'present'
  return raw.toLowerCase()
}

const formatStatus = (status: string): string => {
  if (status === 'half_day') return 'Half Day'
  return status.charAt(0).toUpperCase() + status.slice(1)
}

const formatWorkDate = (record: AttendanceRecord): string => {
  const dateStr = record.attendanceDate || record.workDate
  if (!dateStr) return '-'
  const d = new Date(dateStr + 'T00:00:00+07:00')
  if (Number.isNaN(d.getTime())) return dateStr
  return d.toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric', timeZone: 'Asia/Phnom_Penh' })
}

const formatDateTime = (value?: string): string => {
  if (!value) return '-'
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) return '-'
  return date.toLocaleString('en-US', { timeZone: 'Asia/Phnom_Penh' })
}

const formatTime = (value?: string): string => {
  if (!value) return '--:--'
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) return '--:--'
  return date.toLocaleTimeString('en-US', { hour: '2-digit', minute: '2-digit', hour12: true, timeZone: 'Asia/Phnom_Penh' })
}

const toDateTimeLocal = (value?: string) => {
  if (!value) return ''
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) return ''
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Phnom_Penh',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    hour12: false,
  }).formatToParts(date)
  const map: Record<string, string> = {}
  parts.forEach((p) => { map[p.type] = p.value })
  const hour = map.hour === '24' ? '00' : map.hour
  return `${map.year}-${map.month}-${map.day}T${hour}:${map.minute}`
}

// ─── Filtering ──────────────────────────────────────────────────────────────────

const filteredAttendance = computed(() => {
  return attendance.value.filter((record) => {
    const name = getEmployeeName(record).toLowerCase()
    const code = getEmployeeCode(record).toLowerCase()
    const search = searchTerm.value.toLowerCase().trim()

    const matchSearch = !search || name.includes(search) || code.includes(search)
    const matchStatus = !statusFilter.value || resolveStatus(record) === statusFilter.value

    return matchSearch && matchStatus
  })
})

// ─── API Calls ──────────────────────────────────────────────────────────────────

const fetchAttendance = async () => {
  isLoading.value = true
  errorMessage.value = ''

  try {
    // Build query params for date range
    const params = new URLSearchParams()
    if (startDateFilter.value) params.set('startDate', startDateFilter.value)
    if (endDateFilter.value) params.set('endDate', endDateFilter.value)

    const queryString = params.toString()
    const url = queryString ? `/attendance?${queryString}` : '/attendance'

    const data = await apiFetch<AttendanceRecord[]>(url)
    attendance.value = Array.isArray(data) ? data : []
  } catch (error) {
    errorMessage.value = error instanceof ApiError ? error.message : 'Unable to load attendance records.'
    attendance.value = []
  } finally {
    isLoading.value = false
  }
}

const fetchMetrics = async () => {
  try {
    const data = await apiFetch<DashboardMetrics>('/attendance/dashboard')
    metrics.value = {
      totalPresent: data.totalEmployeesPresentToday || 0,
      totalLate: data.totalEmployeesLateToday || 0,
      totalAbsent: data.totalEmployeesAbsentToday || 0,
      attendanceRate: data.attendanceRate || 0,
    }
  } catch (error) {
    // Metrics are non-critical, silently degrade
    console.warn('Unable to load dashboard metrics:', error)
  }
}

const refreshAll = async () => {
  await Promise.all([fetchAttendance(), fetchMetrics()])
}

// ─── Edit Modal ─────────────────────────────────────────────────────────────────

const openEditModal = (record: AttendanceRecord) => {
  currentAttendanceId.value = record._id
  formData.value = {
    checkIn: toDateTimeLocal(record.checkIn || record.checkInTime),
    checkOut: toDateTimeLocal(record.checkOut || record.checkOutTime),
    status: record.status || 'present',
    workedHours: record.workedHours || record.workHours || 0,
    note: record.note || '',
  }
  showModal.value = true
}

const closeModal = () => {
  showModal.value = false
}

const saveAttendance = async () => {
  isSaving.value = true

  const payload = {
    checkIn: formData.value.checkIn ? new Date(`${formData.value.checkIn}:00+07:00`).toISOString() : undefined,
    checkOut: formData.value.checkOut ? new Date(`${formData.value.checkOut}:00+07:00`).toISOString() : undefined,
    status: formData.value.status,
    workedHours: Number(formData.value.workedHours),
    note: formData.value.note,
  }

  try {
    await apiFetch(`/attendance/${currentAttendanceId.value}`, {
      method: 'PATCH',
      body: JSON.stringify(payload),
    })

    closeModal()
    await refreshAll()
  } catch (error) {
    errorMessage.value = error instanceof ApiError ? error.message : 'Unable to save attendance record.'
  } finally {
    isSaving.value = false
  }
}

const deleteAttendance = async () => {
  if (!currentAttendanceId.value) return
  if (!confirm('Are you sure you want to remove this attendance record? This action cannot be undone.')) {
    return
  }
  isDeleting.value = true

  try {
    await apiFetch(`/attendance/${currentAttendanceId.value}`, {
      method: 'DELETE',
    })

    closeModal()
    await refreshAll()
  } catch (error) {
    errorMessage.value = error instanceof ApiError ? error.message : 'Unable to remove attendance record.'
  } finally {
    isDeleting.value = false
  }
}

// ─── Lifecycle ──────────────────────────────────────────────────────────────────

onMounted(refreshAll)
</script>

<style scoped>
.attendance-page {
  display: grid;
  gap: 1.25rem;
  animation: fadeIn 0.3s ease;
}

@keyframes fadeIn {
  from { opacity: 0; transform: translateY(5px); }
  to { opacity: 1; transform: translateY(0); }
}

/* ─── Error Banner ─── */
.error-banner {
  background: #fff5f5;
  border-color: #fecaca;
  color: #991b1b;
}

/* ─── Metrics Grid ─── */
.metrics-grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(220px, 1fr));
  gap: 1rem;
}

.metric-card {
  display: flex;
  justify-content: space-between;
  align-items: center;
  background: var(--surface);
  padding: 1.25rem 1.5rem;
  border-radius: var(--radius-lg);
  border: 1px solid var(--border);
  box-shadow: var(--shadow-sm);
  transition: transform 0.2s ease, box-shadow 0.2s ease;
}

.metric-card:hover {
  transform: translateY(-3px);
  box-shadow: 0 8px 20px rgba(0, 0, 0, 0.06);
}

.metric-body {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
}

.metric-label {
  font-size: 0.8rem;
  font-weight: 700;
  color: var(--text-soft);
  text-transform: uppercase;
  letter-spacing: 0.04em;
}

.metric-value {
  font-size: 2rem;
  font-weight: 800;
  color: var(--text);
  letter-spacing: -0.03em;
  line-height: 1;
}

.metric-icon {
  padding: 0.6rem;
  border-radius: 12px;
  display: flex;
  align-items: center;
  justify-content: center;
}

.metric-present .metric-icon { background: #dcfce7; color: #16a34a; }
.metric-late .metric-icon { background: #fef3c7; color: #d97706; }
.metric-absent .metric-icon { background: #fee2e2; color: #dc2626; }
.metric-rate .metric-icon { background: #dbeafe; color: #2563eb; }

.metric-present .metric-value { color: #15803d; }
.metric-late .metric-value { color: #b45309; }
.metric-absent .metric-value { color: #b91c1c; }
.metric-rate .metric-value { color: #1d4ed8; }

/* ─── Table Specific ─── */
.attendance-dash-table {
  min-width: 1560px;
}

.attendance-dash-table th:nth-child(1),
.attendance-dash-table td:nth-child(1) {
  width: 220px;
}

.attendance-dash-table th:nth-child(2),
.attendance-dash-table td:nth-child(2) {
  width: 100px;
}

.attendance-dash-table th:nth-child(3),
.attendance-dash-table td:nth-child(3) {
  width: 130px;
}

.attendance-dash-table th:nth-child(4),
.attendance-dash-table td:nth-child(4) {
  width: 110px;
}

.attendance-dash-table th:nth-child(5),
.attendance-dash-table td:nth-child(5) {
  width: 110px;
}

.attendance-dash-table th:nth-child(6),
.attendance-dash-table td:nth-child(6) {
  width: 90px;
  text-align: center;
}

.attendance-dash-table th:nth-child(7),
.attendance-dash-table td:nth-child(7) {
  width: 80px;
  text-align: center;
}

.attendance-dash-table th:nth-child(8),
.attendance-dash-table td:nth-child(8) {
  width: 120px;
  text-align: center;
}

.attendance-dash-table th:nth-child(9),
.attendance-dash-table td:nth-child(9) {
  width: 80px;
  text-align: center;
}

.attendance-dash-table th:nth-child(10),
.attendance-dash-table td:nth-child(10) {
  width: 180px;
}

.attendance-dash-table th:nth-child(11),
.attendance-dash-table td:nth-child(11) {
  width: 100px;
  text-align: center;
}

/* ─── Late Badge ─── */
.late-badge {
  display: inline-flex;
  align-items: center;
  padding: 3px 10px;
  border-radius: 999px;
  background: #fef3c7;
  color: #92400e;
  font-size: 12px;
  font-weight: 700;
}

/* ─── Hours Display ─── */
.hours-display {
  font-weight: 600;
  color: var(--text);
  font-size: 13px;
}

/* ─── Source Tag ─── */
.source-tag {
  display: inline-flex;
  align-items: center;
  padding: 2px 8px;
  border-radius: 6px;
  font-size: 11px;
  font-weight: 800;
  letter-spacing: 0.04em;
  border: 1px solid var(--border);
}

.source-tag.qr {
  background: #eff6ff;
  color: #1d4ed8;
  border-color: #bfdbfe;
}

.source-tag.manual {
  background: #f3f4f6;
  color: #4b5563;
  border-color: #d1d5db;
}

.source-tag.mobile {
  background: #f0fdf4;
  color: #15803d;
  border-color: #bbf7d0;
}

/* ─── Empty State ─── */
.empty-state-box {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 0.75rem;
  padding: 2.5rem 1rem;
  color: var(--text-soft);
}

.empty-state-box svg {
  opacity: 0.4;
}

.empty-state-box p {
  margin: 0;
  font-size: 14px;
}

/* ─── Refresh Spin ─── */
@keyframes refreshSpin {
  from { transform: rotate(0deg); }
  to { transform: rotate(360deg); }
}

.refresh-spin {
  animation: refreshSpin 1s linear infinite;
}

/* ─── Modal Footer & Actions ─── */
.modal-footer {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-top: 1.5rem;
  padding-top: 1rem;
  border-top: 1px solid var(--border, #e2e8f0);
}

.footer-right-actions {
  display: flex;
  gap: 0.75rem;
}

.erp-btn-danger {
  background: #ef4444;
  color: #ffffff;
  border: none;
  padding: 0.5rem 1rem;
  border-radius: var(--radius-md, 8px);
  font-weight: 600;
  font-size: 0.875rem;
  cursor: pointer;
  transition: background 0.2s ease, transform 0.1s ease;
}

.erp-btn-danger:hover:not(:disabled) {
  background: #dc2626;
}

.erp-btn-danger:active:not(:disabled) {
  transform: scale(0.98);
}

.erp-btn-danger:disabled {
  opacity: 0.6;
  cursor: not-allowed;
}

/* ─── Responsive ─── */
@media (max-width: 768px) {
  .metrics-grid {
    grid-template-columns: repeat(2, 1fr);
  }

  .metric-value {
    font-size: 1.5rem;
  }
}

@media (max-width: 480px) {
  .metrics-grid {
    grid-template-columns: 1fr;
  }
}
</style>
