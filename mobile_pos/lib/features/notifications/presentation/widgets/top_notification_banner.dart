import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/router/route_paths.dart';
import '../../../../core/core.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../providers/notifications_provider.dart';

class TopNotificationBanner extends ConsumerWidget {
  const TopNotificationBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifications = ref.watch(notificationsProvider);
    final currentUser = ref.watch(currentUserProvider);

    final unreadNotifs = notifications.where((n) =>
        !n.isRead &&
        (n.targetUserId == currentUser?.id || n.targetEmployeeId == currentUser?.id)).toList();

    if (unreadNotifs.isEmpty) return const SizedBox.shrink();

    final latest = unreadNotifs.first;
    final isDayOff = latest.type == 'day_off';

    return Material(
      color: isDayOff ? const Color(0xFFFFF3E0) : const Color(0xFFE8EAF6),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isDayOff ? Colors.deepOrange.withOpacity(0.3) : const Color(0xFF3F51B5).withOpacity(0.3),
              width: 1,
            ),
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isDayOff ? Colors.deepOrange.withOpacity(0.15) : const Color(0xFF3F51B5).withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isDayOff ? Icons.notifications_active_rounded : Icons.info_rounded,
                  color: isDayOff ? Colors.deepOrange : const Color(0xFF3F51B5),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      latest.title,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: isDayOff ? Colors.deepOrange.shade900 : const Color(0xFF1A237E),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      latest.message,
                      style: TextStyle(
                        fontSize: 11,
                        color: isDayOff ? Colors.brown.shade800 : const Color(0xFF283593),
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () {
                  ref.read(notificationsProvider.notifier).markAsRead(latest.id);
                  if (isDayOff) {
                    context.push(AppRoutePaths.dayOffSchedule);
                  }
                },
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: isDayOff ? Colors.deepOrange : const Color(0xFF3F51B5),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: Text(
                  context.tr('View'),
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                icon: Icon(Icons.close_rounded, size: 18, color: Colors.grey.shade700),
                onPressed: () {
                  ref.read(notificationsProvider.notifier).markAsRead(latest.id);
                },
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
