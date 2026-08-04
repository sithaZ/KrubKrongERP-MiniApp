import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/router/route_paths.dart';
import '../../../../core/core.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/common_widgets.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../providers/notifications_provider.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final currentUser = ref.watch(currentUserProvider);

    final notifications = ref.watch(notificationsProvider);

    // Filter notifications relevant to current user
    final userNotifications = notifications.where((n) {
      if (n.targetUserId == null && n.targetEmployeeId == null) return true;
      return n.targetUserId == currentUser?.id || n.targetEmployeeId == currentUser?.id;
    }).toList();

    return Scaffold(
      backgroundColor: isDark ? AppTheme.darkBg : AppTheme.lightBg,
      appBar: AppBar(
        title: Text(context.tr('Notifications')),
        actions: [
          if (userNotifications.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.clear_all_rounded),
              tooltip: context.tr('Clear All'),
              onPressed: () {
                ref.read(notificationsProvider.notifier).clearAll();
              },
            ),
        ],
      ),
      body: userNotifications.isEmpty
          ? EmptyStateWidget(
              message: context.tr('No notifications yet'),
              subMessage: context.tr('You will be alerted here when your day off schedule or system details are updated.'),
              icon: Icons.notifications_off_rounded,
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: userNotifications.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final item = userNotifications[index];
                final isDayOff = item.type == 'day_off';

                return Card(
                  elevation: item.isRead ? 0 : 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: item.isRead
                          ? (isDark ? AppTheme.darkBorder : AppTheme.lightBorder)
                          : Colors.deepOrange.withOpacity(0.5),
                      width: item.isRead ? 1 : 1.5,
                    ),
                  ),
                  color: item.isRead
                      ? (isDark ? AppTheme.darkSurface : AppTheme.lightSurface)
                      : (isDark ? const Color(0xFF2A1C15) : const Color(0xFFFFF7ED)),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      ref.read(notificationsProvider.notifier).markAsRead(item.id);
                      if (isDayOff) {
                        context.push(AppRoutePaths.dayOffSchedule);
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: isDayOff
                                  ? Colors.deepOrange.withOpacity(0.15)
                                  : AppTheme.primary.withOpacity(0.15),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              isDayOff ? Icons.event_busy_rounded : Icons.notifications_active_rounded,
                              color: isDayOff ? Colors.deepOrange : AppTheme.primary,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        item.title,
                                        style: TextStyle(
                                          fontWeight: item.isRead ? FontWeight.w600 : FontWeight.bold,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                    if (!item.isRead)
                                      Container(
                                        width: 8,
                                        height: 8,
                                        decoration: const BoxDecoration(
                                          color: Colors.deepOrange,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  item.message,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  DateFormat('MMM d, yyyy • hh:mm a').format(item.createdAt),
                                  style: const TextStyle(fontSize: 10, color: Colors.grey),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
