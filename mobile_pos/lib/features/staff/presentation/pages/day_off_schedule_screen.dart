import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/core.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/common_widgets.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../notifications/presentation/providers/notifications_provider.dart';
import '../../domain/entities/employee.dart';
import '../providers/staff_provider.dart';

const List<String> kShortWeekDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

const List<Color> kStaffColorPalette = [
  Color(0xFFE65100), // Deep Orange
  Color(0xFF3F51B5), // Indigo
  Color(0xFF00897B), // Teal
  Color(0xFF8E24AA), // Purple
  Color(0xFF1E88E5), // Blue
  Color(0xFFD81B60), // Pink
  Color(0xFF43A047), // Green
  Color(0xFFF57C00), // Amber Dark
  Color(0xFF5E35B1), // Deep Purple
];

Color getStaffColor(int index, String empId) {
  final charSum = empId.codeUnits.fold(0, (prev, element) => prev + element);
  return kStaffColorPalette[(index + charSum) % kStaffColorPalette.length];
}

/// Day Off Schedule Screen with Distinct Owner/Manager & Staff Color Styling
class DayOffScheduleScreen extends ConsumerStatefulWidget {
  const DayOffScheduleScreen({super.key});

  @override
  ConsumerState<DayOffScheduleScreen> createState() => _DayOffScheduleScreenState();
}

class _DayOffScheduleScreenState extends ConsumerState<DayOffScheduleScreen> {
  DateTime _focusedMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
  String? _selectedEmployeeId; // null = All staff (for Manager/Owner)

  void _previousMonth() {
    setState(() {
      _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month - 1, 1);
    });
  }

  void _nextMonth() {
    setState(() {
      _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month + 1, 1);
    });
  }

  void _resetToCurrentMonth() {
    setState(() {
      _focusedMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final currentUser = ref.watch(currentUserProvider);
    final isOwnerOrAdmin = currentUser?.isOwnerOrAdmin ?? false;
    final isManager = currentUser?.isManager ?? false;
    final canManage = isOwnerOrAdmin || isManager;

    final employeesAsync = ref.watch(employeesProvider);

    // Primary accent color based on user role
    final roleAccentColor = isOwnerOrAdmin
        ? const Color(0xFF6366F1) // Purple/Indigo for Owner
        : (isManager
            ? const Color(0xFF0EA5E9) // Sky Blue for Manager
            : Colors.deepOrange); // Orange for Employee

    return Scaffold(
      backgroundColor: isDark ? AppTheme.darkBg : AppTheme.lightBg,
      appBar: AppBar(
        title: Text(canManage ? context.tr('Staff Day Off Calendar') : context.tr('My Day Off Calendar')),
        backgroundColor: canManage ? roleAccentColor.withOpacity(isDark ? 0.3 : 0.9) : null,
        foregroundColor: canManage ? Colors.white : null,
        actions: [
          IconButton(
            icon: const Icon(Icons.today_rounded),
            tooltip: context.tr('Current Month'),
            onPressed: _resetToCurrentMonth,
          ),
          if (canManage)
            IconButton(
              icon: const Icon(Icons.add_task_rounded),
              tooltip: context.tr('Set Day Off'),
              onPressed: () => _openSetDayOffDialog(context, ref, null, null),
            ),
        ],
      ),
      body: employeesAsync.when(
        data: (employees) {
          if (employees.isEmpty) {
            return EmptyStateWidget(
              message: context.tr('No staff members found'),
              subMessage: context.tr('Add staff to configure their day off schedule.'),
              icon: Icons.event_busy_rounded,
            );
          }

          // If current user is staff, auto-filter to their record
          final myEmployee = employees.firstWhere(
            (e) => e.userId == currentUser?.id || e.email.toLowerCase() == currentUser?.email.toLowerCase(),
            orElse: () => employees.first,
          );

          final selectedEmployee = canManage
              ? (_selectedEmployeeId != null
                  ? employees.firstWhere((e) => e.id == _selectedEmployeeId, orElse: () => employees.first)
                  : null)
              : myEmployee;

          return Column(
            children: [
              // Role View Badge Header & Staff Selector
              if (canManage) ...[
                _buildRoleViewHeader(context, isOwnerOrAdmin, isManager, roleAccentColor, isDark),
                _buildStaffFilterBar(context, employees, isDark),
              ] else ...[
                _buildStaffBanner(context, myEmployee, isDark),
              ],

              const SizedBox(height: 4),

              // Calendar Month Navigation Header
              _buildMonthHeader(context, isDark, roleAccentColor),

              const SizedBox(height: 6),

              // Calendar Grid View
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Column(
                    children: [
                      // Weekday Headers
                      _buildWeekdayHeaderRow(isDark),

                      const SizedBox(height: 6),

                      // Month Days Grid
                      _buildMonthDaysGrid(
                        context,
                        employees: employees,
                        selectedEmployee: selectedEmployee,
                        canManage: canManage,
                        isDark: isDark,
                        roleAccentColor: roleAccentColor,
                      ),

                      const SizedBox(height: 16),

                      // Legend & Monthly Summary Card
                      _buildMonthSummaryCard(
                        context,
                        employees: employees,
                        selectedEmployee: selectedEmployee,
                        canManage: canManage,
                        isDark: isDark,
                        roleAccentColor: roleAccentColor,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
        loading: () => const AppLoadingIndicator(),
        error: (error, _) => AppErrorWidget(
          message: error.toString(),
          onRetry: () => ref.refresh(employeesProvider),
        ),
      ),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () => _openSetDayOffDialog(context, ref, null, null),
              backgroundColor: roleAccentColor,
              icon: const Icon(Icons.edit_calendar_rounded, color: Colors.white),
              label: Text(
                context.tr('Set Day Off Date'),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            )
          : null,
    );
  }

  Widget _buildRoleViewHeader(
    BuildContext context,
    bool isOwner,
    bool isManager,
    Color roleAccentColor,
    bool isDark,
  ) {
    final title = isOwner
        ? context.tr('Owner View - Full Staff Schedule Control')
        : context.tr('Manager View - Staff Schedule Overview');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: roleAccentColor.withOpacity(isDark ? 0.2 : 0.1),
        border: Border(
          bottom: BorderSide(color: roleAccentColor.withOpacity(0.3)),
        ),
      ),
      child: Row(
        children: [
          Icon(
            isOwner ? Icons.workspace_premium_rounded : Icons.admin_panel_settings_rounded,
            size: 18,
            color: roleAccentColor,
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: roleAccentColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStaffFilterBar(BuildContext context, List<Employee> employees, bool isDark) {
    return Container(
      height: 48,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          // "All Staff" Chip
          ChoiceChip(
            label: Text(context.tr('All Staff (${employees.length})')),
            selected: _selectedEmployeeId == null,
            selectedColor: const Color(0xFF6366F1),
            labelStyle: TextStyle(
              color: _selectedEmployeeId == null ? Colors.white : (isDark ? Colors.white70 : Colors.black87),
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
            onSelected: (_) => setState(() => _selectedEmployeeId = null),
          ),
          const SizedBox(width: 8),

          // Individual Staff Chips with unique staff colors
          ...employees.asMap().entries.map((entry) {
            final idx = entry.key;
            final emp = entry.value;
            final isSelected = _selectedEmployeeId == emp.id;
            final empColor = getStaffColor(idx, emp.id);

            final offCountThisMonth = emp.specificDatesOff.where((d) {
              final parsed = DateTime.tryParse(d);
              return parsed != null &&
                  parsed.year == _focusedMonth.year &&
                  parsed.month == _focusedMonth.month;
            }).length;

            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                avatar: CircleAvatar(
                  backgroundColor: isSelected ? Colors.white : empColor,
                  radius: 10,
                  child: Text(
                    emp.fullName.substring(0, 1).toUpperCase(),
                    style: TextStyle(
                      color: isSelected ? empColor : Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                label: Text('${emp.fullName}${offCountThisMonth > 0 ? ' ($offCountThisMonth off)' : ''}'),
                selected: isSelected,
                selectedColor: empColor,
                labelStyle: TextStyle(
                  color: isSelected ? Colors.white : (isDark ? Colors.white70 : Colors.black87),
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  fontSize: 12,
                ),
                onSelected: (_) => setState(() => _selectedEmployeeId = emp.id),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildStaffBanner(BuildContext context, Employee myEmployee, bool isDark) {
    final offDatesThisMonth = myEmployee.specificDatesOff.where((d) {
      final parsed = DateTime.tryParse(d);
      return parsed != null &&
          parsed.year == _focusedMonth.year &&
          parsed.month == _focusedMonth.month;
    }).toList();

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurface : AppTheme.lightSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isDark ? AppTheme.darkBorder : AppTheme.lightBorder),
        gradient: LinearGradient(
          colors: isDark
              ? [AppTheme.darkSurface, const Color(0xFF1E293B)]
              : [Colors.orange.shade50, Colors.amber.shade50],
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.deepOrange.withOpacity(0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.event_available_rounded, color: Colors.deepOrange, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${context.tr('Off Days in')} ${DateFormat('MMMM yyyy').format(_focusedMonth)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  offDatesThisMonth.isNotEmpty
                      ? '${offDatesThisMonth.length} ${context.tr('Day(s) Off Scheduled')}'
                      : context.tr('No day off scheduled for this month'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.deepOrange,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMonthHeader(BuildContext context, bool isDark, Color roleAccentColor) {
    final theme = Theme.of(context);
    final monthStr = DateFormat('MMMM yyyy').format(_focusedMonth);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurface : AppTheme.lightSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isDark ? AppTheme.darkBorder : AppTheme.lightBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: Icon(Icons.chevron_left_rounded, color: roleAccentColor),
            onPressed: _previousMonth,
            tooltip: context.tr('Previous Month'),
          ),
          Text(
            monthStr,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          IconButton(
            icon: Icon(Icons.chevron_right_rounded, color: roleAccentColor),
            onPressed: _nextMonth,
            tooltip: context.tr('Next Month'),
          ),
        ],
      ),
    );
  }

  Widget _buildWeekdayHeaderRow(bool isDark) {
    return Row(
      children: kShortWeekDays.map((day) {
        final isWeekend = day == 'Sat' || day == 'Sun';
        return Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            alignment: Alignment.center,
            child: Text(
              day,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isWeekend
                    ? Colors.deepOrange
                    : (isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildMonthDaysGrid(
    BuildContext context, {
    required List<Employee> employees,
    required Employee? selectedEmployee,
    required bool canManage,
    required bool isDark,
    required Color roleAccentColor,
  }) {
    final firstDayOfMonth = DateTime(_focusedMonth.year, _focusedMonth.month, 1);
    final daysInMonth = DateTime(_focusedMonth.year, _focusedMonth.month + 1, 0).day;
    
    final firstWeekday = firstDayOfMonth.weekday;
    final leadingEmptyDays = firstWeekday - 1;

    final totalGridCells = leadingEmptyDays + daysInMonth;
    final rowCount = (totalGridCells / 7).ceil();

    final today = DateTime.now();

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: rowCount * 7,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        childAspectRatio: 0.85,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
      ),
      itemBuilder: (context, index) {
        final dayOffset = index - leadingEmptyDays;
        if (dayOffset < 0 || dayOffset >= daysInMonth) {
          return const SizedBox.shrink();
        }

        final dayNumber = dayOffset + 1;
        final dateObj = DateTime(_focusedMonth.year, _focusedMonth.month, dayNumber);
        final dateStr = DateFormat('yyyy-MM-dd').format(dateObj);

        final isToday = today.year == dateObj.year &&
            today.month == dateObj.month &&
            today.day == dateObj.day;

        // Staff members off on this date
        final staffOffToday = employees.where((e) {
          if (selectedEmployee != null && e.id != selectedEmployee.id) return false;
          return e.specificDatesOff.contains(dateStr);
        }).toList();

        final hasOff = staffOffToday.isNotEmpty;

        // Primary color for this day cell
        final primaryCellColor = selectedEmployee != null
            ? getStaffColor(employees.indexOf(selectedEmployee), selectedEmployee.id)
            : (hasOff ? (staffOffToday.length == 1 ? getStaffColor(employees.indexOf(staffOffToday.first), staffOffToday.first.id) : roleAccentColor) : roleAccentColor);

        return GestureDetector(
          onTap: () => _onDayTapped(context, dateStr, staffOffToday, canManage, employees),
          child: Container(
            decoration: BoxDecoration(
              color: hasOff
                  ? primaryCellColor.withOpacity(isDark ? 0.25 : 0.12)
                  : (isDark ? AppTheme.darkSurface : AppTheme.lightSurface),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isToday
                    ? primaryCellColor
                    : (hasOff
                        ? primaryCellColor.withOpacity(0.6)
                        : (isDark ? AppTheme.darkBorder : AppTheme.lightBorder)),
                width: isToday ? 2.5 : 1,
              ),
            ),
            child: Stack(
              children: [
                // Day Number
                Positioned(
                  top: 5,
                  left: 5,
                  child: Text(
                    '$dayNumber',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isToday || hasOff ? FontWeight.bold : FontWeight.normal,
                      color: isToday
                          ? primaryCellColor
                          : (hasOff ? primaryCellColor : (isDark ? Colors.white : Colors.black87)),
                    ),
                  ),
                ),

                // Multi-staff Pills / Badge
                if (hasOff)
                  Positioned(
                    bottom: 4,
                    left: 2,
                    right: 2,
                    child: selectedEmployee != null
                        ? Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                            decoration: BoxDecoration(
                              color: primaryCellColor,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              context.tr('OFF'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: staffOffToday.take(2).map((emp) {
                              final empIdx = employees.indexOf(emp);
                              final empColor = getStaffColor(empIdx, emp.id);

                              return Container(
                                margin: const EdgeInsets.only(bottom: 2),
                                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                                decoration: BoxDecoration(
                                  color: empColor,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  emp.fullName.split(' ').first,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 8,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            }).toList(),
                          ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMonthSummaryCard(
    BuildContext context, {
    required List<Employee> employees,
    required Employee? selectedEmployee,
    required bool canManage,
    required bool isDark,
    required Color roleAccentColor,
  }) {
    final cardBg = isDark ? AppTheme.darkSurface : AppTheme.lightSurface;
    final border = isDark ? AppTheme.darkBorder : AppTheme.lightBorder;

    final daysInCurrentMonthOff = <String, List<Employee>>{};

    for (final emp in employees) {
      if (selectedEmployee != null && emp.id != selectedEmployee.id) continue;
      for (final dateStr in emp.specificDatesOff) {
        final parsed = DateTime.tryParse(dateStr);
        if (parsed != null &&
            parsed.year == _focusedMonth.year &&
            parsed.month == _focusedMonth.month) {
          daysInCurrentMonthOff.putIfAbsent(dateStr, () => []).add(emp);
        }
      }
    }

    final sortedDates = daysInCurrentMonthOff.keys.toList()..sort();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.list_alt_rounded, size: 18, color: roleAccentColor),
              const SizedBox(width: 8),
              Text(
                '${context.tr('Scheduled Off Dates')} (${DateFormat('MMMM yyyy').format(_focusedMonth)})',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (sortedDates.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                context.tr('No day off scheduled for this month.'),
                style: TextStyle(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: isDark ? AppTheme.darkTextDisabled : AppTheme.lightTextDisabled,
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: sortedDates.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, idx) {
                final dateStr = sortedDates[idx];
                final dateObj = DateTime.tryParse(dateStr);
                final formattedDate = dateObj != null ? DateFormat('EEE, MMM d').format(dateObj) : dateStr;
                final offStaffList = daysInCurrentMonthOff[dateStr]!;

                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: isDark ? AppTheme.darkBg : AppTheme.lightBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: roleAccentColor.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          formattedDate,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: roleAccentColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: offStaffList.map((emp) {
                            final empIdx = employees.indexOf(emp);
                            final empColor = getStaffColor(empIdx, emp.id);

                            return Chip(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                              backgroundColor: empColor.withOpacity(0.15),
                              avatar: CircleAvatar(
                                radius: 8,
                                backgroundColor: empColor,
                                child: Text(
                                  emp.fullName.substring(0, 1).toUpperCase(),
                                  style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold),
                                ),
                              ),
                              label: Text(
                                emp.fullName,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: empColor,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      if (canManage)
                        IconButton(
                          icon: Icon(Icons.edit_calendar, size: 16, color: roleAccentColor),
                          onPressed: () => _onDayTapped(context, dateStr, offStaffList, canManage, employees),
                        ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  void _onDayTapped(
    BuildContext context,
    String dateStr,
    List<Employee> offStaffList,
    bool canManage,
    List<Employee> allEmployees,
  ) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        final dateObj = DateTime.tryParse(dateStr);
        final formattedDate = dateObj != null ? DateFormat('EEEE, MMMM d, yyyy').format(dateObj) : dateStr;

        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.event_rounded, color: Color(0xFF6366F1)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      formattedDate,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 8),

              Text(
                context.tr('Staff Scheduled Off:'),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 8),

              if (offStaffList.isEmpty)
                Text(
                  context.tr('No staff scheduled off on this day.'),
                  style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: Colors.grey),
                )
              else
                ...offStaffList.map((emp) {
                  final empIdx = allEmployees.indexOf(emp);
                  final empColor = getStaffColor(empIdx, emp.id);

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 12,
                          backgroundColor: empColor,
                          child: Text(
                            emp.fullName.substring(0, 1).toUpperCase(),
                            style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Row(
                            children: [
                              Text(
                                emp.fullName,
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: empColor),
                              ),
                              const SizedBox(width: 6),
                              Text('(${emp.position})', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                            ],
                          ),
                        ),
                        if (canManage)
                          IconButton(
                            icon: const Icon(Icons.delete_outline_rounded, color: Colors.red, size: 20),
                            tooltip: context.tr('Delete Day Off'),
                            onPressed: () {
                              _confirmDeleteDayOff(context, ref, emp, dateStr);
                            },
                          ),
                      ],
                    ),
                  );
                }),

              const SizedBox(height: 20),

              if (canManage)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      _openSetDayOffDialog(context, ref, null, dateStr);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF6366F1),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    icon: const Icon(Icons.edit_calendar, color: Colors.white, size: 18),
                    label: Text(
                      context.tr('Manage Off Schedule for this Date'),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  void _confirmDeleteDayOff(
    BuildContext context,
    WidgetRef ref,
    Employee employee,
    String dateStr,
  ) {
    final dateObj = DateTime.tryParse(dateStr);
    final formattedDate = dateObj != null ? DateFormat('EEEE, MMM d, yyyy').format(dateObj) : dateStr;

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.delete_forever_rounded, color: Colors.red),
            const SizedBox(width: 8),
            Text(context.tr('Remove Day Off')),
          ],
        ),
        content: Text(
          '${context.tr('Are you sure you want to remove day off on')} $formattedDate ${context.tr('for')} ${employee.fullName}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.tr('Cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              final titleStr = context.tr('Day Off Schedule Removed');
              final prefixMsgStr = context.tr('Your day off on');
              final suffixMsgStr = context.tr('has been removed by your manager.');
              final snackMsgStr = '${context.tr('Day off removed for')} ${employee.fullName}';
              final scaffoldMessenger = ScaffoldMessenger.of(context);

              Navigator.pop(dialogContext); // Close confirm dialog
              Navigator.pop(context); // Close bottom sheet

              final updatedDates = List<String>.from(employee.specificDatesOff)..remove(dateStr);
              final updatedEmp = employee.copyWith(specificDatesOff: updatedDates);

              ref.read(staffNotifierProvider.notifier).updateEmployee(
                updatedEmp,
                () {
                  // Trigger cancellation alert notification safely
                  ref.read(notificationsProvider.notifier).addNotification(
                        title: titleStr,
                        message: '$prefixMsgStr $formattedDate $suffixMsgStr',
                        type: 'day_off',
                        targetEmployeeId: employee.id,
                        targetUserId: employee.userId,
                      );

                  ref.refresh(employeesProvider);
                  scaffoldMessenger.showSnackBar(
                    SnackBar(
                      content: Text(snackMsgStr),
                      backgroundColor: Colors.orange,
                    ),
                  );
                },
              );
            },
            child: Text(context.tr('Remove'), style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _openSetDayOffDialog(
    BuildContext context,
    WidgetRef ref,
    Employee? targetEmployee,
    String? initialDate,
  ) {
    showDialog(
      context: context,
      builder: (context) => SetDayOffDialog(
        employee: targetEmployee,
        initialDate: initialDate,
      ),
    );
  }
}

/// Dialog for Owner / Manager to set or toggle specific day off dates for staff
class SetDayOffDialog extends ConsumerStatefulWidget {
  final Employee? employee;
  final String? initialDate;

  const SetDayOffDialog({super.key, this.employee, this.initialDate});

  @override
  ConsumerState<SetDayOffDialog> createState() => _SetDayOffDialogState();
}

class _SetDayOffDialogState extends ConsumerState<SetDayOffDialog> {
  Employee? _selectedEmployee;
  late List<String> _specificDatesOff;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selectedEmployee = widget.employee;
    _specificDatesOff = List<String>.from(widget.employee?.specificDatesOff ?? []);

    if (widget.initialDate != null && !_specificDatesOff.contains(widget.initialDate)) {
      _specificDatesOff.add(widget.initialDate!);
    }
  }

  Future<void> _addSpecificDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 30)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      final formatted = DateFormat('yyyy-MM-dd').format(picked);
      if (!_specificDatesOff.contains(formatted)) {
        setState(() {
          _specificDatesOff.add(formatted);
          _specificDatesOff.sort();
        });
      }
    }
  }

  Future<void> _save() async {
    if (_selectedEmployee == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr('Please select an employee')),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _saving = true);

    final updatedEmployee = _selectedEmployee!.copyWith(
      specificDatesOff: _specificDatesOff,
    );

    final notifTitle = context.tr('Day Off Schedule Alert');
    final notifMsgPrefix = context.tr('Your manager has updated your day off dates:');
    final noDatesStr = context.tr('No day off dates');
    final successMsgStr = '${context.tr('Day off dates updated successfully!')} ${context.tr('Notification sent to staff.')}';
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    ref.read(staffNotifierProvider.notifier).updateEmployee(
      updatedEmployee,
      () {
        final datesSummary = _specificDatesOff.isEmpty
            ? noDatesStr
            : _specificDatesOff.join(', ');

        // Trigger notification alert to target employee safely
        ref.read(notificationsProvider.notifier).addNotification(
              title: notifTitle,
              message: '$notifMsgPrefix $datesSummary',
              type: 'day_off',
              targetEmployeeId: _selectedEmployee!.id,
              targetUserId: _selectedEmployee!.userId,
            );

        ref.refresh(employeesProvider);
        if (mounted) {
          setState(() => _saving = false);
        }
        navigator.pop();
        scaffoldMessenger.showSnackBar(
          SnackBar(
            content: Text(successMsgStr),
            backgroundColor: Colors.green,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final employeesAsync = ref.watch(employeesProvider);

    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.event_busy_rounded, color: Color(0xFF6366F1)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _selectedEmployee != null
                  ? '${context.tr('Set Day Off')}: ${_selectedEmployee!.fullName}'
                  : context.tr('Set Staff Day Off Dates'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Employee Selection if not pre-selected
              if (widget.employee == null) ...[
                employeesAsync.when(
                  data: (employees) => DropdownButtonFormField<Employee>(
                    value: _selectedEmployee,
                    decoration: InputDecoration(
                      labelText: context.tr('Select Staff Member'),
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.person_outline),
                    ),
                    items: employees.map((emp) {
                      return DropdownMenuItem<Employee>(
                        value: emp,
                        child: Text('${emp.fullName} (${emp.position})'),
                      );
                    }).toList(),
                    onChanged: (val) {
                      setState(() {
                        _selectedEmployee = val;
                        if (val != null) {
                          _specificDatesOff = List<String>.from(val.specificDatesOff);
                        }
                      });
                    },
                  ),
                  loading: () => const AppLoadingIndicator(),
                  error: (e, _) => Text(e.toString()),
                ),
                const SizedBox(height: 16),
              ],

              // Specific Dates Off Section
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    context.tr('Selected Day Off Dates'),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  ElevatedButton.icon(
                    onPressed: _addSpecificDate,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF6366F1),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    ),
                    icon: const Icon(Icons.calendar_month, size: 16, color: Colors.white),
                    label: Text(context.tr('Add Date'), style: const TextStyle(fontSize: 12, color: Colors.white)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                context.tr('Select specific calendar dates for this staff member to take off:'),
                style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 12),

              if (_specificDatesOff.isEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.grey.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    context.tr('No day off dates assigned yet. Tap "Add Date" to select dates.'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: Colors.grey),
                  ),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _specificDatesOff.map((dateStr) {
                    final dateObj = DateTime.tryParse(dateStr);
                    final formattedDate = dateObj != null ? DateFormat('EEE, MMM d, yyyy').format(dateObj) : dateStr;

                    return Chip(
                      label: Text(
                        formattedDate,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF6366F1)),
                      ),
                      backgroundColor: const Color(0xFF6366F1).withOpacity(0.12),
                      deleteIcon: const Icon(Icons.close, size: 14, color: Color(0xFF6366F1)),
                      onDeleted: () {
                        setState(() {
                          _specificDatesOff.remove(dateStr);
                        });
                      },
                    );
                  }).toList(),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(context.tr('Cancel')),
        ),
        ElevatedButton.icon(
          onPressed: _saving ? null : _save,
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF6366F1)),
          icon: _saving
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.save_rounded, size: 16, color: Colors.white),
          label: Text(context.tr('Save Schedule'), style: const TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}
