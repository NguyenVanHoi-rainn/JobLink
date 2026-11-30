import 'dart:async';

import 'package:socket_io_client/socket_io_client.dart' as io;

import '../core/network/api_client.dart';
import '../core/storage/token_storage.dart';
import '../models/chat_message.dart';

class ChatSocketService {
  ChatSocketService();

  ChatSocketService._internal();

  static final ChatSocketService globalInstance = ChatSocketService._internal();

  static String? activeConversationId;

  io.Socket? _socket;
  String? _connectedConversationId;

  final StreamController<Map<String, dynamic>> _callEventsController =
  StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get callEvents =>
      _callEventsController.stream;

  bool get isConnected => _socket?.connected == true;

  String get _socketUrl {
    var baseUrl = ApiClient.dio.options.baseUrl.trim();

    while (baseUrl.endsWith('/')) {
      baseUrl = baseUrl.substring(0, baseUrl.length - 1);
    }

    if (baseUrl.endsWith('/api/v1')) {
      baseUrl = baseUrl.substring(0, baseUrl.length - '/api/v1'.length);
    }

    return '$baseUrl/chat';
  }

  /// Kết nối cấp người dùng (dùng ở WorkerHomeScreen / EmployerHomeScreen)
  Future<void> connectGlobal({
    required void Function(Map<String, dynamic> data) onCallIncoming,
    void Function(Object error)? onError,
  }) async {
    disconnect();

    final token = await TokenStorage.getToken();
    if (token == null || token.isEmpty) {
      return;
    }

    final socket = io.io(
      _socketUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .enableReconnection()
          .setAuth({'token': token})
          .build(),
    );

    _socket = socket;
    _connectedConversationId = null;

    socket.on('connect_error', (error) {
      onError?.call(error is Object ? error : Exception(error.toString()));
    });

    socket.on('error', (error) {
      onError?.call(error is Object ? error : Exception(error.toString()));
    });

    _bindCallListeners(
      socket,
      filterConversationId: null,
      onCallIncoming: onCallIncoming,
    );

    socket.connect();
  }

  Future<void> connect({
    required String conversationId,
    required void Function() onConnected,
    required void Function() onDisconnected,
    required void Function(ChatMessage message) onMessage,
    void Function(ChatMessage message)? onMessageUpdated,
    void Function(String userId, DateTime lastReadAt)? onConversationRead,
    void Function(String userId, bool isTyping)? onTyping,
    void Function(Set<String> onlineUserIds)? onPresenceSnapshot,
    void Function(String userId, bool isOnline)? onPresence,
    void Function(Map<String, dynamic> data)? onCallIncoming,
    void Function(Object error)? onError,
  }) async {
    disconnect();

    final token = await TokenStorage.getToken();

    if (token == null || token.isEmpty) {
      throw Exception('Không tìm thấy access token');
    }

    final socket = io.io(
      _socketUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .enableReconnection()
          .setAuth({'token': token})
          .build(),
    );

    _socket = socket;
    _connectedConversationId = conversationId;
    activeConversationId = conversationId;

    socket.on('connect', (_) {
      socket.emit('joinConversation', {'conversationId': conversationId});
      onConnected();
    });

    socket.on('disconnect', (_) {
      onDisconnected();
    });

    socket.on('connect_error', (error) {
      onError?.call(
        error is Object ? error : Exception(error.toString()),
      );
    });

    socket.on('error', (error) {
      onError?.call(
        error is Object ? error : Exception(error.toString()),
      );
    });

    socket.on('newMessage', (data) {
      try {
        if (data is! Map) return;
        final json = Map<String, dynamic>.from(data);
        final message = ChatMessage.fromJson(json);
        if (message.conversationId != conversationId) return;
        onMessage(message);
      } catch (error) {
        onError?.call(error);
      }
    });

    socket.on('messageUpdated', (data) {
      try {
        if (data is! Map) return;
        final message = ChatMessage.fromJson(
          Map<String, dynamic>.from(data),
        );
        if (message.conversationId == conversationId) {
          onMessageUpdated?.call(message);
        }
      } catch (error) {
        onError?.call(error);
      }
    });

    socket.on('conversationRead', (data) {
      try {
        if (data is! Map) return;
        final json = Map<String, dynamic>.from(data);
        final eventConversationId = json['conversationId']?.toString();
        if (eventConversationId != conversationId) return;

        final userId = json['userId']?.toString();
        final lastReadAt = DateTime.tryParse(
          json['lastReadAt']?.toString() ?? '',
        );

        if (userId == null || userId.isEmpty || lastReadAt == null) return;
        onConversationRead?.call(userId, lastReadAt);
      } catch (error) {
        onError?.call(error);
      }
    });

    socket.on('typing', (data) {
      try {
        if (data is! Map) return;
        final json = Map<String, dynamic>.from(data);
        final eventConversationId = json['conversationId']?.toString();
        if (eventConversationId != conversationId) return;

        final userId = json['userId']?.toString();
        final isTyping = json['isTyping'] == true;
        if (userId == null || userId.isEmpty) return;

        onTyping?.call(userId, isTyping);
      } catch (error) {
        onError?.call(error);
      }
    });

    socket.on('presenceSnapshot', (data) {
      try {
        if (data is! Map) return;
        final json = Map<String, dynamic>.from(data);
        final eventConversationId = json['conversationId']?.toString();
        if (eventConversationId != conversationId) return;

        final rawIds = json['onlineUserIds'];
        final onlineUserIds = <String>{};

        if (rawIds is List) {
          for (final rawId in rawIds) {
            final userId = rawId?.toString();
            if (userId != null && userId.isNotEmpty) {
              onlineUserIds.add(userId);
            }
          }
        }

        onPresenceSnapshot?.call(onlineUserIds);
      } catch (error) {
        onError?.call(error);
      }
    });

    socket.on('presence', (data) {
      try {
        if (data is! Map) return;
        final json = Map<String, dynamic>.from(data);
        final eventConversationId = json['conversationId']?.toString();
        if (eventConversationId != conversationId) return;

        final userId = json['userId']?.toString();
        final isOnline = json['isOnline'] == true;
        if (userId == null || userId.isEmpty) return;

        onPresence?.call(userId, isOnline);
      } catch (error) {
        onError?.call(error);
      }
    });

    _bindCallListeners(
      socket,
      filterConversationId: conversationId,
      onCallIncoming: onCallIncoming,
    );

    socket.connect();
  }

  void _bindCallListeners(
      io.Socket socket, {
        required String? filterConversationId,
        void Function(Map<String, dynamic> data)? onCallIncoming,
      }) {
    socket.on('call:incoming', (data) {
      if (data is! Map) return;
      final json = Map<String, dynamic>.from(data);
      final eventConvId = json['conversationId']?.toString();
      if (filterConversationId == null ||
          eventConvId == null ||
          eventConvId == filterConversationId) {
        onCallIncoming?.call(json);
        _emitCallEvent('incoming', json);
      }
    });

    socket.on('call:ringing', (data) {
      if (data is Map) {
        _emitCallEvent('ringing', Map<String, dynamic>.from(data));
      }
    });

    socket.on('call:accepted', (data) {
      if (data is Map) {
        _emitCallEvent('accepted', Map<String, dynamic>.from(data));
      }
    });

    socket.on('call:rejected', (data) {
      if (data is Map) {
        _emitCallEvent('rejected', Map<String, dynamic>.from(data));
      }
    });

    socket.on('call:ended', (data) {
      if (data is Map) {
        _emitCallEvent('ended', Map<String, dynamic>.from(data));
      }
    });

    socket.on('call:unavailable', (data) {
      if (data is Map) {
        _emitCallEvent('unavailable', Map<String, dynamic>.from(data));
      }
    });
  }

  void _emitCallEvent(String type, Map<String, dynamic> payload) {
    if (!_callEventsController.isClosed) {
      _callEventsController.add({
        ...payload,
        '_eventType': type,
      });
    }
  }

  String inviteVoiceCall({
    required String conversationId,
    required String targetUserId,
    required String callerName,
    String? callerAvatarUrl,
    String? jobTitle,
  }) {
    final callId = 'call_${DateTime.now().millisecondsSinceEpoch}';
    final socket = _socket;
    if (socket != null && socket.connected) {
      socket.emit('call:invite', {
        'callId': callId,
        'conversationId': conversationId,
        'targetUserId': targetUserId,
        'callerName': callerName,
        'callerAvatarUrl': ?callerAvatarUrl,
        'jobTitle': ?jobTitle,
        'callType': 'AUDIO',
      });
    }
    return callId;
  }

  void respondVoiceCall({
    required String callId,
    required String conversationId,
    required String callerId,
    required bool accepted,
    String? reason,
  }) {
    final socket = _socket;
    if (socket == null || !socket.connected) return;
    socket.emit('call:respond', {
      'callId': callId,
      'conversationId': conversationId,
      'callerId': callerId,
      'accepted': accepted,
      'reason': ?reason,
    });
  }

  void endVoiceCall({
    required String callId,
    required String conversationId,
    String? targetUserId,
    int? durationSeconds,
    String? reason,
  }) {
    final socket = _socket;
    if (socket == null || !socket.connected) return;
    socket.emit('call:end', {
      'callId': callId,
      'conversationId': conversationId,
      'targetUserId': ?targetUserId,
      'durationSeconds': ?durationSeconds,
      'reason': ?reason,
    });
  }

  Future<ChatMessage> sendText({
    required String conversationId,
    required String content,
    String? replyToId,
  }) async {
    final socket = _socket;

    if (socket == null || !socket.connected) {
      throw Exception('Socket chưa kết nối');
    }

    final completer = Completer<ChatMessage>();

    final data = <String, dynamic>{
      'conversationId': conversationId,
      'content': content.trim(),
      'messageType': 'TEXT',
      'replyToId': ?replyToId,
    };

    socket.emitWithAck(
      'sendMessage',
      data,
      ack: (response) {
        if (completer.isCompleted) return;

        try {
          dynamic raw = response;
          if (raw is List && raw.isNotEmpty) {
            raw = raw.first;
          }

          if (raw is! Map) {
            throw Exception('Phản hồi Socket không hợp lệ');
          }

          final json = Map<String, dynamic>.from(raw);
          completer.complete(ChatMessage.fromJson(json));
        } catch (error) {
          completer.completeError(error);
        }
      },
    );

    return completer.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () {
        throw Exception('Gửi tin nhắn quá thời gian chờ');
      },
    );
  }

  void setTyping({
    required String conversationId,
    required bool isTyping,
  }) {
    final socket = _socket;
    if (socket == null || !socket.connected) return;

    socket.emit('typing', {
      'conversationId': conversationId,
      'isTyping': isTyping,
    });
  }

  void joinConversation(String conversationId) {
    final socket = _socket;
    if (socket == null || !socket.connected) return;

    socket.emit('joinConversation', {
      'conversationId': conversationId,
    });
  }

  void disconnect() {
    if (_connectedConversationId != null &&
        activeConversationId == _connectedConversationId) {
      activeConversationId = null;
    }
    _connectedConversationId = null;

    final socket = _socket;
    if (socket == null) return;

    socket.off('newMessage');
    socket.off('messageUpdated');
    socket.off('conversationRead');
    socket.off('typing');
    socket.off('presenceSnapshot');
    socket.off('presence');
    socket.off('call:incoming');
    socket.off('call:ringing');
    socket.off('call:accepted');
    socket.off('call:rejected');
    socket.off('call:ended');
    socket.off('call:unavailable');
    socket.off('connect');
    socket.off('disconnect');
    socket.off('connect_error');
    socket.off('error');

    socket.disconnect();
    socket.dispose();

    _socket = null;
  }
}