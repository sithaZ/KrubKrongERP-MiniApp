import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppNotification {
  final String id;
  final String title;
  final String message;
  final String type; // 'day_off', 'system', etc.
  final String? targetEmployeeId;
  final String? targetUserId;
  final DateTime createdAt;
  final bool isRead;

  AppNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.type,
    this.targetEmployeeId,
    this.targetUserId,
    required this.createdAt,
    this.isRead = false,
  });

  AppNotification copyWith({
    String? id,
    String? title,
    String? message,
    String? type,
    String? targetEmployeeId,
    String? targetUserId,
    DateTime? createdAt,
    bool? isRead,
  }) {
    return AppNotification(
      id: id ?? this.id,
      title: title ?? this.title,
      message: message ?? this.message,
      type: type ?? this.type,
      targetEmployeeId: targetEmployeeId ?? this.targetEmployeeId,
      targetUserId: targetUserId ?? this.targetUserId,
      createdAt: createdAt ?? this.createdAt,
      isRead: isRead ?? this.isRead,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'message': message,
        'type': type,
        'targetEmployeeId': targetEmployeeId,
        'targetUserId': targetUserId,
        'createdAt': createdAt.toIso8601String(),
        'isRead': isRead,
      };

  factory AppNotification.fromJson(Map<String, dynamic> json) => AppNotification(
        id: json['id'] ?? '',
        title: json['title'] ?? '',
        message: json['message'] ?? '',
        type: json['type'] ?? 'system',
        targetEmployeeId: json['targetEmployeeId'],
        targetUserId: json['targetUserId'],
        createdAt: DateTime.tryParse(json['createdAt'] ?? '') ?? DateTime.now(),
        isRead: json['isRead'] ?? false,
      );
}

class NotificationsNotifier extends StateNotifier<List<AppNotification>> {
  static const _storageKey = 'app_notifications_list';

  NotificationsNotifier() : super([]) {
    _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null) {
        final List<dynamic> decoded = jsonDecode(raw);
        final cutoffDate = DateTime.now().subtract(const Duration(days: 30));

        // Automatically prune notifications older than 30 days
        final activeNotifications = decoded
            .map((item) => AppNotification.fromJson(item))
            .where((n) => n.createdAt.isAfter(cutoffDate))
            .toList();

        state = activeNotifications;
        await _saveNotifications();
      }
    } catch (_) {}
  }

  Future<void> _saveNotifications() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = jsonEncode(state.map((n) => n.toJson()).toList());
      await prefs.setString(_storageKey, raw);
    } catch (_) {}
  }

  Future<void> addNotification({
    required String title,
    required String message,
    required String type,
    String? targetEmployeeId,
    String? targetUserId,
  }) async {
    final newNotification = AppNotification(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: title,
      message: message,
      type: type,
      targetEmployeeId: targetEmployeeId,
      targetUserId: targetUserId,
      createdAt: DateTime.now(),
      isRead: false,
    );

    final cutoffDate = DateTime.now().subtract(const Duration(days: 30));
    final updatedList = [newNotification, ...state]
        .where((n) => n.createdAt.isAfter(cutoffDate))
        .toList();

    state = updatedList;
    await _saveNotifications();
  }

  Future<void> markAsRead(String id) async {
    state = state.map((n) {
      if (n.id == id) {
        return n.copyWith(isRead: true);
      }
      return n;
    }).toList();
    await _saveNotifications();
  }

  Future<void> clearAll() async {
    state = [];
    await _saveNotifications();
  }
}

final notificationsProvider =
    StateNotifierProvider<NotificationsNotifier, List<AppNotification>>((ref) {
  return NotificationsNotifier();
});
