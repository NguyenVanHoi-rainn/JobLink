import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/chat_conversation.dart';
import '../../models/chat_message.dart';
import '../../models/work_appointment.dart';
import '../../services/chat_service.dart';
import '../../services/chat_socket_service.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/avatar_crop_dialog.dart';
import '../../widgets/voice_call_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.conversation});

  final ChatConversation conversation;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final ChatService _chatService = ChatService();
  final Map<String, DateTime> _memberReadAt = {};
  final ChatSocketService _chatSocketService = ChatSocketService();

  final Set<String> _typingUserIds = <String>{};
  final Set<String> _onlineUserIds = <String>{};
  final Set<String> _respondingAppointmentIds = <String>{};

  Timer? _typingTimer;
  bool _typingSent = false;
  bool _presenceLoaded = false;

  final TextEditingController _messageController = TextEditingController();
  final TextEditingController _inChatSearchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<ChatMessage> _messages = [];
  ConversationLocalPrefs _prefs = const ConversationLocalPrefs();

  bool _loading = true;
  bool _sending = false;
  bool _uploadingFile = false;
  bool _uploadingGroupAvatar = false;
  bool _socketConnected = false;

  // Tìm kiếm trong đoạn chat
  bool _searchingInChat = false;
  List<int> _matchedMessageIndices = [];
  int _activeMatchCursor = 0;

  String _currentUserId = '';
  String? _overrideGroupAvatarUrl;
  String _quickNote = '';

  ChatMessage? _replyingTo;

  ChatConversation get conversation => widget.conversation;

  ConversationMember? get _currentMember {
    for (final member in conversation.members) {
      if (member.userId == _currentUserId) return member;
    }
    return null;
  }

  ConversationMember? get _otherPrivateMember {
    if (conversation.type != 'PRIVATE') return null;
    for (final member in conversation.members) {
      if (member.userId != _currentUserId) return member;
    }
    return null;
  }

  bool get _isEmployer => _currentMember?.role == 'EMPLOYER';

  bool get _canCreateAppointmentCard =>
      _isEmployer && conversation.type == 'PRIVATE';

  bool get _canChangeGroupAvatar =>
      conversation.type != 'PRIVATE' && _isEmployer;

  bool get _isPinned => _prefs.pinnedIds.contains(conversation.id);
  bool get _isMuted => _prefs.mutedIds.contains(conversation.id);

  String? get _conversationAvatarUrl {
    if (conversation.type == 'PRIVATE') {
      final avatar = _otherPrivateMember?.avatarUrl;
      if (avatar != null && avatar.isNotEmpty) {
        return avatar;
      }
      return null;
    }
    return _overrideGroupAvatarUrl ?? conversation.avatarUrl;
  }

  String _displayNameForUser(String userId) {
    for (final member in conversation.members) {
      if (member.userId == userId) {
        return member.displayName;
      }
    }
    return 'Ai đó';
  }

  String? _avatarUrlForUser(String userId) {
    for (final member in conversation.members) {
      if (member.userId == userId) {
        final avatar = member.avatarUrl;
        if (avatar != null && avatar.isNotEmpty) {
          return avatar;
        }
        break;
      }
    }
    if (conversation.type == 'PRIVATE' && userId != _currentUserId) {
      return _conversationAvatarUrl;
    }
    return null;
  }

  String? get _typingStatusText {
    if (_typingUserIds.isEmpty) return null;
    final names = _typingUserIds.map(_displayNameForUser).toList();
    if (names.length == 1) return '${names.first} đang nhập...';
    if (names.length == 2) return '${names[0]} và ${names[1]} đang nhập...';
    return '${names[0]}, ${names[1]} và ${names.length - 2} người khác đang nhập...';
  }

  String? get _presenceStatusText {
    if (!_presenceLoaded || _currentUserId.isEmpty) return null;

    final otherMembers = conversation.members
        .where((member) => member.userId != _currentUserId)
        .toList();

    if (conversation.type == 'PRIVATE') {
      if (otherMembers.isEmpty) return null;
      final otherUserId = otherMembers.first.userId;
      return _onlineUserIds.contains(otherUserId)
          ? 'Đang hoạt động'
          : 'Ngoại tuyến';
    }

    final onlineCount = otherMembers
        .where((member) => _onlineUserIds.contains(member.userId))
        .length;

    if (onlineCount <= 0) return null;
    return '$onlineCount người đang hoạt động';
  }

  bool get _statusDotActive {
    if (!_socketConnected) return false;
    if (_typingStatusText != null) return true;

    if (conversation.type == 'PRIVATE' && _presenceLoaded) {
      final other = _otherPrivateMember;
      if (other == null) return false;
      return _onlineUserIds.contains(other.userId);
    }

    return true;
  }

  void _handleTypingChanged(String value) {
    if (!_canSend || !_socketConnected) return;

    if (value.trim().isEmpty) {
      _stopTyping();
      return;
    }

    if (!_typingSent) {
      _chatSocketService.setTyping(
        conversationId: conversation.id,
        isTyping: true,
      );
      _typingSent = true;
    }

    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(milliseconds: 1200), _stopTyping);
  }

  void _stopTyping() {
    _typingTimer?.cancel();
    _typingTimer = null;

    if (!_typingSent) return;

    if (_socketConnected) {
      _chatSocketService.setTyping(
        conversationId: conversation.id,
        isTyping: false,
      );
    }
    _typingSent = false;
  }

  bool _isLastOwnMessage(int index) {
    for (var i = index + 1; i < _messages.length; i++) {
      if (_messages[i].senderId == _currentUserId) {
        return false;
      }
    }
    return true;
  }

  String? _getReceiptText(ChatMessage message) {
    final sentAt = message.sentAt;
    if (sentAt == null) return null;

    int readCount = 0;
    for (final entry in _memberReadAt.entries) {
      if (entry.key == _currentUserId) continue;
      if (!entry.value.isBefore(sentAt)) readCount++;
    }

    if (conversation.type == 'PRIVATE') {
      return readCount > 0 ? 'Đã xem' : 'Đã gửi';
    }
    return readCount > 0 ? 'Đã xem bởi $readCount' : 'Đã gửi';
  }

  bool get _canSend {
    if (conversation.type == 'APPLICANT_GROUP') {
      return _currentMember?.memberRole == 'OWNER';
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    for (final member in conversation.members) {
      final lastReadAt = member.lastReadAt;
      if (lastReadAt != null) {
        _memberReadAt[member.userId] = lastReadAt;
      }
    }
    _load();
  }

  Future<void> _connectSocket() async {
    try {
      await _chatSocketService.connect(
        conversationId: conversation.id,
        onConnected: () {
          if (!mounted) return;
          setState(() => _socketConnected = true);
        },
        onDisconnected: () {
          if (!mounted) return;
          setState(() {
            _socketConnected = false;
            _typingUserIds.clear();
            _onlineUserIds.clear();
            _presenceLoaded = false;
          });
          _typingSent = false;
          _typingTimer?.cancel();
          _typingTimer = null;
        },
        onPresenceSnapshot: (onlineUserIds) {
          if (!mounted) return;
          setState(() {
            _onlineUserIds
              ..clear()
              ..addAll(onlineUserIds);
            _presenceLoaded = true;
          });
        },
        onPresence: (userId, isOnline) {
          if (!mounted) return;
          setState(() {
            if (isOnline) {
              _onlineUserIds.add(userId);
            } else {
              _onlineUserIds.remove(userId);
              _typingUserIds.remove(userId);
            }
            _presenceLoaded = true;
          });
        },
        onTyping: (userId, isTyping) {
          if (!mounted || userId == _currentUserId) return;
          setState(() {
            if (isTyping) {
              _typingUserIds.add(userId);
            } else {
              _typingUserIds.remove(userId);
            }
          });
        },
        onConversationRead: (userId, lastReadAt) {
          if (!mounted || userId == _currentUserId) return;
          setState(() {
            _memberReadAt[userId] = lastReadAt;
          });
        },
        onMessage: (message) {
          if (!mounted) return;
          final exists = _messages.any((item) => item.id == message.id);
          if (exists) return;

          setState(() {
            _messages.add(message);
            _typingUserIds.remove(message.senderId);
          });

          if (message.senderId != _currentUserId) {
            _chatService.markConversationRead(conversation.id);
          }

          WidgetsBinding.instance.addPostFrameCallback((_) {
            _scrollToBottom();
          });
        },
        onMessageUpdated: _replaceMessage,
        onCallIncoming: _handleIncomingVoiceCall,
        onError: (error) {
          debugPrint('Chat Socket error: $error');
        },
      );
    } catch (error) {
      debugPrint('Không thể kết nối Socket.IO: $error');
      if (!mounted) return;
      setState(() => _socketConnected = false);
    }
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _chatService.getCurrentUserId(),
        _chatService.getMessages(conversation.id),
        _chatService.getConversationPrefs(),
      ]);

      await _chatService.markConversationRead(conversation.id);

      if (!mounted) return;

      setState(() {
        _currentUserId = results[0] as String;
        _messages = results[1] as List<ChatMessage>;
        _prefs = results[2] as ConversationLocalPrefs;
      });

      await _connectSocket();

      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToBottom();
      });
    } catch (_) {
      if (!mounted) return;
      _showChatMessage('Không thể tải tin nhắn', error: true);
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  // ==============================
  // VOICE CALL SIGNALING (AUDIO ONLY)
  // ==============================

  Future<void> _startVoiceCall() async {
    final peer = _otherPrivateMember;
    if (peer == null || peer.userId.isEmpty) {
      _showChatMessage('Không xác định được người nhận cuộc gọi.', error: true);
      return;
    }

    if (!_socketConnected) {
      _showChatMessage(
        'Đang mất kết nối, chưa thể thực hiện cuộc gọi thoại.',
        error: true,
      );
      return;
    }

    if (VoiceCallScreen.isOpen) return;

    final callerName = _currentMember?.displayName ?? 'Người dùng JobLink';
    final callId = _chatSocketService.inviteVoiceCall(
      conversationId: conversation.id,
      targetUserId: peer.userId,
      callerName: callerName,
      callerAvatarUrl: _currentMember?.avatarUrl,
      jobTitle: conversation.jobTitle,
    );

    final outcome = await Navigator.of(context).push<VoiceCallOutcome>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => VoiceCallScreen(
          socketService: _chatSocketService,
          callId: callId,
          conversationId: conversation.id,
          peerUserId: peer.userId,
          peerName: conversation.displayName,
          peerAvatarUrl: _conversationAvatarUrl,
          jobTitle: conversation.jobTitle,
          isIncoming: false,
        ),
      ),
    );

    if (!mounted || outcome == null || !outcome.shouldLog) return;
    await _persistCallLog(outcome.logText);
  }

  Future<void> _handleIncomingVoiceCall(Map<String, dynamic> data) async {
    if (!mounted) return;

    final callId = data['callId']?.toString() ?? '';
    final callerId = data['callerId']?.toString() ??
        data['fromUserId']?.toString() ??
        _otherPrivateMember?.userId ??
        '';

    if (callId.isEmpty || callerId.isEmpty || callerId == _currentUserId) {
      return;
    }

    if (VoiceCallScreen.isOpen) {
      _chatSocketService.respondVoiceCall(
        callId: callId,
        conversationId: conversation.id,
        callerId: callerId,
        accepted: false,
        reason: 'busy',
      );
      return;
    }

    final callerName =
        data['callerName']?.toString() ?? conversation.displayName;
    final callerAvatarUrl =
        data['callerAvatarUrl']?.toString() ?? _conversationAvatarUrl;
    final jobTitle = data['jobTitle']?.toString() ?? conversation.jobTitle;

    await Navigator.of(context).push<VoiceCallOutcome>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => VoiceCallScreen(
          socketService: _chatSocketService,
          callId: callId,
          conversationId: conversation.id,
          peerUserId: callerId,
          peerName: callerName,
          peerAvatarUrl: callerAvatarUrl,
          jobTitle: jobTitle,
          isIncoming: true,
        ),
      ),
    );
  }

  Future<void> _persistCallLog(String logContent) async {
    try {
      final created = await _chatService.sendCallLog(
        conversationId: conversation.id,
        content: logContent,
      );
      if (!mounted) return;
      setState(() {
        if (!_messages.any((m) => m.id == created.id)) {
          _messages.add(created);
        }
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    } catch (_) {
      // Bỏ qua nếu server đã tự động ghi nhận log qua socket
    }
  }

  // ==============================
  // IN-CHAT SEARCH
  // ==============================

  void _runInChatSearch(String query) {
    final keyword = query.trim().toLowerCase();
    if (keyword.isEmpty) {
      setState(() {
        _matchedMessageIndices = [];
        _activeMatchCursor = 0;
      });
      return;
    }

    final matches = <int>[];
    for (var i = 0; i < _messages.length; i++) {
      final m = _messages[i];
      if (m.recalledAt == null &&
          (m.content ?? '').toLowerCase().contains(keyword)) {
        matches.add(i);
      }
    }

    setState(() {
      _matchedMessageIndices = matches;
      _activeMatchCursor = matches.isEmpty ? 0 : matches.length - 1;
    });

    if (matches.isNotEmpty) {
      _scrollToMessageIndex(matches[_activeMatchCursor]);
    }
  }

  void _jumpMatch(int delta) {
    if (_matchedMessageIndices.isEmpty) return;
    setState(() {
      _activeMatchCursor =
          (_activeMatchCursor + delta) % _matchedMessageIndices.length;
      if (_activeMatchCursor < 0) {
        _activeMatchCursor += _matchedMessageIndices.length;
      }
    });
    _scrollToMessageIndex(_matchedMessageIndices[_activeMatchCursor]);
  }

  void _scrollToMessageIndex(int index) {
    if (!_scrollController.hasClients || _messages.isEmpty) return;
    final ratio = index / _messages.length;
    final target = _scrollController.position.maxScrollExtent * ratio;
    _scrollController.animateTo(
      target.clamp(0, _scrollController.position.maxScrollExtent),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOut,
    );
  }

  // ==============================
  // 3-DOT RECRUITMENT SUPPORT MENU (MODERNIZED)
  // ==============================

  void _showMoreOptionsSheet() {
    final workLocation =
        conversation.defaultAppointmentLocation ?? conversation.jobLocation;
    final apptCount = _messages
        .where(
          (m) => m.recalledAt == null && m.messageType == 'APPOINTMENT_CARD',
    )
        .length;
    final mediaCount = _messages
        .where(
          (m) =>
      m.recalledAt == null &&
          (m.messageType == 'IMAGE' || m.messageType == 'FILE'),
    )
        .length;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Container(
          decoration: const BoxDecoration(
            color: Color(0xFFF4F6FA),
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          ),
          child: SafeArea(
            top: false,
            child: DraggableScrollableSheet(
              initialChildSize: 0.78,
              minChildSize: 0.5,
              maxChildSize: 0.93,
              expand: false,
              builder: (context, scrollController) {
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 10, bottom: 8),
                      child: Container(
                        width: 38,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                        children: [
                          // Profile Header Card
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x0A0F172A),
                                  blurRadius: 12,
                                  offset: Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    AppAvatar(
                                      imageUrl: _conversationAvatarUrl,
                                      name: conversation.displayName,
                                      radius: 28,
                                      fallbackIcon: _conversationIcon(),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            conversation.displayName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 17.5,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF0F172A),
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              Container(
                                                width: 7,
                                                height: 7,
                                                decoration: BoxDecoration(
                                                  color: _statusDotActive
                                                      ? const Color(0xFF16A34A)
                                                      : const Color(0xFF94A3B8),
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                              const SizedBox(width: 5),
                                              Text(
                                                _presenceStatusText ??
                                                    conversation.subtitle,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Color(0xFF64748B),
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (conversation.jobTitle != null &&
                                              conversation
                                                  .jobTitle!.isNotEmpty) ...[
                                            const SizedBox(height: 7),
                                            Container(
                                              padding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 9,
                                                vertical: 4,
                                              ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFEFF6FF),
                                                borderRadius:
                                                BorderRadius.circular(8),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(
                                                    Icons.work_outline_rounded,
                                                    size: 13,
                                                    color: Color(0xFF2563EB),
                                                  ),
                                                  const SizedBox(width: 5),
                                                  Flexible(
                                                    child: Text(
                                                      conversation.jobTitle!,
                                                      maxLines: 1,
                                                      overflow:
                                                      TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontSize: 12,
                                                        color:
                                                        Color(0xFF1D4ED8),
                                                        fontWeight:
                                                        FontWeight.w700,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                const Divider(
                                  height: 1,
                                  color: Color(0xFFF1F5F9),
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  mainAxisAlignment:
                                  MainAxisAlignment.spaceAround,
                                  children: [
                                    _RoundHeaderAction(
                                      icon: Icons.search_rounded,
                                      label: 'Tìm kiếm',
                                      onTap: () {
                                        Navigator.pop(sheetContext);
                                        setState(() => _searchingInChat = true);
                                      },
                                    ),
                                    if (conversation.type == 'PRIVATE')
                                      _RoundHeaderAction(
                                        icon: Icons.call_rounded,
                                        label: 'Gọi thoại',
                                        onTap: () {
                                          Navigator.pop(sheetContext);
                                          _startVoiceCall();
                                        },
                                      ),
                                    _RoundHeaderAction(
                                      icon: _isPinned
                                          ? Icons.push_pin_rounded
                                          : Icons.push_pin_outlined,
                                      label: _isPinned ? 'Bỏ ghim' : 'Ghim chat',
                                      active: _isPinned,
                                      onTap: () async {
                                        final wasPinned = _isPinned;
                                        Navigator.pop(sheetContext);
                                        final updated = await _chatService
                                            .togglePinConversation(
                                          conversation.id,
                                        );
                                        if (!mounted) return;
                                        setState(() => _prefs = updated);
                                        _showChatMessage(
                                          wasPinned
                                              ? 'Đã bỏ ghim'
                                              : 'Đã ghim hội thoại',
                                        );
                                      },
                                    ),
                                    _RoundHeaderAction(
                                      icon: _isMuted
                                          ? Icons.notifications_off_rounded
                                          : Icons.notifications_none_rounded,
                                      label: _isMuted ? 'Bật lại' : 'Tắt tiếng',
                                      active: _isMuted,
                                      onTap: () async {
                                        final wasMuted = _isMuted;
                                        Navigator.pop(sheetContext);
                                        final updated = await _chatService
                                            .toggleMuteConversation(
                                          conversation.id,
                                        );
                                        if (!mounted) return;
                                        setState(() => _prefs = updated);
                                        _showChatMessage(
                                          wasMuted
                                              ? 'Đã bật lại thông báo'
                                              : 'Đã tắt thông báo',
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 12),

                          // Quick Local Note Card
                          Material(
                            color: const Color(0xFFFFFBEB),
                            borderRadius: BorderRadius.circular(16),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () {
                                Navigator.pop(sheetContext);
                                _editQuickNoteDialog();
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: const Color(0xFFFDE68A),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 34,
                                      height: 34,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFEF3C7),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Icon(
                                        Icons.sticky_note_2_outlined,
                                        size: 18,
                                        color: Color(0xFFD97706),
                                      ),
                                    ),
                                    const SizedBox(width: 11),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Ghi chú riêng cho cuộc trò chuyện',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF92400E),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            _quickNote.isEmpty
                                                ? 'Chạm để lưu ghi chú (VD: ca làm, mức lương, người liên hệ...)'
                                                : _quickNote,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: _quickNote.isEmpty
                                                  ? const Color(0xFFB45309)
                                                  : const Color(0xFF78350F),
                                              fontWeight: _quickNote.isEmpty
                                                  ? FontWeight.w400
                                                  : FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(
                                      Icons.edit_outlined,
                                      size: 17,
                                      color: Color(0xFFD97706),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 16),
                          const _SheetSectionLabel('HỖ TRỢ TUYỂN DỤNG & LÀM VIỆC'),
                          const SizedBox(height: 8),

                          // Grouped Section Card 1
                          _GroupedMenuCard(
                            children: [
                              if (_canCreateAppointmentCard)
                                _SupportTile(
                                  icon: Icons.event_available_rounded,
                                  iconBg: const Color(0xFFDCFCE7),
                                  iconColor: const Color(0xFF16A34A),
                                  title: 'Tạo thẻ lịch hẹn làm việc',
                                  subtitle:
                                  'Chốt thời gian, địa điểm & xác nhận',
                                  onTap: () {
                                    Navigator.pop(sheetContext);
                                    _showCreateAppointmentSheet();
                                  },
                                ),
                              _SupportTile(
                                icon: Icons.flash_on_rounded,
                                iconBg: const Color(0xFFFEF3C7),
                                iconColor: const Color(0xFFD97706),
                                title: 'Mẫu câu phản hồi nhanh',
                                subtitle: _isEmployer
                                    ? 'Mời nhận việc, hỏi lịch rảnh, dặn dò'
                                    : 'Xác nhận đi làm, hỏi địa chỉ, xin thông tin',
                                onTap: () {
                                  Navigator.pop(sheetContext);
                                  _showQuickRepliesSheet();
                                },
                              ),
                              _SupportTile(
                                icon: Icons.folder_shared_outlined,
                                iconBg: const Color(0xFFEFF6FF),
                                iconColor: const Color(0xFF2563EB),
                                title: 'Kho lịch hẹn, ảnh & tài liệu',
                                subtitle:
                                '$apptCount lịch hẹn · $mediaCount ảnh & tệp đã gửi',
                                onTap: () {
                                  Navigator.pop(sheetContext);
                                  _showSharedMediaSheet();
                                },
                              ),
                              if (workLocation != null &&
                                  workLocation.trim().isNotEmpty)
                                _SupportTile(
                                  icon: Icons.map_outlined,
                                  iconBg: const Color(0xFFF3E8FF),
                                  iconColor: const Color(0xFF7C3AED),
                                  title: 'Chỉ đường tới nơi làm việc',
                                  subtitle: workLocation.trim(),
                                  onTap: () async {
                                    Navigator.pop(sheetContext);
                                    final query = Uri.encodeComponent(
                                      workLocation.trim(),
                                    );
                                    final uri = Uri.parse(
                                      'https://www.google.com/maps/search/?api=1&query=$query',
                                    );
                                    await launchUrl(
                                      uri,
                                      mode: LaunchMode.externalApplication,
                                    );
                                  },
                                ),
                              if (_canSend)
                                _SupportTile(
                                  icon: Icons.share_location_rounded,
                                  iconBg: const Color(0xFFE0F2FE),
                                  iconColor: const Color(0xFF0284C7),
                                  title: 'Chia sẻ địa chỉ vào khung chat',
                                  subtitle:
                                  'Gửi kèm liên kết mở nhanh trên bản đồ',
                                  showDivider: false,
                                  onTap: () {
                                    Navigator.pop(sheetContext);
                                    _sendLocationMessage();
                                  },
                                ),
                            ],
                          ),

                          const SizedBox(height: 16),
                          const _SheetSectionLabel('QUẢN LÝ & AN TOÀN'),
                          const SizedBox(height: 8),

                          // Grouped Section Card 2
                          _GroupedMenuCard(
                            children: [
                              _SupportTile(
                                icon: Icons.group_outlined,
                                iconBg: const Color(0xFFF1F5F9),
                                iconColor: const Color(0xFF334155),
                                title:
                                'Thành viên (${conversation.members.length})',
                                subtitle: _canChangeGroupAvatar
                                    ? 'Xem thành viên & đổi ảnh nhóm'
                                    : 'Xem danh sách người tham gia',
                                onTap: () {
                                  Navigator.pop(sheetContext);
                                  _showConversationMembers();
                                },
                              ),
                              _SupportTile(
                                icon: Icons.shield_outlined,
                                iconBg: const Color(0xFFFEE2E2),
                                iconColor: const Color(0xFFDC2626),
                                title: 'Báo cáo vi phạm & lừa đảo',
                                subtitle:
                                'Báo cáo thu phí trái phép hoặc quấy rối',
                                showDivider: false,
                                onTap: () {
                                  Navigator.pop(sheetContext);
                                  _showSafetyReportDialog();
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  Future<void> _editQuickNoteDialog() async {
    final controller = TextEditingController(text: _quickNote);
    final updated = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Ghi chú cuộc trò chuyện',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          maxLength: 200,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            hintText: 'VD: Lương 30k/h, phỏng vấn 18h thứ 5 tại Quận 1...',
          ),
        ),
        actions: [
          if (_quickNote.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, ''),
              child: const Text(
                'Xóa ghi chú',
                style: TextStyle(color: Color(0xFFDC2626)),
              ),
            ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 250));
    controller.dispose();

    if (updated == null || !mounted) return;
    setState(() => _quickNote = updated.trim());
    _showChatMessage(
      _quickNote.isEmpty ? 'Đã xóa ghi chú' : 'Đã lưu ghi chú riêng',
    );
  }

  void _showQuickRepliesSheet() {
    final templates = _isEmployer
        ? const [
      'Chào bạn, hồ sơ của bạn đã được duyệt! Bạn có thể bắt đầu đi làm từ ngày nào?',
      'Mình vừa gửi thẻ lịch hẹn bên trên, bạn kiểm tra và bấm "Xác nhận tham gia" giúp mình nhé.',
      'Khi đi làm bạn nhớ mang theo CCCD bản gốc và có mặt trước 10 phút nhé.',
      'Cảm ơn bạn đã quan tâm, hiện vị trí này bên mình đã tuyển đủ người rồi ạ.',
    ]
        : const [
      'Dạ em chào anh/chị, em xác nhận có thể đi làm đúng giờ theo lịch ạ.',
      'Anh/chị cho em xin địa chỉ cụ thể và số điện thoại người liên hệ khi tới nơi ạ.',
      'Dạ cho em hỏi công việc này có yêu cầu đồng phục hay mang theo giấy tờ gì không ạ?',
      'Em cảm ơn anh/chị đã duyệt hồ sơ của em ạ!',
    ];

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Mẫu câu phản hồi nhanh',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  'Chạm để chèn vào ô nhập hoặc bấm biểu tượng gửi ngay.',
                  style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 12),
                ...templates.map(
                      (text) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: ListTile(
                      title: Text(
                        text,
                        style: const TextStyle(fontSize: 13.5, height: 1.35),
                      ),
                      trailing: IconButton(
                        tooltip: 'Gửi ngay',
                        icon: const Icon(
                          Icons.send_rounded,
                          color: Color(0xFF2563EB),
                          size: 20,
                        ),
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _messageController.text = text;
                          _send();
                        },
                      ),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _messageController.text = text;
                        _messageController.selection =
                            TextSelection.fromPosition(
                              TextPosition(offset: text.length),
                            );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showSharedMediaSheet() {
    final appointments = _messages
        .where(
          (m) => m.recalledAt == null && m.messageType == 'APPOINTMENT_CARD',
    )
        .toList();
    final images = _messages
        .where((m) => m.recalledAt == null && m.messageType == 'IMAGE')
        .toList();
    final files = _messages
        .where((m) => m.recalledAt == null && m.messageType == 'FILE')
        .toList();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) {
        return DefaultTabController(
          length: 3,
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.68,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 18),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Kho lưu trữ hội thoại',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TabBar(
                  labelColor: const Color(0xFF2563EB),
                  unselectedLabelColor: Colors.grey.shade600,
                  indicatorColor: const Color(0xFF2563EB),
                  tabs: [
                    Tab(text: 'Lịch hẹn (${appointments.length})'),
                    Tab(text: 'Ảnh (${images.length})'),
                    Tab(text: 'Tệp (${files.length})'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      appointments.isEmpty
                          ? const Center(
                        child: Text('Chưa có thẻ lịch hẹn nào'),
                      )
                          : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: appointments.length,
                        separatorBuilder: (_, _) =>
                        const SizedBox(height: 10),
                        itemBuilder: (_, index) {
                          final m = appointments[index];
                          final appt = m.appointment;
                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: const Color(0xFFBFDBFE),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment:
                              CrossAxisAlignment.start,
                              children: [
                                Text(
                                  appt?.jobTitle ??
                                      m.content ??
                                      'Lịch hẹn làm việc',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (appt != null) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    '🕒 ${appt.formattedDateTime}',
                                    style:
                                    const TextStyle(fontSize: 12.5),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '📍 ${appt.location}',
                                    style:
                                    const TextStyle(fontSize: 12.5),
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                      images.isEmpty
                          ? const Center(child: Text('Chưa có hình ảnh nào'))
                          : GridView.builder(
                        padding: const EdgeInsets.all(16),
                        gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                        ),
                        itemCount: images.length,
                        itemBuilder: (_, index) {
                          final url = images[index].fileUrl;
                          if (url == null) return const SizedBox();
                          return GestureDetector(
                            onTap: () => _openAttachment(url),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.network(
                                _chatService.resolveFileUrl(url),
                                fit: BoxFit.cover,
                              ),
                            ),
                          );
                        },
                      ),
                      files.isEmpty
                          ? const Center(child: Text('Chưa có tệp đính kèm'))
                          : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: files.length,
                        separatorBuilder: (_, _) =>
                        const SizedBox(height: 8),
                        itemBuilder: (_, index) {
                          final m = files[index];
                          final fileName = m.fileUrl != null
                              ? _extractFileName(m.fileUrl!)
                              : 'Tài liệu đính kèm #${index + 1}';
                          return ListTile(
                            tileColor: const Color(0xFFF8FAFC),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            leading: const Icon(
                              Icons.description_outlined,
                              color: Color(0xFF7C3AED),
                            ),
                            title: Text(
                              fileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text('Gửi bởi ${m.senderName}'),
                            trailing:
                            const Icon(Icons.open_in_new_rounded),
                            onTap: m.fileUrl == null
                                ? null
                                : () => _openAttachment(m.fileUrl!),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _sendLocationMessage() async {
    final controller = TextEditingController(
      text: conversation.defaultAppointmentLocation ??
          conversation.jobLocation ??
          '',
    );
    final locationText = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Gửi địa điểm làm việc',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 2,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            hintText: 'Nhập địa chỉ cụ thể...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Gửi địa chỉ'),
          ),
        ],
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 250));
    controller.dispose();

    if (locationText == null || locationText.trim().isEmpty) return;
    final clean = locationText.trim();
    final mapLink =
        'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(clean)}';
    _messageController.text =
    '📍 Địa điểm làm việc: $clean\n🗺️ Bản đồ: $mapLink';
    await _send();
  }

  Future<void> _showSafetyReportDialog() async {
    String selectedReason = 'Yêu cầu đóng phí / đặt cọc trái quy định';
    final descriptionController = TextEditingController();
    bool submitting = false;

    const reasons = [
      'Yêu cầu đóng phí / đặt cọc trái quy định',
      'Thông tin công việc sai sự thật',
      'Ngôn ngữ thiếu tôn trọng / quấy rối',
      'Dấu hiệu lừa đảo chiếm đoạt thông tin',
    ];

    final submitted = await showDialog<bool>(
      context: context,
      barrierDismissible: !submitting,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Row(
            children: [
              Icon(Icons.shield_outlined, color: Color(0xFFDC2626)),
              SizedBox(width: 8),
              Text('Báo cáo vi phạm'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'JobLink nghiêm cấm mọi hành vi thu phí ứng viên hoặc lừa đảo. Chọn lý do bên dưới:',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 10),
                RadioGroup<String>(
                  groupValue: selectedReason,
                  onChanged: (val) {
                    if (val != null && !submitting) {
                      setDialogState(() => selectedReason = val);
                    }
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: reasons
                        .map(
                          (r) => RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: r,
                        title:
                        Text(r, style: const TextStyle(fontSize: 13)),
                      ),
                    )
                        .toList(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descriptionController,
                  enabled: !submitting,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Chi tiết thêm (tùy chọn)',
                    hintText: 'Mô tả ngắn gọn sự việc...',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting
                  ? null
                  : () => Navigator.pop(dialogContext, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
              ),
              onPressed: submitting
                  ? null
                  : () async {
                setDialogState(() => submitting = true);
                try {
                  await _chatService.reportConversation(
                    conversationId: conversation.id,
                    reason: selectedReason,
                    description: descriptionController.text,
                  );
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext, true);
                  }
                } on DioException catch (e) {
                  setDialogState(() => submitting = false);
                  _showChatMessage(
                    _dioErrorMessage(
                      e,
                      fallback: 'Không thể gửi báo cáo lúc này',
                    ),
                    error: true,
                  );
                } catch (_) {
                  setDialogState(() => submitting = false);
                  _showChatMessage(
                    'Không thể gửi báo cáo lúc này',
                    error: true,
                  );
                }
              },
              child: submitting
                  ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Text('Gửi báo cáo'),
            ),
          ],
        ),
      ),
    );

    await Future<void>.delayed(const Duration(milliseconds: 250));
    descriptionController.dispose();

    if (submitted == true && mounted) {
      _showChatMessage(
        'Đã gửi báo cáo vi phạm lên hệ thống. Đội ngũ kiểm duyệt sẽ xử lý sớm nhất.',
      );
    }
  }

  // ==============================
  // GROUP AVATAR
  // ==============================

  Future<void> _changeGroupAvatar() async {
    if (_uploadingGroupAvatar || !_canChangeGroupAvatar) return;

    final file = await FilePicker.pickFile(type: FileType.image);
    if (file == null || file.path == null) return;

    final rawBytes = await File(file.path!).readAsBytes();
    if (!mounted) return;

    final croppedPath = await AvatarCropScreen.open(
      context,
      imageBytes: rawBytes,
    );
    if (croppedPath == null || !mounted) return;

    final croppedSize = await File(croppedPath).length();
    if (croppedSize > 5 * 1024 * 1024) {
      _showChatMessage('Ảnh đại diện nhóm tối đa 5 MB.', error: true);
      return;
    }

    setState(() => _uploadingGroupAvatar = true);
    try {
      final newAvatarUrl = await _chatService.uploadGroupAvatar(
        groupId: conversation.id,
        filePath: croppedPath,
      );
      if (!mounted) return;
      setState(() => _overrideGroupAvatarUrl = newAvatarUrl);
      _showChatMessage('Đã cập nhật ảnh đại diện nhóm.');
    } on DioException catch (e) {
      if (!mounted) return;
      _showChatMessage(
        _dioErrorMessage(e, fallback: 'Không thể đổi ảnh nhóm'),
        error: true,
      );
    } catch (_) {
      if (!mounted) return;
      _showChatMessage('Không thể đổi ảnh nhóm', error: true);
    } finally {
      if (mounted) setState(() => _uploadingGroupAvatar = false);
    }
  }

  Future<void> _showMessageActions(ChatMessage message) async {
    if (message.recalledAt != null) return;

    final mine = message.senderId == _currentUserId;
    final canEdit =
        mine && message.messageType == 'TEXT' && message.recalledAt == null;
    final canRecall = mine && message.recalledAt == null;
    const reactions = ['👍', '❤️', '😂', '😮', '🙏'];

    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_canSend)
                ListTile(
                  leading: const Icon(Icons.reply_rounded),
                  title: const Text('Trả lời'),
                  onTap: () => Navigator.pop(sheetContext, 'reply'),
                ),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: reactions
                    .map(
                      (emoji) => IconButton(
                    onPressed: () =>
                        Navigator.pop(sheetContext, 'reaction:$emoji'),
                    icon: Text(emoji, style: const TextStyle(fontSize: 24)),
                  ),
                )
                    .toList(),
              ),
              if (canEdit)
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Chỉnh sửa tin nhắn'),
                  onTap: () => Navigator.pop(sheetContext, 'edit'),
                ),
              if (canRecall)
                ListTile(
                  leading: const Icon(
                    Icons.delete_outline_rounded,
                    color: Colors.red,
                  ),
                  title: const Text('Thu hồi tin nhắn'),
                  onTap: () => Navigator.pop(sheetContext, 'recall'),
                ),
            ],
          ),
        ),
      ),
    );

    if (!mounted || action == null) return;

    if (action == 'reply') {
      setState(() => _replyingTo = message);
    } else if (action == 'edit') {
      await _editMessage(message);
    } else if (action == 'recall') {
      await _recallMessage(message);
    } else if (action.startsWith('reaction:')) {
      await _toggleReaction(message, action.substring('reaction:'.length));
    }
  }

  Future<void> _editMessage(ChatMessage message) async {
    final controller = TextEditingController(text: message.content ?? '');
    final content = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Chỉnh sửa tin nhắn'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 5,
          minLines: 1,
          maxLength: 4000,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            hintText: 'Nhập nội dung mới',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );

    await Future<void>.delayed(const Duration(milliseconds: 350));
    controller.dispose();

    if (content == null || content.trim().isEmpty) return;

    try {
      final updated = await _chatService.editMessage(
        conversationId: conversation.id,
        messageId: message.id,
        content: content,
      );
      _replaceMessage(updated);
    } catch (_) {
      _showChatMessage('Không thể chỉnh sửa tin nhắn', error: true);
    }
  }

  Future<void> _recallMessage(ChatMessage message) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Thu hồi tin nhắn?'),
        content: const Text(
          'Tin nhắn sẽ được ẩn với tất cả thành viên. Lịch sử vẫn được lưu.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Thu hồi'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      final updated = await _chatService.recallMessage(
        conversationId: conversation.id,
        messageId: message.id,
      );
      _replaceMessage(updated);
    } catch (_) {
      _showChatMessage('Không thể thu hồi tin nhắn', error: true);
    }
  }

  Future<void> _toggleReaction(ChatMessage message, String emoji) async {
    try {
      final updated = await _chatService.toggleReaction(
        conversationId: conversation.id,
        messageId: message.id,
        emoji: emoji,
      );
      _replaceMessage(updated);
    } catch (_) {
      _showChatMessage('Không thể cập nhật cảm xúc', error: true);
    }
  }

  void _replaceMessage(ChatMessage updated) {
    if (!mounted) return;
    final index = _messages.indexWhere((message) => message.id == updated.id);
    if (index < 0) return;
    setState(() => _messages[index] = updated);
  }

  Future<void> _send() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _sending || !_canSend) return;

    if (!_socketConnected) {
      _showChatMessage(
        'Đang mất kết nối realtime. Vui lòng thử lại.',
        error: true,
      );
      return;
    }

    final replyId = _replyingTo?.id;
    setState(() => _sending = true);
    _stopTyping();

    try {
      await _chatSocketService.sendText(
        conversationId: conversation.id,
        content: text,
        replyToId: replyId,
      );

      if (!mounted) return;
      _messageController.clear();
      setState(() => _replyingTo = null);
    } catch (error) {
      if (!mounted) return;
      _showChatMessage(
        error.toString().replaceFirst('Exception: ', ''),
        error: true,
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // ==============================
  // APPOINTMENT CARD
  // ==============================

  Future<void> _showCreateAppointmentSheet() async {
    final locationController = TextEditingController(
      text: conversation.defaultAppointmentLocation ??
          conversation.jobLocation ??
          '',
    );
    final instructionController = TextEditingController();

    final now = DateTime.now();
    DateTime selectedDate = DateTime(now.year, now.month, now.day + 1);
    TimeOfDay selectedTime = const TimeOfDay(hour: 8, minute: 0);
    bool submitting = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final dateLabel =
                '${selectedDate.day.toString().padLeft(2, '0')}/'
                '${selectedDate.month.toString().padLeft(2, '0')}/'
                '${selectedDate.year}';
            final timeLabel =
                '${selectedTime.hour.toString().padLeft(2, '0')}:'
                '${selectedTime.minute.toString().padLeft(2, '0')}';

            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                20,
                0,
                20,
                MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.event_available_rounded,
                        color: Color(0xFF2563EB),
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Gửi thẻ lịch hẹn làm việc',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Ứng viên sẽ nhận thẻ xác nhận trực tiếp trong khung chat.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: submitting
                              ? null
                              : () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: selectedDate,
                              firstDate: DateTime(
                                now.year,
                                now.month,
                                now.day,
                              ),
                              lastDate: now.add(
                                const Duration(days: 90),
                              ),
                            );
                            if (picked != null) {
                              setSheetState(() => selectedDate = picked);
                            }
                          },
                          icon: const Icon(
                            Icons.calendar_today_rounded,
                            size: 17,
                          ),
                          label: Text(dateLabel),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: submitting
                              ? null
                              : () async {
                            final picked = await showTimePicker(
                              context: context,
                              initialTime: selectedTime,
                            );
                            if (picked != null) {
                              setSheetState(() => selectedTime = picked);
                            }
                          },
                          icon: const Icon(Icons.access_time_rounded, size: 17),
                          label: Text(timeLabel),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: locationController,
                    enabled: !submitting,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Địa điểm tập trung / làm việc *',
                      hintText: 'VD: 123 Nguyễn Huệ, Quận 1',
                      prefixIcon: Icon(Icons.location_on_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: instructionController,
                    enabled: !submitting,
                    maxLines: 2,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Dặn dò ứng viên (tùy chọn)',
                      hintText: 'VD: Mang theo CCCD bản gốc, mặc áo tối màu',
                      prefixIcon: Icon(Icons.notes_rounded),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      'Mang theo CCCD bản gốc',
                      'Có mặt trước 10 phút',
                      'Trang phục gọn gàng, tối màu',
                    ].map((preset) {
                      return ActionChip(
                        label: Text(
                          preset,
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        onPressed: submitting
                            ? null
                            : () {
                          final current =
                          instructionController.text.trim();
                          if (current.contains(preset)) return;
                          instructionController.text = current.isEmpty
                              ? preset
                              : '$current; $preset';
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: FilledButton.icon(
                      onPressed: submitting
                          ? null
                          : () async {
                        final loc = locationController.text.trim();
                        if (loc.isEmpty) {
                          _showChatMessage(
                            'Vui lòng nhập địa điểm làm việc',
                            error: true,
                          );
                          return;
                        }

                        final combinedDate = DateTime(
                          selectedDate.year,
                          selectedDate.month,
                          selectedDate.day,
                          selectedTime.hour,
                          selectedTime.minute,
                        );

                        setSheetState(() => submitting = true);
                        try {
                          final created =
                          await _chatService.sendAppointmentCard(
                            conversationId: conversation.id,
                            appointmentDate: combinedDate,
                            location: loc,
                            instruction: instructionController.text,
                          );

                          if (!mounted) return;
                          if (sheetContext.mounted) {
                            Navigator.pop(sheetContext);
                          }

                          setState(() {
                            if (!_messages.any(
                                  (m) => m.id == created.id,
                            )) {
                              _messages.add(created);
                            }
                          });

                          WidgetsBinding.instance.addPostFrameCallback(
                                (_) => _scrollToBottom(),
                          );
                        } on DioException catch (e) {
                          setSheetState(() => submitting = false);
                          _showChatMessage(
                            _dioErrorMessage(
                              e,
                              fallback: 'Không thể gửi thẻ lịch hẹn',
                            ),
                            error: true,
                          );
                        } catch (_) {
                          setSheetState(() => submitting = false);
                          _showChatMessage(
                            'Không thể gửi thẻ lịch hẹn',
                            error: true,
                          );
                        }
                      },
                      icon: submitting
                          ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                          : const Icon(Icons.send_rounded, size: 18),
                      label: Text(
                        submitting ? 'Đang gửi thẻ hẹn...' : 'Gửi thẻ lịch hẹn',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    await Future<void>.delayed(const Duration(milliseconds: 350));
    locationController.dispose();
    instructionController.dispose();
  }

  Future<void> _respondToAppointment(
      ChatMessage message,
      String status,
      ) async {
    final appointmentId =
        message.appointment?.id ?? message.appointmentId ?? '';
    if (appointmentId.isEmpty ||
        _respondingAppointmentIds.contains(appointmentId)) {
      return;
    }

    setState(() => _respondingAppointmentIds.add(appointmentId));

    try {
      final updated = await _chatService.respondToAppointment(
        conversationId: conversation.id,
        appointmentId: appointmentId,
        status: status,
      );

      if (!mounted) return;

      if (updated != null) {
        _replaceMessage(updated);
      }

      _showChatMessage(
        status == 'CONFIRMED'
            ? 'Đã xác nhận tham gia lịch hẹn!'
            : 'Đã từ chối lịch hẹn.',
      );
    } on DioException catch (e) {
      if (!mounted) return;
      _showChatMessage(
        _dioErrorMessage(e, fallback: 'Không thể phản hồi lịch hẹn'),
        error: true,
      );
    } catch (_) {
      if (!mounted) return;
      _showChatMessage('Không thể phản hồi lịch hẹn', error: true);
    } finally {
      if (mounted) {
        setState(() => _respondingAppointmentIds.remove(appointmentId));
      }
    }
  }

  // ==============================
  // ATTACHMENT & QUICK UTILITIES SHEET (MODERNIZED)
  // ==============================

  Future<void> _showAttachmentMenu() async {
    if (_uploadingFile || !_canSend) return;

    final workLocation =
        conversation.defaultAppointmentLocation ?? conversation.jobLocation;
    final hasJobTitle = conversation.jobTitle != null &&
        conversation.jobTitle!.trim().isNotEmpty;
    final hasLocation = workLocation != null && workLocation.trim().isNotEmpty;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (bottomSheetContext) {
        return Container(
          decoration: const BoxDecoration(
            color: Color(0xFFF4F6FA),
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFCBD5E1),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Tiện ích & Đính kèm',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Banner tạo thẻ lịch hẹn nổi bật cho Nhà tuyển dụng
                  if (_canCreateAppointmentCard) ...[
                    Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () {
                          Navigator.pop(bottomSheetContext);
                          _showCreateAppointmentSheet();
                        },
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: const Color(0xFFBBF7D0)),
                            gradient: const LinearGradient(
                              colors: [Color(0xFFF0FDF4), Color(0xFFDCFCE7)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF16A34A),
                                  borderRadius: BorderRadius.circular(13),
                                ),
                                child: const Icon(
                                  Icons.event_available_rounded,
                                  color: Colors.white,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Gửi thẻ lịch hẹn làm việc',
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF14532D),
                                      ),
                                    ),
                                    SizedBox(height: 2),
                                    Text(
                                      'Chốt ngày giờ, địa điểm & yêu cầu xác nhận',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF166534),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.arrow_forward_ios_rounded,
                                size: 15,
                                color: Color(0xFF15803D),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Lưới 4 tiện ích chính
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 16,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x080F172A),
                          blurRadius: 10,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _AttachmentGridTile(
                            icon: Icons.image_rounded,
                            label: 'Hình ảnh',
                            bg: const Color(0xFFEFF6FF),
                            fg: const Color(0xFF2563EB),
                            onTap: () {
                              Navigator.pop(bottomSheetContext);
                              _pickAndUpload(FileType.image);
                            },
                          ),
                        ),
                        Expanded(
                          child: _AttachmentGridTile(
                            icon: Icons.description_rounded,
                            label: _isEmployer ? 'Tài liệu' : 'Tệp / CV',
                            bg: const Color(0xFFF3E8FF),
                            fg: const Color(0xFF7C3AED),
                            onTap: () {
                              Navigator.pop(bottomSheetContext);
                              _pickAndUpload(FileType.any);
                            },
                          ),
                        ),
                        Expanded(
                          child: _AttachmentGridTile(
                            icon: Icons.flash_on_rounded,
                            label: 'Mẫu câu',
                            bg: const Color(0xFFFEF3C7),
                            fg: const Color(0xFFD97706),
                            onTap: () {
                              Navigator.pop(bottomSheetContext);
                              _showQuickRepliesSheet();
                            },
                          ),
                        ),
                        Expanded(
                          child: _AttachmentGridTile(
                            icon: Icons.location_on_rounded,
                            label: 'Địa chỉ',
                            bg: const Color(0xFFE0F2FE),
                            fg: const Color(0xFF0284C7),
                            onTap: () {
                              Navigator.pop(bottomSheetContext);
                              _sendLocationMessage();
                            },
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Thanh chèn nhanh thông tin công việc / địa điểm
                  if (hasJobTitle || hasLocation) ...[
                    const SizedBox(height: 14),
                    const _SheetSectionLabel('CHÈN NHANH VÀO KHUNG CHAT'),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          if (hasJobTitle)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ActionChip(
                                backgroundColor: Colors.white,
                                side: const BorderSide(
                                  color: Color(0xFFE2E8F0),
                                ),
                                avatar: const Icon(
                                  Icons.work_outline_rounded,
                                  size: 16,
                                  color: Color(0xFF2563EB),
                                ),
                                label: Text(
                                  'Vị trí: ${conversation.jobTitle!.trim()}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                onPressed: () {
                                  Navigator.pop(bottomSheetContext);
                                  final snippet =
                                      'Vị trí: ${conversation.jobTitle!.trim()}';
                                  final cur = _messageController.text.trim();
                                  _messageController.text =
                                  cur.isEmpty ? snippet : '$cur\n$snippet';
                                  _messageController.selection =
                                      TextSelection.fromPosition(
                                        TextPosition(
                                          offset: _messageController.text.length,
                                        ),
                                      );
                                },
                              ),
                            ),
                          if (hasLocation)
                            ActionChip(
                              backgroundColor: Colors.white,
                              side: const BorderSide(
                                color: Color(0xFFE2E8F0),
                              ),
                              avatar: const Icon(
                                Icons.place_outlined,
                                size: 16,
                                color: Color(0xFF16A34A),
                              ),
                              label: Text(
                                workLocation.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              onPressed: () {
                                Navigator.pop(bottomSheetContext);
                                final snippet =
                                    '📍 Địa chỉ: ${workLocation.trim()}';
                                final cur = _messageController.text.trim();
                                _messageController.text =
                                cur.isEmpty ? snippet : '$cur\n$snippet';
                                _messageController.selection =
                                    TextSelection.fromPosition(
                                      TextPosition(
                                        offset: _messageController.text.length,
                                      ),
                                    );
                              },
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickAndUpload(FileType type) async {
    try {
      final pickedFile = await FilePicker.pickFile(type: type);
      if (pickedFile == null) return;

      final filePath = pickedFile.path;
      if (filePath == null) {
        _showChatMessage('Không thể đọc tệp đã chọn.', error: true);
        return;
      }

      final fileSize = pickedFile.lengthSync() ?? await pickedFile.length();
      const maxFileSize = 10 * 1024 * 1024;

      if (fileSize == null) {
        _showChatMessage('Không thể xác định kích thước tệp.', error: true);
        return;
      }

      if (fileSize > maxFileSize) {
        _showChatMessage('Tệp không được vượt quá 10 MB.', error: true);
        return;
      }

      setState(() => _uploadingFile = true);

      await _chatService.uploadFile(
        conversationId: conversation.id,
        filePath: filePath,
        fileName: pickedFile.name,
      );
    } on DioException catch (e) {
      if (!mounted) return;
      _showChatMessage(
        _dioErrorMessage(e, fallback: 'Không thể gửi tệp'),
        error: true,
      );
    } catch (e) {
      if (!mounted) return;
      _showChatMessage('Không thể gửi tệp: $e', error: true);
    } finally {
      if (mounted) setState(() => _uploadingFile = false);
    }
  }

  Future<void> _openAttachment(String fileUrl) async {
    try {
      final resolvedUrl = _chatService.resolveFileUrl(fileUrl);
      final uri = Uri.parse(resolvedUrl);
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);

      if (!opened && mounted) {
        _showChatMessage('Không thể mở tệp đính kèm.', error: true);
      }
    } catch (_) {
      if (!mounted) return;
      _showChatMessage('Không thể mở tệp đính kèm.', error: true);
    }
  }

  String _dioErrorMessage(DioException error, {required String fallback}) {
    final data = error.response?.data;
    if (data is Map && data['message'] != null) {
      final rawMessage = data['message'];
      if (rawMessage is List) return rawMessage.join('\n');
      return rawMessage.toString();
    }
    return fallback;
  }

  void _showChatMessage(String message, {bool error = false}) {
    if (!mounted) return;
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

  // ==============================
  // UI HELPERS
  // ==============================

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  ChatMessage? _findReplyMessage(String? replyToId) {
    if (replyToId == null || replyToId.isEmpty) return null;
    for (final message in _messages) {
      if (message.id == replyToId) return message;
    }
    return null;
  }

  void _showConversationMembers() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          children: [
            if (_canChangeGroupAvatar) ...[
              ListTile(
                leading: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AppAvatar(
                      imageUrl: _conversationAvatarUrl,
                      name: conversation.displayName,
                      radius: 24,
                      fallbackIcon: _conversationIcon(),
                    ),
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Color(0xFF2563EB),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.camera_alt_rounded,
                          size: 12,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                title: const Text(
                  'Đổi ảnh đại diện nhóm',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'Chọn ảnh từ thiết bị và căn chỉnh khung tròn',
                ),
                trailing: _uploadingGroupAvatar
                    ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
                    : const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _changeGroupAvatar();
                },
              ),
              const Divider(height: 16),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
              child: Text(
                'Thành viên (${conversation.members.length})',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            ...conversation.members.map((member) {
              final isSelf = member.userId == _currentUserId;
              final isOwner = member.memberRole == 'OWNER';
              final roleLabel = isSelf
                  ? 'Bạn'
                  : member.role == 'EMPLOYER'
                  ? 'Nhà tuyển dụng'
                  : member.role == 'WORKER'
                  ? 'Người lao động'
                  : 'Thành viên';
              return ListTile(
                leading: AppAvatar(
                  imageUrl: member.avatarUrl,
                  name: member.displayName,
                  radius: 20,
                ),
                title: Text(member.displayName),
                subtitle: Text(
                  isOwner ? '$roleLabel · Quản trị viên' : roleLabel,
                ),
                trailing: isSelf
                    ? const Icon(Icons.check_circle, color: Color(0xFF16A34A))
                    : null,
              );
            }),
          ],
        ),
      ),
    );
  }

  IconData _conversationIcon() {
    switch (conversation.type) {
      case 'APPLICANT_GROUP':
        return Icons.groups_rounded;
      case 'SELECTED_GROUP':
        return Icons.group_work_rounded;
      default:
        return Icons.person_rounded;
    }
  }

  @override
  void dispose() {
    _typingTimer?.cancel();

    if (_typingSent && _socketConnected) {
      _chatSocketService.setTyping(
        conversationId: conversation.id,
        isTyping: false,
      );
    }

    _chatSocketService.disconnect();

    _messageController.dispose();
    _inChatSearchController.dispose();
    _scrollController.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final highlightedMessageIndex = _matchedMessageIndices.isEmpty
        ? -1
        : _matchedMessageIndices[_activeMatchCursor];

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        titleSpacing: 0,
        title: Row(
          children: [
            AppAvatar(
              imageUrl: _conversationAvatarUrl,
              name: conversation.displayName,
              radius: 19.5,
              fallbackIcon: _conversationIcon(),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    conversation.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: _statusDotActive ? Colors.green : Colors.grey,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          !_socketConnected
                              ? 'Đang kết nối...'
                              : (_typingStatusText ??
                              _presenceStatusText ??
                              conversation.subtitle),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (conversation.jobTitle != null &&
                      conversation.jobTitle!.isNotEmpty) ...[
                    const SizedBox(height: 1),
                    Text(
                      conversation.jobTitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: Color(0xFF2563EB),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (conversation.type == 'PRIVATE')
            IconButton(
              tooltip: 'Gọi thoại',
              onPressed: _startVoiceCall,
              icon: const Icon(
                Icons.call_outlined,
                color: Color(0xFF2563EB),
                size: 22,
              ),
            ),
          IconButton(
            tooltip: 'Tùy chọn & Tiện ích hỗ trợ',
            onPressed: _showMoreOptionsSheet,
            icon: const Icon(Icons.more_vert_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_searchingInChat)
            Container(
              padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(
                  bottom: BorderSide(color: Colors.grey.shade200),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.search_rounded,
                    size: 19,
                    color: Color(0xFF2563EB),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _inChatSearchController,
                      autofocus: true,
                      onChanged: _runInChatSearch,
                      decoration: const InputDecoration(
                        hintText: 'Tìm nội dung tin nhắn...',
                        isDense: true,
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  if (_matchedMessageIndices.isNotEmpty)
                    Text(
                      '${_activeMatchCursor + 1}/${_matchedMessageIndices.length}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF2563EB),
                      ),
                    ),
                  IconButton(
                    icon: const Icon(Icons.keyboard_arrow_up_rounded),
                    onPressed: _matchedMessageIndices.isEmpty
                        ? null
                        : () => _jumpMatch(-1),
                  ),
                  IconButton(
                    icon: const Icon(Icons.keyboard_arrow_down_rounded),
                    onPressed: _matchedMessageIndices.isEmpty
                        ? null
                        : () => _jumpMatch(1),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 19),
                    onPressed: () {
                      setState(() {
                        _searchingInChat = false;
                        _inChatSearchController.clear();
                        _matchedMessageIndices = [];
                      });
                    },
                  ),
                ],
              ),
            ),
          if (!_canSend && !_loading)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              color: const Color(0xFFFFF7ED),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.info_outline, size: 17, color: Color(0xFFEA580C)),
                  SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Nhóm ứng viên chỉ nhận thông báo từ nhà tuyển dụng.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Color(0xFF9A3412)),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                ? _buildEmptyMessages()
                : ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final message = _messages[index];
                final replyMessage =
                _findReplyMessage(message.replyToId);
                final mine = message.senderId == _currentUserId;
                final prevMessage =
                index > 0 ? _messages[index - 1] : null;
                final showSenderAvatar = !mine &&
                    (prevMessage == null ||
                        prevMessage.senderId != message.senderId ||
                        prevMessage.messageType == 'CALL_LOG');
                final senderAvatarUrl =
                mine ? null : _avatarUrlForUser(message.senderId);
                final receiptText = mine && _isLastOwnMessage(index)
                    ? _getReceiptText(message)
                    : null;
                final appointmentId = message.appointment?.id ??
                    message.appointmentId ??
                    '';

                return _MessageBubble(
                  message: message,
                  currentUserId: _currentUserId,
                  replyMessage: replyMessage,
                  mine: mine,
                  showSenderAvatar: showSenderAvatar,
                  senderAvatarUrl: senderAvatarUrl,
                  highlighted: index == highlightedMessageIndex,
                  receiptText: receiptText,
                  showSenderName: conversation.type != 'PRIVATE' &&
                      showSenderAvatar,
                  attachmentUrl: message.fileUrl == null
                      ? null
                      : _chatService
                      .resolveFileUrl(message.fileUrl!),
                  onOpenAttachment: message.fileUrl == null
                      ? null
                      : () {
                    _openAttachment(message.fileUrl!);
                  },
                  onManage: () => _showMessageActions(message),
                  onReaction: (emoji) =>
                      _toggleReaction(message, emoji),
                  isRespondingAppointment: appointmentId.isNotEmpty &&
                      _respondingAppointmentIds
                          .contains(appointmentId),
                  onRespondAppointment: (status) =>
                      _respondToAppointment(message, status),
                );
              },
            ),
          ),
          if (_canSend) _buildMessageComposer(),
        ],
      ),
    );
  }

  Widget _buildEmptyMessages() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 78,
            height: 78,
            decoration: BoxDecoration(
              color: const Color(0xFF2563EB).withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.chat_bubble_outline_rounded,
              size: 34,
              color: Color(0xFF2563EB),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Chưa có tin nhắn',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            conversation.type == 'APPLICANT_GROUP'
                ? 'Thông báo từ nhà tuyển dụng sẽ xuất hiện tại đây.'
                : 'Hãy bắt đầu cuộc trò chuyện.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageComposer() {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 12,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_replyingTo != null) _buildReplyPreview(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Đính kèm & Tiện ích',
                  onPressed: _uploadingFile ? null : _showAttachmentMenu,
                  icon: _uploadingFile
                      ? const SizedBox(
                    width: 21,
                    height: 21,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                      : const Icon(Icons.add_circle_outline_rounded),
                  color: const Color(0xFF2563EB),
                ),
                Expanded(
                  child: TextField(
                    controller: _messageController,
                    onChanged: _handleTypingChanged,
                    minLines: 1,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.newline,
                    decoration: InputDecoration(
                      hintText: 'Nhập tin nhắn...',
                      filled: true,
                      fillColor: const Color(0xFFF1F5F9),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 11,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: const BorderSide(color: Color(0xFFBFDBFE)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 45,
                  height: 45,
                  decoration: const BoxDecoration(
                    color: Color(0xFF2563EB),
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    onPressed: _sending ? null : _send,
                    icon: _sending
                        ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                        : const Icon(
                      Icons.send_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReplyPreview() {
    final reply = _replyingTo!;
    String preview = reply.content ?? 'Tin nhắn';

    if (reply.messageType == 'IMAGE') {
      preview = '📷 Hình ảnh';
    } else if (reply.messageType == 'FILE') {
      preview = '📎 Tệp đính kèm';
    } else if (reply.messageType == 'APPOINTMENT_CARD') {
      preview = '📅 Thẻ lịch hẹn làm việc';
    } else if (reply.messageType == 'CALL_LOG') {
      preview = reply.content ?? '📞 Cuộc gọi thoại';
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(12),
        border: const Border(
          left: BorderSide(color: Color(0xFF2563EB), width: 3),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  reply.senderId == _currentUserId
                      ? 'Trả lời chính bạn'
                      : 'Trả lời ${reply.senderName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF2563EB),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  preview,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () {
              setState(() => _replyingTo = null);
            },
            icon: const Icon(Icons.close_rounded, size: 19),
          ),
        ],
      ),
    );
  }
}

// ========================================
// MORE SHEET & ATTACHMENT SHEET WIDGETS
// ========================================

class _SheetSectionLabel extends StatelessWidget {
  const _SheetSectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
          color: Color(0xFF64748B),
        ),
      ),
    );
  }
}

class _GroupedMenuCard extends StatelessWidget {
  const _GroupedMenuCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x080F172A),
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}

class _RoundHeaderAction extends StatelessWidget {
  const _RoundHeaderAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: active
                    ? const Color(0xFFDBEAFE)
                    : const Color(0xFFF1F5F9),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 20,
                color: active
                    ? const Color(0xFF2563EB)
                    : const Color(0xFF334155),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: active
                    ? const Color(0xFF2563EB)
                    : const Color(0xFF475569),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AttachmentGridTile extends StatelessWidget {
  const _AttachmentGridTile({
    required this.icon,
    required this.label,
    required this.bg,
    required this.fg,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: fg, size: 25),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1E293B),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SupportTile extends StatelessWidget {
  const _SupportTile({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.showDivider = true,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 2,
          ),
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          title: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F172A),
            ),
          ),
          subtitle: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          trailing: const Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: Color(0xFF94A3B8),
          ),
          onTap: onTap,
        ),
        if (showDivider)
          const Divider(
            height: 1,
            indent: 68,
            endIndent: 14,
            color: Color(0xFFF1F5F9),
          ),
      ],
    );
  }
}

// ========================================
// MESSAGE BUBBLE
// ========================================

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.currentUserId,
    required this.mine,
    required this.showSenderAvatar,
    required this.senderAvatarUrl,
    required this.showSenderName,
    required this.replyMessage,
    required this.attachmentUrl,
    required this.onOpenAttachment,
    required this.onManage,
    required this.onReaction,
    required this.receiptText,
    required this.isRespondingAppointment,
    required this.onRespondAppointment,
    this.highlighted = false,
  });

  final ChatMessage message;
  final String currentUserId;
  final ChatMessage? replyMessage;

  final bool mine;
  final bool showSenderAvatar;
  final String? senderAvatarUrl;
  final bool showSenderName;
  final bool highlighted;

  final String? attachmentUrl;
  final String? receiptText;

  final VoidCallback? onOpenAttachment;
  final VoidCallback? onManage;
  final ValueChanged<String> onReaction;

  final bool isRespondingAppointment;
  final ValueChanged<String> onRespondAppointment;

  Widget _wrapWithSenderAvatar(Widget bubble) {
    if (mine) {
      return Align(
        alignment: Alignment.centerRight,
        child: bubble,
      );
    }

    return Padding(
      padding: EdgeInsets.only(top: showSenderAvatar ? 4 : 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showSenderAvatar)
            AppAvatar(
              imageUrl: senderAvatarUrl,
              name: message.senderName,
              radius: 15,
            )
          else
            const SizedBox(width: 30),
          const SizedBox(width: 8),
          Flexible(child: bubble),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isAppointment =
        message.recalledAt == null && message.messageType == 'APPOINTMENT_CARD';
    final isCallLog =
        message.recalledAt == null && message.messageType == 'CALL_LOG';
    final isCleanImage = message.recalledAt == null &&
        message.messageType == 'IMAGE' &&
        attachmentUrl != null &&
        message.replyToId == null &&
        (!showSenderName || mine);

    final maxBubbleWidth = mine
        ? (isAppointment ? 315.0 : 290.0)
        : (screenWidth - 78).clamp(210.0, isAppointment ? 285.0 : 260.0);

    if (isCallLog) {
      final rawText = (message.content ?? '📞 Cuộc gọi thoại')
          .replaceFirst(RegExp(r'^📞\s*'), '');
      final isMissed = rawText.toLowerCase().contains('nhỡ') ||
          rawText.toLowerCase().contains('từ chối');

      return _wrapWithSenderAvatar(
        Container(
          margin: const EdgeInsets.only(bottom: 9),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: highlighted
                  ? const Color(0xFFF59E0B)
                  : const Color(0xFFE2E8F0),
              width: highlighted ? 2 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.035),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: isMissed
                      ? const Color(0xFFFEE2E2)
                      : const Color(0xFFDCFCE7),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isMissed ? Icons.call_missed_rounded : Icons.call_rounded,
                  size: 16,
                  color: isMissed
                      ? const Color(0xFFDC2626)
                      : const Color(0xFF16A34A),
                ),
              ),
              const SizedBox(width: 9),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      rawText,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      message.timeText,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: Colors.grey.shade500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (isCleanImage) {
      return _wrapWithSenderAvatar(
        GestureDetector(
          onLongPress: onManage,
          child: Container(
            margin: const EdgeInsets.only(bottom: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: highlighted
                  ? Border.all(color: const Color(0xFFF59E0B), width: 2.2)
                  : Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0D0F172A),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment:
              mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                Stack(
                  children: [
                    _buildImageAttachment(borderRadius: 15),
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.58),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          receiptText != null
                              ? '${message.timeText} · $receiptText'
                              : message.timeText,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (message.reactions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 5, 8, 6),
                    child: _buildReactions(),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return _wrapWithSenderAvatar(
      GestureDetector(
        onLongPress: onManage,
        child: Container(
          constraints: BoxConstraints(maxWidth: maxBubbleWidth),
          margin: const EdgeInsets.only(bottom: 9),
          padding: const EdgeInsets.fromLTRB(13, 9, 13, 7),
          decoration: BoxDecoration(
            color: isAppointment
                ? Colors.white
                : (mine ? const Color(0xFF2563EB) : Colors.white),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(17),
              topRight: const Radius.circular(17),
              bottomLeft: Radius.circular(mine ? 17 : 5),
              bottomRight: Radius.circular(mine ? 5 : 17),
            ),
            border: highlighted
                ? Border.all(color: const Color(0xFFF59E0B), width: 2.2)
                : (isAppointment
                ? Border.all(color: const Color(0xFFBFDBFE), width: 1.2)
                : null),
            boxShadow: (mine && !isAppointment)
                ? null
                : [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.045),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment:
            mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              if (!mine && showSenderName) ...[
                Text(
                  message.senderName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF2563EB),
                  ),
                ),
                const SizedBox(height: 5),
              ],
              if (message.replyToId != null)
                _ReplyInsideBubble(
                  replyMessage: replyMessage,
                  mine: mine && !isAppointment,
                ),
              if (message.recalledAt != null)
                Text(
                  'Tin nhắn đã được thu hồi',
                  style: TextStyle(
                    color: mine ? Colors.white70 : Colors.grey.shade600,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              if (isAppointment)
                _AppointmentCardContent(
                  message: message,
                  mine: mine,
                  isResponding: isRespondingAppointment,
                  onRespond: onRespondAppointment,
                ),
              if (message.recalledAt == null &&
                  message.messageType == 'IMAGE' &&
                  attachmentUrl != null)
                _buildImageAttachment(borderRadius: 12),
              if (message.recalledAt == null &&
                  message.messageType == 'FILE' &&
                  attachmentUrl != null)
                _buildFileAttachment(),
              if (message.recalledAt == null && message.messageType == 'TEXT')
                Text(
                  message.content ?? '',
                  style: TextStyle(
                    color: mine ? Colors.white : Colors.black87,
                    fontSize: 14,
                    height: 1.35,
                  ),
                ),
              if (message.recalledAt == null &&
                  (message.messageType == 'IMAGE' ||
                      message.messageType == 'FILE') &&
                  attachmentUrl == null)
                Text(
                  message.messageType == 'IMAGE'
                      ? '📷 Hình ảnh'
                      : '📎 Tệp đính kèm',
                  style: TextStyle(color: mine ? Colors.white : Colors.black87),
                ),
              const SizedBox(height: 5),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (message.replyToId != null) ...[
                    Icon(
                      Icons.reply_rounded,
                      size: 11,
                      color: (mine && !isAppointment)
                          ? Colors.white60
                          : Colors.grey.shade400,
                    ),
                    const SizedBox(width: 3),
                  ],
                  Text(
                    message.timeText,
                    style: TextStyle(
                      fontSize: 10,
                      color: (mine && !isAppointment)
                          ? Colors.white70
                          : Colors.grey.shade500,
                    ),
                  ),
                  if (receiptText != null) ...[
                    const SizedBox(width: 5),
                    Text(
                      '· $receiptText',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: receiptText == 'Đã xem'
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: (mine && !isAppointment)
                            ? Colors.white70
                            : Colors.grey.shade500,
                      ),
                    ),
                  ],
                  if (message.editedAt != null &&
                      message.recalledAt == null) ...[
                    const SizedBox(width: 5),
                    Text(
                      '· đã sửa',
                      style: TextStyle(
                        fontSize: 10,
                        color: (mine && !isAppointment)
                            ? Colors.white70
                            : Colors.grey.shade500,
                      ),
                    ),
                  ],
                ],
              ),
              if (message.reactions.isNotEmpty &&
                  message.recalledAt == null) ...[
                const SizedBox(height: 5),
                _buildReactions(),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReactions() {
    final counts = <String, int>{};
    for (final reaction in message.reactions) {
      counts.update(reaction.emoji, (count) => count + 1, ifAbsent: () => 1);
    }

    return Wrap(
      spacing: 5,
      runSpacing: 4,
      children: counts.entries.map((entry) {
        final selected = message.reactions.any(
              (reaction) =>
          reaction.emoji == entry.key && reaction.userId == currentUserId,
        );
        return InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => onReaction(entry.key),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: selected
                  ? const Color(0xFFDBEAFE)
                  : Colors.black.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '${entry.key} ${entry.value}',
              style: const TextStyle(fontSize: 11),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildImageAttachment({double borderRadius = 12}) {
    return GestureDetector(
      onTap: onOpenAttachment,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Image.network(
          attachmentUrl!,
          width: 225,
          height: 185,
          fit: BoxFit.cover,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return Container(
              width: 225,
              height: 185,
              alignment: Alignment.center,
              color: Colors.grey.shade200,
              child: const CircularProgressIndicator(),
            );
          },
          errorBuilder: (context, error, stackTrace) {
            return Container(
              width: 225,
              height: 130,
              alignment: Alignment.center,
              color: Colors.grey.shade200,
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.broken_image_outlined),
                  SizedBox(height: 6),
                  Text('Không tải được ảnh'),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildFileAttachment() {
    final rawUrl = message.fileUrl ?? '';
    final fileName =
    rawUrl.isNotEmpty ? _extractFileName(rawUrl) : 'Tệp đính kèm';
    final dotIdx = fileName.lastIndexOf('.');
    final ext = (dotIdx != -1 && dotIdx < fileName.length - 1)
        ? fileName.substring(dotIdx + 1).toUpperCase()
        : 'FILE';

    return InkWell(
      onTap: onOpenAttachment,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: mine
              ? Colors.white.withValues(alpha: 0.16)
              : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
              decoration: BoxDecoration(
                color: mine ? Colors.white : const Color(0xFF7C3AED),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                ext.length > 4 ? 'FILE' : ext,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: mine ? const Color(0xFF1D4ED8) : Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 9),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: mine ? Colors.white : const Color(0xFF0F172A),
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    'Chạm để mở tệp',
                    style: TextStyle(
                      color: mine ? Colors.white70 : const Color(0xFF64748B),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.open_in_new_rounded,
              size: 16,
              color: mine ? Colors.white70 : Colors.grey.shade600,
            ),
          ],
        ),
      ),
    );
  }
}

// ========================================
// APPOINTMENT CARD CONTENT
// ========================================

class _AppointmentCardContent extends StatelessWidget {
  const _AppointmentCardContent({
    required this.message,
    required this.mine,
    required this.isResponding,
    required this.onRespond,
  });

  final ChatMessage message;
  final bool mine;
  final bool isResponding;
  final ValueChanged<String> onRespond;

  (String label, Color bg, Color fg, IconData icon) _statusBadge(
      String status,
      ) {
    switch (status) {
      case 'CONFIRMED':
        return (
        'Đã xác nhận',
        const Color(0xFFDCFCE7),
        const Color(0xFF15803D),
        Icons.check_circle_rounded,
        );
      case 'DECLINED':
        return (
        'Đã từ chối',
        const Color(0xFFFEE2E2),
        const Color(0xFFB91C1C),
        Icons.cancel_rounded,
        );
      case 'COMPLETED':
        return (
        'Hoàn thành (+5% uy tín)',
        const Color(0xFFDBEAFE),
        const Color(0xFF1D4ED8),
        Icons.verified_rounded,
        );
      case 'NO_SHOW':
        return (
        'Vắng mặt (-15% uy tín)',
        const Color(0xFFFFEDD5),
        const Color(0xFFC2410C),
        Icons.warning_amber_rounded,
        );
      case 'CANCELLED':
        return (
        'Đã hủy',
        const Color(0xFFF1F5F9),
        const Color(0xFF475569),
        Icons.block_rounded,
        );
      default:
        return (
        'Chờ xác nhận',
        const Color(0xFFFEF3C7),
        const Color(0xFFB45309),
        Icons.schedule_rounded,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final WorkAppointment? appt = message.appointment;
    final status = appt?.status ?? 'PENDING';
    final (statusLabel, badgeBg, badgeFg, statusIcon) = _statusBadge(status);

    final canWorkerRespond =
        !mine && status == 'PENDING' && (appt?.id.isNotEmpty ?? false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.event_available_rounded,
                size: 16,
                color: Color(0xFF2563EB),
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'THẺ LỊCH HẸN',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1D4ED8),
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusIcon, size: 12, color: badgeFg),
                    const SizedBox(width: 3),
                    Text(
                      statusLabel,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: badgeFg,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 9),
        Text(
          appt?.jobTitle ?? message.content ?? 'Lịch hẹn làm việc',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: Colors.black87,
          ),
        ),
        if (appt != null) ...[
          const SizedBox(height: 7),
          Row(
            children: [
              Icon(
                Icons.access_time_filled_rounded,
                size: 15,
                color: Colors.grey.shade600,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  appt.formattedDateTime,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: appt.location.trim().isEmpty
                ? null
                : () async {
              final query = Uri.encodeComponent(appt.location.trim());
              final uri = Uri.parse(
                'https://www.google.com/maps/search/?api=1&query=$query',
              );
              await launchUrl(uri, mode: LaunchMode.externalApplication);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.location_on_rounded,
                    size: 15,
                    color: Color(0xFF2563EB),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      appt.location,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF1D4ED8),
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (appt.instruction != null &&
              appt.instruction!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Dặn dò: ${appt.instruction!.trim()}',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade700,
                  height: 1.3,
                ),
              ),
            ),
          ],
        ],
        if (canWorkerRespond) ...[
          const SizedBox(height: 10),
          if (isResponding)
            const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => onRespond('DECLINED'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFB91C1C),
                      side: const BorderSide(color: Color(0xFFFECACA)),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    child: const Text(
                      'Từ chối',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: () => onRespond('CONFIRMED'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF16A34A),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    child: const Text(
                      'Xác nhận tham gia',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
        ] else if (mine && status == 'PENDING') ...[
          const SizedBox(height: 8),
          Text(
            'Đang chờ ứng viên xác nhận tham gia...',
            style: TextStyle(
              fontSize: 11.5,
              fontStyle: FontStyle.italic,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ],
    );
  }
}

// ========================================
// REPLY INSIDE MESSAGE
// ========================================

class _ReplyInsideBubble extends StatelessWidget {
  const _ReplyInsideBubble({required this.replyMessage, required this.mine});

  final ChatMessage? replyMessage;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    String name = 'Tin nhắn đã trả lời';
    String content = 'Nội dung tin nhắn';

    if (replyMessage != null) {
      name = replyMessage!.senderName;

      if (replyMessage!.recalledAt != null) {
        content = 'Tin nhắn đã được thu hồi';
      } else {
        switch (replyMessage!.messageType) {
          case 'IMAGE':
            content = '📷 Hình ảnh';
            break;
          case 'FILE':
            content = '📎 Tệp đính kèm';
            break;
          case 'APPOINTMENT_CARD':
            content = '📅 Thẻ lịch hẹn làm việc';
            break;
          case 'CALL_LOG':
            content = replyMessage!.content ?? '📞 Cuộc gọi thoại';
            break;
          default:
            content = replyMessage!.content ?? 'Tin nhắn';
        }
      }
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: mine
            ? Colors.white.withValues(alpha: 0.14)
            : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(9),
        border: Border(
          left: BorderSide(
            width: 3,
            color: mine ? Colors.white70 : const Color(0xFF2563EB),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: mine ? Colors.white : const Color(0xFF2563EB),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            content,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: mine ? Colors.white70 : Colors.grey.shade700,
            ),
          ),
        ],
      ),
    );
  }
}

String _extractFileName(String url) {
  final clean = url.split('?').first;
  final segments = clean.split('/');
  final raw = segments.isNotEmpty ? segments.last : '';
  final decoded = Uri.decodeComponent(raw);
  if (decoded.isEmpty) return 'Tài liệu đính kèm';
  final stripped = decoded.replaceFirst(RegExp(r'^\d{10,}-'), '');
  return stripped.isEmpty ? decoded : stripped;
}