import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/chat_conversation.dart';
import '../../services/chat_service.dart';
import '../../widgets/app_avatar.dart';
import 'chat_screen.dart';

enum _MessageFilterTab { all, unread, pinned, hidden }

class WorkerMessagesScreen extends StatefulWidget {
  const WorkerMessagesScreen({
    super.key,
    this.onUnreadChanged,
  });

  final ValueChanged<int>? onUnreadChanged;

  @override
  State<WorkerMessagesScreen> createState() => _WorkerMessagesScreenState();
}

class _WorkerMessagesScreenState extends State<WorkerMessagesScreen> {
  final ChatService _chatService = ChatService();
  final TextEditingController _searchController = TextEditingController();
  final Map<String, GlobalKey> _itemKeys = {};

  List<ChatConversation> _conversations = [];
  ConversationLocalPrefs _prefs = const ConversationLocalPrefs();
  String _currentUserId = '';

  bool _loading = true;
  String? _error;

  _MessageFilterTab _activeTab = _MessageFilterTab.all;
  bool _multiSelectMode = false;
  final Set<String> _selectedIds = {};

  // Tìm kiếm theo số điện thoại
  Timer? _phoneSearchTimer;
  bool _searchingPhone = false;
  bool _openingDirectChat = false;
  ChatPhoneUser? _phoneMatchedUser;
  String? _phoneSearchMessage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _phoneSearchTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final results = await Future.wait([
        _chatService.getCurrentUserId(),
        _chatService.getConversations(),
        _chatService.getConversationPrefs(),
      ]);

      if (!mounted) return;

      final userId = results[0] as String;
      final data = results[1] as List<ChatConversation>;
      final prefs = results[2] as ConversationLocalPrefs;

      setState(() {
        _currentUserId = userId;
        _conversations = data;
        _prefs = prefs;
      });

      _notifyUnreadCount();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Không thể tải cuộc trò chuyện';
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  int get _totalUnreadCount => _conversations
      .where((c) => !_prefs.deletedIds.contains(c.id))
      .fold<int>(0, (total, c) => total + _effectiveUnreadCount(c));

  void _notifyUnreadCount() {
    widget.onUnreadChanged?.call(_totalUnreadCount);
  }

  int _effectiveUnreadCount(ChatConversation c) {
    if (c.unreadCount > 0) return c.unreadCount;
    return _prefs.forcedUnreadIds.contains(c.id) ? 1 : 0;
  }

  bool _isPinned(String id) => _prefs.pinnedIds.contains(id);
  bool _isMuted(String id) => _prefs.mutedIds.contains(id);
  bool _isHidden(String id) => _prefs.hiddenIds.contains(id);

  // =====================================================
  // PHONE SEARCH LOGIC (ZALO-STYLE)
  // =====================================================

  bool _isValidPhoneQuery(String input) {
    final cleaned = input.replaceAll(RegExp(r'[\s.\-()]'), '');
    return RegExp(r'^(\+84|84|0)\d{8,10}$').hasMatch(cleaned);
  }

  bool _isPartialPhoneDigits(String input) {
    final cleaned = input.replaceAll(RegExp(r'[\s.\-()]'), '');
    return RegExp(r'^(\+84|84|0)\d{2,7}$').hasMatch(cleaned);
  }

  void _onSearchQueryChanged(String value) {
    _phoneSearchTimer?.cancel();
    final trimmed = value.trim();

    if (!_isValidPhoneQuery(trimmed)) {
      setState(() {
        _searchingPhone = false;
        _phoneMatchedUser = null;
        _phoneSearchMessage = _isPartialPhoneDigits(trimmed)
            ? 'Nhập đủ 10 số điện thoại để tìm người dùng...'
            : null;
      });
      return;
    }

    setState(() {
      _searchingPhone = true;
      _phoneMatchedUser = null;
      _phoneSearchMessage = null;
    });

    _phoneSearchTimer = Timer(const Duration(milliseconds: 400), () async {
      try {
        final user = await _chatService.searchUserByPhone(trimmed);
        if (!mounted || _searchController.text.trim() != trimmed) return;

        setState(() {
          _searchingPhone = false;
          _phoneMatchedUser = user;
          _phoneSearchMessage = user == null
              ? 'Không tìm thấy tài khoản nào dùng số điện thoại này.'
              : null;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _searchingPhone = false;
          _phoneMatchedUser = null;
          _phoneSearchMessage = 'Không thể tra cứu số điện thoại lúc này.';
        });
      }
    });
  }

  Future<void> _startChatWithPhoneUser(ChatPhoneUser user) async {
    if (_openingDirectChat) return;

    ChatConversation? existing;
    for (final c in _conversations) {
      if (c.type == 'PRIVATE' &&
          !_prefs.deletedIds.contains(c.id) &&
          c.members.any((m) => m.userId == user.id)) {
        existing = c;
        break;
      }
    }

    setState(() => _openingDirectChat = true);
    try {
      final targetConversation =
          existing ?? await _chatService.openDirectConversation(user.id);
      if (!mounted) return;

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatScreen(conversation: targetConversation),
        ),
      );
      await _load();
    } catch (_) {
      if (!mounted) return;
      _showSnack('Không thể mở cuộc trò chuyện với ${user.displayName}');
    } finally {
      if (mounted) {
        setState(() => _openingDirectChat = false);
      }
    }
  }

  List<ChatConversation> get _visibleConversations {
    final query = _searchController.text.trim().toLowerCase();

    final list = _conversations.where((c) {
      if (_prefs.deletedIds.contains(c.id)) return false;

      final hidden = _isHidden(c.id);
      if (_activeTab == _MessageFilterTab.hidden) {
        if (!hidden) return false;
      } else {
        if (hidden) return false;
      }

      if (_activeTab == _MessageFilterTab.unread &&
          _effectiveUnreadCount(c) <= 0) {
        return false;
      }
      if (_activeTab == _MessageFilterTab.pinned && !_isPinned(c.id)) {
        return false;
      }

      if (query.isNotEmpty) {
        final matchName = c.displayName.toLowerCase().contains(query);
        final matchJob = (c.jobTitle ?? '').toLowerCase().contains(query);
        final matchMsg =
        (c.lastMessage?.content ?? '').toLowerCase().contains(query);
        if (!matchName && !matchJob && !matchMsg) return false;
      }

      return true;
    }).toList();

    list.sort((a, b) {
      final aPin = _isPinned(a.id) ? 0 : 1;
      final bPin = _isPinned(b.id) ? 0 : 1;
      return aPin.compareTo(bPin);
    });

    return list;
  }

  int get _hiddenCount => _conversations
      .where(
        (c) =>
    !_prefs.deletedIds.contains(c.id) && _prefs.hiddenIds.contains(c.id),
  )
      .length;

  String? _avatarUrlFor(ChatConversation conversation) {
    if (conversation.type == 'PRIVATE') {
      for (final member in conversation.members) {
        if (member.userId != _currentUserId &&
            member.avatarUrl != null &&
            member.avatarUrl!.isNotEmpty) {
          return member.avatarUrl;
        }
      }
      return null;
    }
    return conversation.avatarUrl;
  }

  // =====================================================
  // LONG PRESS ZALO-STYLE CONTEXT OVERLAY
  // =====================================================

  Future<void> _showConversationContextOverlay(
      ChatConversation conversation,
      ) async {
    HapticFeedback.mediumImpact();

    double anchorTop = 180;
    final key = _itemKeys[conversation.id];
    final box = key?.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      anchorTop = box.localToGlobal(Offset.zero).dy;
    }

    final action = await Navigator.of(context).push<String>(
      PageRouteBuilder<String>(
        opaque: false,
        barrierDismissible: true,
        barrierColor: Colors.black.withValues(alpha: 0.52),
        transitionDuration: const Duration(milliseconds: 180),
        reverseTransitionDuration: const Duration(milliseconds: 140),
        pageBuilder: (routeContext, animation, _) {
          return FadeTransition(
            opacity: animation,
            child: _ZaloContextOverlay(
              conversation: conversation,
              avatarUrl: _avatarUrlFor(conversation),
              anchorTop: anchorTop,
              isUnread: _effectiveUnreadCount(conversation) > 0,
              isPinned: _isPinned(conversation.id),
              isMuted: _isMuted(conversation.id),
              isHidden: _isHidden(conversation.id),
            ),
          );
        },
      ),
    );

    if (!mounted || action == null) return;
    await _handleContextAction(conversation, action);
  }

  Future<void> _handleContextAction(
      ChatConversation conversation,
      String action,
      ) async {
    switch (action) {
      case 'toggle_unread':
        final currentlyUnread = _effectiveUnreadCount(conversation) > 0;
        if (currentlyUnread) {
          await _chatService.markConversationRead(conversation.id);
          final updated = await _chatService.getConversationPrefs();
          if (!mounted) return;
          setState(() {
            _prefs = updated;
            final idx =
            _conversations.indexWhere((c) => c.id == conversation.id);
            if (idx >= 0) {
              _conversations[idx] = conversation.copyWith(
                unreadCount: 0,
                markedUnread: false,
              );
            }
          });
          _showSnack('Đã đánh dấu đã đọc');
        } else {
          final updated = await _chatService.setConversationForcedUnread(
            conversation.id,
            unread: true,
          );
          if (!mounted) return;
          setState(() => _prefs = updated);
          _showSnack('Đã đánh dấu chưa đọc');
        }
        _notifyUnreadCount();
        break;

      case 'toggle_pin':
        final wasPinned = _isPinned(conversation.id);
        final updated =
        await _chatService.togglePinConversation(conversation.id);
        if (!mounted) return;
        setState(() => _prefs = updated);
        _showSnack(wasPinned ? 'Đã bỏ ghim cuộc trò chuyện' : 'Đã ghim lên đầu');
        break;

      case 'toggle_mute':
        final wasMuted = _isMuted(conversation.id);
        final updated =
        await _chatService.toggleMuteConversation(conversation.id);
        if (!mounted) return;
        setState(() => _prefs = updated);
        _showSnack(
          wasMuted ? 'Đã bật lại thông báo' : 'Đã tắt thông báo cuộc trò chuyện',
        );
        break;

      case 'toggle_hide':
        final wasHidden = _isHidden(conversation.id);
        final updated = await _chatService.setConversationHidden(
          conversation.id,
          hidden: !wasHidden,
        );
        if (!mounted) return;
        setState(() => _prefs = updated);
        _showSnack(
          wasHidden
              ? 'Đã bỏ ẩn cuộc trò chuyện'
              : 'Đã ẩn cuộc trò chuyện (xem tại mục Đã ẩn)',
        );
        break;

      case 'delete':
        final confirm = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: const Text('Xóa cuộc trò chuyện?'),
            content: Text(
              'Cuộc trò chuyện với "${conversation.displayName}" sẽ bị xóa khỏi danh sách của bạn.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Hủy'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                ),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Xóa'),
              ),
            ],
          ),
        );
        if (confirm != true) return;
        final updated =
        await _chatService.deleteConversationLocal(conversation.id);
        if (!mounted) return;
        setState(() => _prefs = updated);
        _notifyUnreadCount();
        _showSnack('Đã xóa cuộc trò chuyện');
        break;

      case 'multi_select':
        setState(() {
          _multiSelectMode = true;
          _selectedIds
            ..clear()
            ..add(conversation.id);
        });
        break;
    }
  }

  Future<void> _applyBulkAction(String action) async {
    if (_selectedIds.isEmpty) return;
    final ids = List<String>.from(_selectedIds);

    if (action == 'delete') {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text('Xóa ${ids.length} cuộc trò chuyện?'),
          content: const Text(
            'Các cuộc trò chuyện đã chọn sẽ bị xóa khỏi danh sách của bạn.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Xóa'),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    }

    var latestPrefs = _prefs;
    for (final id in ids) {
      if (action == 'read') {
        await _chatService.markConversationRead(id);
        latestPrefs = await _chatService.getConversationPrefs();
      } else if (action == 'mute') {
        latestPrefs = await _chatService.toggleMuteConversation(id);
      } else if (action == 'hide') {
        latestPrefs =
        await _chatService.setConversationHidden(id, hidden: true);
      } else if (action == 'delete') {
        latestPrefs = await _chatService.deleteConversationLocal(id);
      }
    }

    if (!mounted) return;
    setState(() {
      _prefs = latestPrefs;
      _multiSelectMode = false;
      _selectedIds.clear();
    });
    _notifyUnreadCount();
    _showSnack('Đã cập nhật ${ids.length} cuộc trò chuyện');
  }

  void _showSnack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(text),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final visibleList = _visibleConversations;
    final unreadTotal = _totalUnreadCount;

    return ColoredBox(
      color: const Color(0xFFF8FAFC),
      child: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: RefreshIndicator(
                color: const Color(0xFF2563EB),
                onRefresh: _load,
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 16, 4),
                      sliver: SliverToBoxAdapter(
                        child: _multiSelectMode
                            ? Row(
                          children: [
                            IconButton(
                              onPressed: () {
                                setState(() {
                                  _multiSelectMode = false;
                                  _selectedIds.clear();
                                });
                              },
                              icon: const Icon(Icons.close_rounded),
                            ),
                            Expanded(
                              child: Text(
                                'Đã chọn ${_selectedIds.length}',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                setState(() {
                                  if (_selectedIds.length ==
                                      visibleList.length) {
                                    _selectedIds.clear();
                                  } else {
                                    _selectedIds
                                      ..clear()
                                      ..addAll(
                                        visibleList.map((e) => e.id),
                                      );
                                  }
                                });
                              },
                              child: Text(
                                _selectedIds.length == visibleList.length
                                    ? 'Bỏ chọn'
                                    : 'Chọn tất cả',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        )
                            : Row(
                          children: [
                            const Text(
                              'Tin nhắn',
                              style: TextStyle(
                                fontSize: 27,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF0F172A),
                                letterSpacing: -0.5,
                              ),
                            ),
                            if (unreadTotal > 0) ...[
                              const SizedBox(width: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFDBEAFE),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  '$unreadTotal mới',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF1D4ED8),
                                  ),
                                ),
                              ),
                            ],
                            const Spacer(),
                            Material(
                              color: Colors.white,
                              shape: const CircleBorder(),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: _load,
                                child: Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: const Color(0xFFE2E8F0),
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.refresh_rounded,
                                    size: 20,
                                    color: Color(0xFF334155),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Tìm tên, công việc hoặc nhập SĐT để nhắn tin nhanh',
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 12.5,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: const Color(0xFFE2E8F0),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF0F172A)
                                        .withValues(alpha: 0.04),
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: TextField(
                                controller: _searchController,
                                onChanged: _onSearchQueryChanged,
                                textInputAction: TextInputAction.search,
                                decoration: InputDecoration(
                                  hintText:
                                  'Tìm nhà tuyển dụng, công việc, SĐT...',
                                  hintStyle: TextStyle(
                                    color: Colors.grey.shade400,
                                    fontSize: 13.5,
                                  ),
                                  prefixIcon: const Icon(
                                    Icons.search_rounded,
                                    size: 21,
                                    color: Color(0xFF64748B),
                                  ),
                                  suffixIcon: _searchController.text.isEmpty
                                      ? null
                                      : IconButton(
                                    onPressed: () {
                                      _searchController.clear();
                                      _onSearchQueryChanged('');
                                    },
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                  border: InputBorder.none,
                                  contentPadding: const EdgeInsets.symmetric(
                                    vertical: 13,
                                    horizontal: 14,
                                  ),
                                ),
                              ),
                            ),
                            _PhoneSearchResultBanner(
                              searching: _searchingPhone,
                              openingChat: _openingDirectChat,
                              matchedUser: _phoneMatchedUser,
                              statusMessage: _phoneSearchMessage,
                              onTapUser: _startChatWithPhoneUser,
                            ),
                            const SizedBox(height: 12),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  _FilterPill(
                                    label: 'Tất cả',
                                    selected:
                                    _activeTab == _MessageFilterTab.all,
                                    onTap: () => setState(
                                          () => _activeTab = _MessageFilterTab.all,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  _FilterPill(
                                    label: unreadTotal > 0
                                        ? 'Chưa đọc ($unreadTotal)'
                                        : 'Chưa đọc',
                                    selected:
                                    _activeTab == _MessageFilterTab.unread,
                                    onTap: () => setState(
                                          () =>
                                      _activeTab = _MessageFilterTab.unread,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  _FilterPill(
                                    label: 'Đã ghim',
                                    selected:
                                    _activeTab == _MessageFilterTab.pinned,
                                    onTap: () => setState(
                                          () =>
                                      _activeTab = _MessageFilterTab.pinned,
                                    ),
                                  ),
                                  if (_hiddenCount > 0 ||
                                      _activeTab ==
                                          _MessageFilterTab.hidden) ...[
                                    const SizedBox(width: 8),
                                    _FilterPill(
                                      label: 'Đã ẩn ($_hiddenCount)',
                                      selected: _activeTab ==
                                          _MessageFilterTab.hidden,
                                      onTap: () => setState(
                                            () => _activeTab =
                                            _MessageFilterTab.hidden,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_loading)
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (_error != null)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: OutlinedButton.icon(
                            onPressed: _load,
                            icon: const Icon(Icons.refresh_rounded),
                            label: Text(_error!),
                          ),
                        ),
                      )
                    else if (visibleList.isEmpty)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: _EmptyMessages(
                            isFiltered: _searchController.text.trim().isNotEmpty ||
                                _activeTab != _MessageFilterTab.all,
                            subtitle: _emptySubtitleForState(),
                          ),
                        )
                      else
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
                          sliver: SliverList.separated(
                            itemCount: visibleList.length,
                            separatorBuilder: (_, _) =>
                            const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final conversation = visibleList[index];
                              final itemKey = _itemKeys.putIfAbsent(
                                conversation.id,
                                    () => GlobalKey(),
                              );
                              final unreadCount =
                              _effectiveUnreadCount(conversation);

                              return Container(
                                key: itemKey,
                                child: _ConversationCard(
                                  conversation: conversation,
                                  avatarUrl: _avatarUrlFor(conversation),
                                  unreadCount: unreadCount,
                                  isPinned: _isPinned(conversation.id),
                                  isMuted: _isMuted(conversation.id),
                                  multiSelectMode: _multiSelectMode,
                                  isSelected:
                                  _selectedIds.contains(conversation.id),
                                  onLongPress: () =>
                                      _showConversationContextOverlay(
                                        conversation,
                                      ),
                                  onTap: () async {
                                    if (_multiSelectMode) {
                                      setState(() {
                                        if (!_selectedIds
                                            .remove(conversation.id)) {
                                          _selectedIds.add(conversation.id);
                                        }
                                      });
                                      return;
                                    }

                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => ChatScreen(
                                          conversation: conversation,
                                        ),
                                      ),
                                    );

                                    await _load();
                                  },
                                ),
                              );
                            },
                          ),
                        ),
                  ],
                ),
              ),
            ),
            if (_multiSelectMode)
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: const Border(
                    top: BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 12,
                      offset: const Offset(0, -3),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _BulkActionItem(
                      icon: Icons.mark_chat_read_outlined,
                      label: 'Đã đọc',
                      onTap: () => _applyBulkAction('read'),
                    ),
                    _BulkActionItem(
                      icon: Icons.notifications_off_outlined,
                      label: 'Tắt TB',
                      onTap: () => _applyBulkAction('mute'),
                    ),
                    _BulkActionItem(
                      icon: Icons.visibility_off_outlined,
                      label: 'Ẩn',
                      onTap: () => _applyBulkAction('hide'),
                    ),
                    _BulkActionItem(
                      icon: Icons.delete_outline_rounded,
                      label: 'Xóa',
                      color: const Color(0xFFDC2626),
                      onTap: () => _applyBulkAction('delete'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _emptySubtitleForState() {
    if (_searchController.text.trim().isNotEmpty) {
      return 'Không tìm thấy cuộc trò chuyện nào khớp với từ khóa của bạn.';
    }
    switch (_activeTab) {
      case _MessageFilterTab.unread:
        return 'Bạn đã đọc hết tất cả tin nhắn.';
      case _MessageFilterTab.pinned:
        return 'Nhấn giữ vào một cuộc trò chuyện và chọn Ghim để đưa lên đầu.';
      case _MessageFilterTab.hidden:
        return 'Chưa có cuộc trò chuyện nào bị ẩn.';
      case _MessageFilterTab.all:
        return 'Các cuộc trò chuyện với nhà tuyển dụng sẽ xuất hiện tại đây.';
    }
  }
}

// =======================================================
// PHONE SEARCH RESULT CARD (ZALO-STYLE)
// =======================================================

class _PhoneSearchResultBanner extends StatelessWidget {
  const _PhoneSearchResultBanner({
    required this.searching,
    required this.openingChat,
    required this.matchedUser,
    required this.statusMessage,
    required this.onTapUser,
  });

  final bool searching;
  final bool openingChat;
  final ChatPhoneUser? matchedUser;
  final String? statusMessage;
  final ValueChanged<ChatPhoneUser> onTapUser;

  @override
  Widget build(BuildContext context) {
    if (searching) {
      return Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: const Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 10),
            Text(
              'Đang tìm theo số điện thoại...',
              style: TextStyle(fontSize: 13, color: Color(0xFF475569)),
            ),
          ],
        ),
      );
    }

    if (matchedUser != null) {
      final user = matchedUser!;
      return Container(
        margin: const EdgeInsets.only(top: 10),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFEFF6FF), Color(0xFFF8FAFC)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF93C5FD)),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF2563EB).withValues(alpha: 0.08),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 6,
          ),
          leading: AppAvatar(
            imageUrl: user.avatarUrl,
            name: user.displayName,
            radius: 24,
          ),
          title: Text(
            user.displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: Color(0xFF0F172A),
            ),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '${user.phone} · ${user.roleLabel}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF1D4ED8),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          trailing: FilledButton.icon(
            onPressed: openingChat ? null : () => onTapUser(user),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            icon: openingChat
                ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
                : const Icon(Icons.chat_rounded, size: 16),
            label: const Text(
              'Nhắn tin',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
          onTap: openingChat ? null : () => onTapUser(user),
        ),
      );
    }

    if (statusMessage != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 8, left: 4),
        child: Row(
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 14,
              color: Colors.grey.shade500,
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                statusMessage!,
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }
}

// =======================================================
// ZALO-STYLE FLOATING PREVIEW & ACTION MENU
// =======================================================

class _ZaloContextOverlay extends StatelessWidget {
  const _ZaloContextOverlay({
    required this.conversation,
    required this.avatarUrl,
    required this.anchorTop,
    required this.isUnread,
    required this.isPinned,
    required this.isMuted,
    required this.isHidden,
  });

  final ChatConversation conversation;
  final String? avatarUrl;
  final double anchorTop;
  final bool isUnread;
  final bool isPinned;
  final bool isMuted;
  final bool isHidden;

  String get _previewText {
    final last = conversation.lastMessage;
    if (last == null) return 'Chưa có tin nhắn';
    if (last.recalledAt != null) return 'Tin nhắn đã được thu hồi';
    if (last.messageType == 'TEXT') return last.content ?? 'Tin nhắn';
    if (last.messageType == 'IMAGE') return '📷 Hình ảnh';
    if (last.messageType == 'APPOINTMENT_CARD') return '📅 Thẻ lịch hẹn làm việc';
    if (last.messageType == 'CALL_LOG') {
      return last.content ?? '📞 Cuộc gọi thoại';
    }
    return '📎 Tệp đính kèm';
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final screenHeight = media.size.height;
    const previewHeight = 82.0;
    const menuHeight = 328.0;
    const totalHeight = previewHeight + 10 + menuHeight;

    final minTop = media.padding.top + 16;
    final maxTop = (screenHeight - media.padding.bottom - totalHeight - 16)
        .clamp(minTop, screenHeight);
    final clampedTop = anchorTop.clamp(minTop, maxTop);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.pop(context),
        child: Stack(
          children: [
            Positioned(
              top: clampedTop,
              left: 16,
              right: 16,
              child: GestureDetector(
                onTap: () {},
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      height: previewHeight,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.18),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          AppAvatar(
                            imageUrl: avatarUrl,
                            name: conversation.displayName,
                            radius: 25,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        conversation.displayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF0F172A),
                                        ),
                                      ),
                                    ),
                                    if (conversation.lastMessage != null)
                                      Text(
                                        conversation.lastMessage!.timeText,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: Colors.grey.shade500,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _previewText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: 260,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.2),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _ContextMenuRow(
                            icon: isUnread
                                ? Icons.mark_chat_read_outlined
                                : Icons.mark_chat_unread_outlined,
                            label: isUnread
                                ? 'Đánh dấu đã đọc'
                                : 'Đánh dấu chưa đọc',
                            onTap: () =>
                                Navigator.pop(context, 'toggle_unread'),
                          ),
                          _ContextMenuRow(
                            icon: isPinned
                                ? Icons.push_pin_rounded
                                : Icons.push_pin_outlined,
                            label: isPinned ? 'Bỏ ghim' : 'Ghim',
                            onTap: () => Navigator.pop(context, 'toggle_pin'),
                          ),
                          _ContextMenuRow(
                            icon: isMuted
                                ? Icons.notifications_active_outlined
                                : Icons.notifications_off_outlined,
                            label: isMuted ? 'Bật thông báo' : 'Tắt thông báo',
                            onTap: () => Navigator.pop(context, 'toggle_mute'),
                          ),
                          _ContextMenuRow(
                            icon: isHidden
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            label: isHidden ? 'Bỏ ẩn' : 'Ẩn',
                            onTap: () => Navigator.pop(context, 'toggle_hide'),
                          ),
                          _ContextMenuRow(
                            icon: Icons.delete_outline_rounded,
                            label: 'Xóa',
                            color: const Color(0xFFDC2626),
                            onTap: () => Navigator.pop(context, 'delete'),
                          ),
                          const Divider(height: 8, thickness: 0.7),
                          _ContextMenuRow(
                            icon: Icons.check_circle_outline_rounded,
                            label: 'Chọn nhiều',
                            onTap: () =>
                                Navigator.pop(context, 'multi_select'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContextMenuRow extends StatelessWidget {
  const _ContextMenuRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = const Color(0xFF1E293B),
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 22, color: color),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =======================================================
// CONVERSATION CARD & HELPERS
// =======================================================

class _ConversationCard extends StatelessWidget {
  const _ConversationCard({
    required this.conversation,
    required this.avatarUrl,
    required this.unreadCount,
    required this.isPinned,
    required this.isMuted,
    required this.multiSelectMode,
    required this.isSelected,
    required this.onTap,
    required this.onLongPress,
  });

  final ChatConversation conversation;
  final String? avatarUrl;
  final int unreadCount;
  final bool isPinned;
  final bool isMuted;
  final bool multiSelectMode;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final last = conversation.lastMessage;
    String preview = 'Chưa có tin nhắn';

    if (last != null) {
      if (last.recalledAt != null) {
        preview = 'Tin nhắn đã được thu hồi';
      } else if (last.messageType == 'TEXT') {
        preview = last.content ?? 'Tin nhắn';
      } else if (last.messageType == 'IMAGE') {
        preview = '📷 Hình ảnh';
      } else if (last.messageType == 'APPOINTMENT_CARD') {
        preview = '📅 Thẻ lịch hẹn làm việc';
      } else if (last.messageType == 'CALL_LOG') {
        preview = last.content ?? '📞 Cuộc gọi thoại';
      } else {
        preview = '📎 Tệp đính kèm';
      }
    }

    final isGroup = conversation.type != 'PRIVATE';

    return Material(
      color: isPinned ? const Color(0xFFF0F7FF) : Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFF2563EB)
                  : (isPinned
                  ? const Color(0xFFBFDBFE)
                  : const Color(0xFFF1F5F9)),
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0F172A).withValues(alpha: 0.03),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              if (multiSelectMode) ...[
                Icon(
                  isSelected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: isSelected
                      ? const Color(0xFF2563EB)
                      : Colors.grey.shade400,
                ),
                const SizedBox(width: 10),
              ],
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AppAvatar(
                    imageUrl: avatarUrl,
                    name: conversation.displayName,
                    radius: 26,
                    fallbackIcon: _iconForType(conversation.type),
                  ),
                  if (isGroup)
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        padding: const EdgeInsets.all(3.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2563EB),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                        child: Icon(
                          _iconForType(conversation.type),
                          size: 10,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            conversation.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              color: const Color(0xFF0F172A),
                              fontWeight: unreadCount > 0
                                  ? FontWeight.w800
                                  : FontWeight.w700,
                            ),
                          ),
                        ),
                        if (isMuted) ...[
                          const SizedBox(width: 4),
                          Icon(
                            Icons.notifications_off_rounded,
                            size: 14,
                            color: Colors.grey.shade400,
                          ),
                        ],
                        if (isPinned) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.push_pin_rounded,
                            size: 13.5,
                            color: Color(0xFF2563EB),
                          ),
                        ],
                        if (last != null) ...[
                          const SizedBox(width: 6),
                          Text(
                            last.timeText,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: unreadCount > 0
                                  ? const Color(0xFF2563EB)
                                  : Colors.grey.shade500,
                              fontWeight: unreadCount > 0
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: unreadCount > 0
                            ? const Color(0xFF0F172A)
                            : Colors.grey.shade600,
                        fontWeight: unreadCount > 0
                            ? FontWeight.w600
                            : FontWeight.w400,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        conversation.jobTitle != null &&
                            conversation.jobTitle!.isNotEmpty
                            ? '${conversation.typeText} · ${conversation.jobTitle}'
                            : conversation.typeText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF1D4ED8),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (unreadCount > 0)
                Container(
                  constraints: const BoxConstraints(
                    minWidth: 22,
                    minHeight: 22,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: isMuted
                        ? Colors.grey.shade400
                        : const Color(0xFF2563EB),
                    borderRadius: const BorderRadius.all(Radius.circular(20)),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    unreadCount > 99 ? '99+' : unreadCount.toString(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else
                Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.grey.shade400,
                ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _iconForType(String type) {
    switch (type) {
      case 'APPLICANT_GROUP':
        return Icons.groups_rounded;
      case 'SELECTED_GROUP':
        return Icons.group_work_rounded;
      default:
        return Icons.person_rounded;
    }
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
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
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7.5),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF2563EB) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? const Color(0xFF2563EB)
                : const Color(0xFFE2E8F0),
          ),
          boxShadow: selected
              ? [
            BoxShadow(
              color: const Color(0xFF2563EB).withValues(alpha: 0.22),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ]
              : null,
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

class _BulkActionItem extends StatelessWidget {
  const _BulkActionItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = const Color(0xFF1E293B),
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyMessages extends StatelessWidget {
  const _EmptyMessages({
    this.isFiltered = false,
    this.subtitle = 'Các cuộc trò chuyện với nhà tuyển dụng sẽ xuất hiện tại đây.',
  });

  final bool isFiltered;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isFiltered
                    ? Icons.search_off_rounded
                    : Icons.chat_bubble_outline_rounded,
                size: 38,
                color: const Color(0xFF2563EB),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              isFiltered ? 'Không có kết quả phù hợp' : 'Chưa có tin nhắn',
              style: const TextStyle(
                fontSize: 17.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}