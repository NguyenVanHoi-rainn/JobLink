import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../models/app_notification.dart';
import '../../models/chat_conversation.dart';
import '../../services/chat_service.dart';
import '../../services/notification_service.dart';
import '../../services/push_notification_service.dart';

import '../worker/chat_screen.dart';
import 'employer_application_detail_screen.dart';

class EmployerNotificationsScreen extends StatefulWidget {
  const EmployerNotificationsScreen({
    super.key,
  });

  @override
  State<EmployerNotificationsScreen> createState() =>
      _EmployerNotificationsScreenState();
}

class _EmployerNotificationsScreenState
    extends State<EmployerNotificationsScreen> {
  static const Color _primary = Color(0xFF2563EB);
  static const Color _background = Color(0xFFF6F8FC);

  final NotificationService _notificationService = NotificationService();
  final ChatService _chatService = ChatService();

  List<AppNotification> _notifications = [];

  bool _loading = true;
  bool _markingAll = false;
  bool _onlyUnread = false;

  String? _error;

  StreamSubscription<void>? _notificationSubscription;

  int get _unreadCount =>
      _notifications.where((item) => !item.isRead).length;

  bool get _hasUnread => _unreadCount > 0;

  List<AppNotification> get _visibleNotifications {
    if (!_onlyUnread) return _notifications;
    return _notifications.where((item) => !item.isRead).toList();
  }

  @override
  void initState() {
    super.initState();

    _load();

    _notificationSubscription =
        PushNotificationService.instance.onNotificationReceived.listen(
              (_) {
            _load();
          },
        );
  }

  @override
  void dispose() {
    _notificationSubscription?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final data = await _notificationService.getNotifications();

      if (!mounted) {
        return;
      }

      setState(() {
        _notifications = data;
      });
    } on DioException catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        _error = _dioErrorMessage(
          e,
          fallback: 'Không thể tải thông báo',
        );
      });
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        _error = 'Không thể tải thông báo';
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _markAllAsRead() async {
    if (_markingAll || !_hasUnread) {
      return;
    }

    setState(() {
      _markingAll = true;
    });

    try {
      await _notificationService.markAllAsRead();

      if (!mounted) {
        return;
      }

      setState(() {
        _notifications = _notifications
            .map((item) => item.copyWith(isRead: true))
            .toList();
      });

      _showMessage('Đã đánh dấu tất cả thông báo là đã đọc');
    } catch (_) {
      _showMessage(
        'Không thể đánh dấu thông báo',
        error: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          _markingAll = false;
        });
      }
    }
  }

  Future<void> _handleNotificationTap(
      AppNotification notification,
      ) async {
    var current = notification;

    if (!notification.isRead) {
      try {
        current = await _notificationService.markAsRead(
          notification.id,
        );

        if (!mounted) {
          return;
        }

        setState(() {
          _notifications = _notifications.map((item) {
            if (item.id == current.id) {
              return current;
            }
            return item;
          }).toList();
        });
      } catch (_) {
        _showMessage(
          'Không thể đánh dấu đã đọc',
          error: true,
        );
        return;
      }
    }

    final referenceType = current.referenceType;
    final referenceId = current.referenceId;

    if (referenceId == null || referenceId.isEmpty) {
      return;
    }

    if (referenceType == 'APPLICATION') {
      await _openApplication(referenceId);
      return;
    }

    if (referenceType == 'CONVERSATION') {
      await _openConversation(referenceId);
    }
  }

  Future<void> _openApplication(
      String applicationId,
      ) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EmployerApplicationDetailScreen(
          applicationId: applicationId,
        ),
      ),
    );

    if (!mounted) {
      return;
    }

    await _load();
  }

  Future<void> _openConversation(
      String conversationId,
      ) async {
    try {
      final conversations = await _chatService.getConversations();

      ChatConversation? target;

      for (final conversation in conversations) {
        if (conversation.id == conversationId) {
          target = conversation;
          break;
        }
      }

      if (!mounted) {
        return;
      }

      if (target == null) {
        _showMessage(
          'Cuộc trò chuyện không còn khả dụng',
          error: true,
        );
        return;
      }

      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            conversation: target!,
          ),
        ),
      );

      if (!mounted) {
        return;
      }

      await _load();
    } catch (_) {
      _showMessage(
        'Không thể mở cuộc trò chuyện',
        error: true,
      );
    }
  }

  String _dioErrorMessage(
      DioException error, {
        required String fallback,
      }) {
    final data = error.response?.data;

    if (data is Map && data['message'] != null) {
      final message = data['message'];

      if (message is List) {
        return message.join('\n');
      }

      return message.toString();
    }

    return fallback;
  }

  void _showMessage(
      String message, {
        bool error = false,
      }) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: error ? Colors.red.shade700 : null,
          content: Text(message),
        ),
      );
  }

  IconData _iconForType(String type) {
    switch (type) {
      case 'APPLICATION_CREATED':
        return Icons.person_add_alt_1_rounded;

      case 'APPLICATION_WITHDRAWN':
        return Icons.person_remove_alt_1_rounded;

      case 'CHAT_MESSAGE':
        return Icons.chat_bubble_outline_rounded;

      case 'EMPLOYER_VERIFICATION':
      case 'VERIFICATION':
        return Icons.verified_user_outlined;

      case 'REPORT':
        return Icons.report_outlined;

      default:
        return Icons.notifications_none_rounded;
    }
  }

  Color _colorForType(String type) {
    switch (type) {
      case 'APPLICATION_CREATED':
        return const Color(0xFF16A34A);

      case 'APPLICATION_WITHDRAWN':
        return const Color(0xFFD97706);

      case 'CHAT_MESSAGE':
        return const Color(0xFF2563EB);

      case 'EMPLOYER_VERIFICATION':
      case 'VERIFICATION':
        return const Color(0xFF7C3AED);

      case 'REPORT':
        return const Color(0xFFDC2626);

      default:
        return const Color(0xFF475569);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: const Color(0xFFE2E8F0)),
        ),
        title: Row(
          children: [
            const Text(
              'Thông báo',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0F172A),
              ),
            ),
            if (_unreadCount > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 2.5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFBFDBFE)),
                ),
                child: Text(
                  '$_unreadCount mới',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _primary,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: _hasUnread && !_markingAll ? _markAllAsRead : null,
            style: TextButton.styleFrom(
              foregroundColor: _primary,
              disabledForegroundColor: const Color(0xFF94A3B8),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            icon: _markingAll
                ? const SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
                : const Icon(Icons.done_all_rounded, size: 18),
            label: const Text(
              'Đọc tất cả',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        color: _primary,
        onRefresh: _load,
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (_error != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 48, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  size: 44,
                  color: Colors.redAccent,
                ),
                const SizedBox(height: 12),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Thử lại'),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (_notifications.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 48, 16, 24),
        children: [
          _buildEmptyCard(
            title: 'Chưa có thông báo',
            subtitle:
            'Thông báo về hồ sơ ứng viên, lịch hẹn và tin nhắn sẽ xuất hiện tại đây.',
          ),
        ],
      );
    }

    final visibleList = _visibleNotifications;

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      itemCount: visibleList.isEmpty ? 2 : visibleList.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Row(
            children: [
              _FilterChipPill(
                label: 'Tất cả (${_notifications.length})',
                selected: !_onlyUnread,
                onTap: () => setState(() => _onlyUnread = false),
              ),
              const SizedBox(width: 8),
              _FilterChipPill(
                label: 'Chưa đọc ($_unreadCount)',
                selected: _onlyUnread,
                onTap: () => setState(() => _onlyUnread = true),
              ),
            ],
          );
        }

        if (visibleList.isEmpty) {
          return Padding(
            padding: const EdgeInsets.only(top: 24),
            child: _buildEmptyCard(
              title: 'Không có thông báo chưa đọc',
              subtitle: 'Bạn đã xem qua tất cả thông báo mới nhất.',
            ),
          );
        }

        final notification = visibleList[index - 1];
        final color = _colorForType(notification.type);
        final hasTarget = notification.referenceId != null &&
            notification.referenceId!.isNotEmpty &&
            (notification.referenceType == 'APPLICATION' ||
                notification.referenceType == 'CONVERSATION');

        return Material(
          color: notification.isRead ? Colors.white : const Color(0xFFF8FBFF),
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _handleNotificationTap(notification),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: notification.isRead
                      ? const Color(0xFFE2E8F0)
                      : const Color(0xFFBFDBFE),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      _iconForType(notification.type),
                      color: color,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                notification.title,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  color: const Color(0xFF0F172A),
                                  fontWeight: notification.isRead
                                      ? FontWeight.w700
                                      : FontWeight.w800,
                                  height: 1.3,
                                ),
                              ),
                            ),
                            if (!notification.isRead) ...[
                              const SizedBox(width: 8),
                              Container(
                                margin: const EdgeInsets.only(top: 5),
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: _primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          notification.content,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF475569),
                            height: 1.4,
                          ),
                        ),
                        if (notification.timeText.isNotEmpty || hasTarget) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              if (notification.timeText.isNotEmpty) ...[
                                const Icon(
                                  Icons.access_time_rounded,
                                  size: 12.5,
                                  color: Color(0xFF94A3B8),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  notification.timeText,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                              const Spacer(),
                              if (hasTarget)
                                const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Xem chi tiết',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: _primary,
                                      ),
                                    ),
                                    SizedBox(width: 2),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      size: 15,
                                      color: _primary,
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyCard({
    required String title,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.notifications_none_rounded,
              size: 28,
              color: Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF64748B),
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  const _FilterChipPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF2563EB) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? const Color(0xFF2563EB)
                : const Color(0xFFE2E8F0),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }
}