import 'dart:async';

import 'package:flutter/material.dart';

import '../services/chat_service.dart';
import '../services/chat_socket_service.dart';
import 'app_avatar.dart';

/// Bọc widget này quanh WorkerHomeScreen và EmployerHomeScreen
/// để nhận cuộc gọi đến ở bất kỳ tab hay màn hình con nào.
class IncomingCallListener extends StatefulWidget {
  const IncomingCallListener({super.key, required this.child});

  final Widget child;

  @override
  State<IncomingCallListener> createState() => _IncomingCallListenerState();
}

class _IncomingCallListenerState extends State<IncomingCallListener> {
  final ChatService _chatService = ChatService();
  String _currentUserId = '';

  @override
  void initState() {
    super.initState();
    _initGlobalCallSocket();
  }

  Future<void> _initGlobalCallSocket() async {
    try {
      _currentUserId = await _chatService.getCurrentUserId();
    } catch (_) {}

    if (!mounted) return;

    try {
      await ChatSocketService.globalInstance.connectGlobal(
        onCallIncoming: _handleGlobalIncomingCall,
        onError: (err) => debugPrint('Global call socket error: $err'),
      );
    } catch (e) {
      debugPrint('Không thể khởi tạo socket nhận cuộc gọi: $e');
    }
  }

  Future<void> _handleGlobalIncomingCall(Map<String, dynamic> data) async {
    if (!mounted) return;

    final callId = data['callId']?.toString() ?? '';
    final conversationId = data['conversationId']?.toString() ?? '';
    final callerId =
        data['callerId']?.toString() ?? data['fromUserId']?.toString() ?? '';

    if (callId.isEmpty ||
        conversationId.isEmpty ||
        callerId.isEmpty ||
        callerId == _currentUserId) {
      return;
    }

    // Nếu người dùng đang mở đúng ChatScreen của cuộc trò chuyện này,
    // ChatScreen sẽ trực tiếp xử lý để tránh mở trùng 2 màn hình.
    if (ChatSocketService.activeConversationId == conversationId) {
      return;
    }

    // Đang bận cuộc gọi khác -> tự động từ chối với lý do busy
    if (VoiceCallScreen.isOpen) {
      ChatSocketService.globalInstance.respondVoiceCall(
        callId: callId,
        conversationId: conversationId,
        callerId: callerId,
        accepted: false,
        reason: 'busy',
      );
      return;
    }

    final callerName =
        data['callerName']?.toString() ?? 'Người dùng JobLink';
    final callerAvatarUrl = data['callerAvatarUrl']?.toString();
    final jobTitle = data['jobTitle']?.toString();

    await Navigator.of(context, rootNavigator: true).push<VoiceCallOutcome>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => VoiceCallScreen(
          socketService: ChatSocketService.globalInstance,
          callId: callId,
          conversationId: conversationId,
          peerUserId: callerId,
          peerName: callerName,
          peerAvatarUrl: callerAvatarUrl,
          jobTitle: jobTitle,
          isIncoming: true,
        ),
      ),
    );
  }

  @override
  void dispose() {
    ChatSocketService.globalInstance.disconnect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}

// ========================================
// MÀN HÌNH CUỘC GỌI THOẠI DÙNG CHUNG
// ========================================

class VoiceCallOutcome {
  const VoiceCallOutcome({
    required this.logText,
    required this.shouldLog,
  });

  final String logText;
  final bool shouldLog;
}

class VoiceCallScreen extends StatefulWidget {
  const VoiceCallScreen({
    super.key,
    required this.socketService,
    required this.callId,
    required this.conversationId,
    required this.peerUserId,
    required this.peerName,
    required this.isIncoming,
    this.peerAvatarUrl,
    this.jobTitle,
  });

  static bool isOpen = false;

  final ChatSocketService socketService;
  final String callId;
  final String conversationId;
  final String peerUserId;
  final String peerName;
  final String? peerAvatarUrl;
  final String? jobTitle;
  final bool isIncoming;

  @override
  State<VoiceCallScreen> createState() => _VoiceCallScreenState();
}

class _VoiceCallScreenState extends State<VoiceCallScreen> {
  StreamSubscription<Map<String, dynamic>>? _callSub;
  Timer? _durationTimer;
  Timer? _noAnswerTimer;

  bool _connected = false;
  bool _closing = false;
  bool _micMuted = false;
  bool _speakerOn = false;
  int _seconds = 0;
  late String _statusLabel;

  @override
  void initState() {
    super.initState();
    VoiceCallScreen.isOpen = true;
    _statusLabel =
    widget.isIncoming ? 'Cuộc gọi thoại đến...' : 'Đang kết nối...';

    _callSub = widget.socketService.callEvents.listen(_onCallSignal);

    if (!widget.isIncoming) {
      _noAnswerTimer = Timer(const Duration(seconds: 35), () {
        if (!mounted || _connected || _closing) return;
        widget.socketService.endVoiceCall(
          callId: widget.callId,
          conversationId: widget.conversationId,
          targetUserId: widget.peerUserId,
          durationSeconds: 0,
          reason: 'no_answer',
        );
        _finishScreen(
          statusText: 'Không có phản hồi',
          logText: '📞 Cuộc gọi nhỡ',
          shouldLog: true,
        );
      });
    }
  }

  void _onCallSignal(Map<String, dynamic> event) {
    if (!mounted || _closing) return;
    final eventCallId = event['callId']?.toString();
    if (eventCallId != null &&
        eventCallId.isNotEmpty &&
        eventCallId != widget.callId) {
      return;
    }

    final type = event['_eventType']?.toString();
    switch (type) {
      case 'ringing':
        if (!_connected) {
          setState(() => _statusLabel = 'Đang đổ chuông...');
        }
        break;

      case 'accepted':
        _noAnswerTimer?.cancel();
        if (!_connected) {
          setState(() => _connected = true);
          _startDurationTimer();
        }
        break;

      case 'rejected':
        _noAnswerTimer?.cancel();
        _finishScreen(
          statusText: 'Người nhận đã từ chối',
          logText: '📞 Cuộc gọi bị từ chối',
          shouldLog: !widget.isIncoming,
        );
        break;

      case 'unavailable':
        _noAnswerTimer?.cancel();
        _finishScreen(
          statusText: 'Người dùng hiện không trực tuyến',
          logText: '📞 Cuộc gọi nhỡ (không trực tuyến)',
          shouldLog: !widget.isIncoming,
        );
        break;

      case 'ended':
        _noAnswerTimer?.cancel();
        final summary = _connected
            ? '📞 Cuộc gọi thoại · $_formattedDuration'
            : '📞 Cuộc gọi nhỡ';
        _finishScreen(
          statusText: 'Cuộc gọi đã kết thúc',
          logText: summary,
          shouldLog: !widget.isIncoming,
        );
        break;
    }
  }

  void _startDurationTimer() {
    _durationTimer?.cancel();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _seconds++);
    });
  }

  void _acceptIncomingCall() {
    if (_closing || _connected) return;
    widget.socketService.respondVoiceCall(
      callId: widget.callId,
      conversationId: widget.conversationId,
      callerId: widget.peerUserId,
      accepted: true,
    );
    setState(() => _connected = true);
    _startDurationTimer();
  }

  void _declineIncomingCall() {
    if (_closing) return;
    widget.socketService.respondVoiceCall(
      callId: widget.callId,
      conversationId: widget.conversationId,
      callerId: widget.peerUserId,
      accepted: false,
      reason: 'declined',
    );
    _closing = true;
    Navigator.pop(
      context,
      const VoiceCallOutcome(
        logText: '📞 Cuộc gọi bị từ chối',
        shouldLog: false,
      ),
    );
  }

  void _hangUp() {
    if (_closing) return;
    _noAnswerTimer?.cancel();
    widget.socketService.endVoiceCall(
      callId: widget.callId,
      conversationId: widget.conversationId,
      targetUserId: widget.peerUserId,
      durationSeconds: _connected ? _seconds : 0,
      reason: _connected ? 'completed' : 'cancelled',
    );
    _closing = true;
    final logText = _connected
        ? '📞 Cuộc gọi thoại · $_formattedDuration'
        : '📞 Cuộc gọi nhỡ';
    Navigator.pop(
      context,
      VoiceCallOutcome(
        logText: logText,
        shouldLog: !widget.isIncoming,
      ),
    );
  }

  void _finishScreen({
    required String statusText,
    required String logText,
    required bool shouldLog,
  }) {
    if (_closing) return;
    _closing = true;
    _durationTimer?.cancel();
    setState(() {
      _connected = false;
      _statusLabel = statusText;
    });
    Future.delayed(const Duration(milliseconds: 1100), () {
      if (!mounted) return;
      Navigator.pop(
        context,
        VoiceCallOutcome(logText: logText, shouldLog: shouldLog),
      );
    });
  }

  @override
  void dispose() {
    VoiceCallScreen.isOpen = false;
    _callSub?.cancel();
    _durationTimer?.cancel();
    _noAnswerTimer?.cancel();
    super.dispose();
  }

  String get _formattedDuration {
    final m = (_seconds ~/ 60).toString().padLeft(2, '0');
    final s = (_seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final showIncomingActions = widget.isIncoming && !_connected && !_closing;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF0F172A),
              Color(0xFF1E3A8A),
              Color(0xFF0F172A),
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed:
                      showIncomingActions ? _declineIncomingCall : _hangUp,
                      icon: const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.lock_rounded,
                                color: Colors.white70,
                                size: 14,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'Cuộc gọi thoại JobLink',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.28),
                    width: 2,
                  ),
                ),
                child: AppAvatar(
                  imageUrl: widget.peerAvatarUrl,
                  name: widget.peerName,
                  radius: 54,
                ),
              ),
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  widget.peerName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (widget.jobTitle != null && widget.jobTitle!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    widget.jobTitle!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFF93C5FD),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Text(
                _connected ? _formattedDuration : _statusLabel,
                style: TextStyle(
                  color: _connected
                      ? const Color(0xFF4ADE80)
                      : Colors.white70,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 34),
                child: showIncomingActions
                    ? Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          onTap: _declineIncomingCall,
                          customBorder: const CircleBorder(),
                          child: Container(
                            width: 66,
                            height: 66,
                            decoration: const BoxDecoration(
                              color: Color(0xFFEF4444),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.call_end_rounded,
                              color: Colors.white,
                              size: 30,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Từ chối',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          onTap: _acceptIncomingCall,
                          customBorder: const CircleBorder(),
                          child: Container(
                            width: 66,
                            height: 66,
                            decoration: const BoxDecoration(
                              color: Color(0xFF22C55E),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.call_rounded,
                              color: Colors.white,
                              size: 30,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Nghe máy',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ],
                )
                    : Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _CallControlButton(
                      icon: _micMuted
                          ? Icons.mic_off_rounded
                          : Icons.mic_rounded,
                      label: _micMuted ? 'Bật mic' : 'Tắt mic',
                      active: _micMuted,
                      onTap: () => setState(() => _micMuted = !_micMuted),
                    ),
                    _CallControlButton(
                      icon: _speakerOn
                          ? Icons.volume_up_rounded
                          : Icons.volume_down_rounded,
                      label: 'Loa ngoài',
                      active: _speakerOn,
                      onTap: () =>
                          setState(() => _speakerOn = !_speakerOn),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          onTap: _hangUp,
                          customBorder: const CircleBorder(),
                          child: Container(
                            width: 64,
                            height: 64,
                            decoration: const BoxDecoration(
                              color: Color(0xFFEF4444),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.call_end_rounded,
                              color: Colors.white,
                              size: 30,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Kết thúc',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CallControlButton extends StatelessWidget {
  const _CallControlButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: active
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              color: active ? const Color(0xFF0F172A) : Colors.white,
              size: 26,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 12),
        ),
      ],
    );
  }
}