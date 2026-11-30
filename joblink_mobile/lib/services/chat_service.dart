import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/network/api_client.dart';
import '../models/chat_conversation.dart';
import '../models/chat_message.dart';

class ConversationLocalPrefs {
  final Set<String> pinnedIds;
  final Set<String> mutedIds;
  final Set<String> hiddenIds;
  final Set<String> deletedIds;
  final Set<String> forcedUnreadIds;

  const ConversationLocalPrefs({
    this.pinnedIds = const {},
    this.mutedIds = const {},
    this.hiddenIds = const {},
    this.deletedIds = const {},
    this.forcedUnreadIds = const {},
  });

  factory ConversationLocalPrefs.fromJson(Map<String, dynamic> json) {
    Set<String> readSet(String key) {
      final raw = json[key];
      if (raw is List) {
        return raw.map((e) => e.toString()).toSet();
      }
      return <String>{};
    }

    return ConversationLocalPrefs(
      pinnedIds: readSet('pinnedIds'),
      mutedIds: readSet('mutedIds'),
      hiddenIds: readSet('hiddenIds'),
      deletedIds: readSet('deletedIds'),
      forcedUnreadIds: readSet('forcedUnreadIds'),
    );
  }

  Map<String, dynamic> toJson() => {
    'pinnedIds': pinnedIds.toList(),
    'mutedIds': mutedIds.toList(),
    'hiddenIds': hiddenIds.toList(),
    'deletedIds': deletedIds.toList(),
    'forcedUnreadIds': forcedUnreadIds.toList(),
  };

  ConversationLocalPrefs copyWith({
    Set<String>? pinnedIds,
    Set<String>? mutedIds,
    Set<String>? hiddenIds,
    Set<String>? deletedIds,
    Set<String>? forcedUnreadIds,
  }) {
    return ConversationLocalPrefs(
      pinnedIds: pinnedIds ?? this.pinnedIds,
      mutedIds: mutedIds ?? this.mutedIds,
      hiddenIds: hiddenIds ?? this.hiddenIds,
      deletedIds: deletedIds ?? this.deletedIds,
      forcedUnreadIds: forcedUnreadIds ?? this.forcedUnreadIds,
    );
  }
}

class ChatService {
  final Dio _dio = ApiClient.dio;

  static const String _prefsStorageKey = 'joblink_chat_prefs_v2';
  static ConversationLocalPrefs? _cachedPrefs;

  Future<ConversationLocalPrefs> getConversationPrefs() async {
    if (_cachedPrefs != null) return _cachedPrefs!;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsStorageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          _cachedPrefs = ConversationLocalPrefs.fromJson(decoded);
          return _cachedPrefs!;
        }
      }
    } catch (_) {}
    _cachedPrefs = const ConversationLocalPrefs();
    return _cachedPrefs!;
  }

  Future<void> _saveConversationPrefs(ConversationLocalPrefs nextPrefs) async {
    _cachedPrefs = nextPrefs;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsStorageKey, jsonEncode(nextPrefs.toJson()));
    } catch (_) {}
  }

  Future<void> _syncPrefsFromServerList(
      List<ChatConversation> conversations,
      ) async {
    final current = await getConversationPrefs();
    final serverIds = conversations.map((c) => c.id).toSet();

    // Nếu hội thoại từng xóa nhưng có tin nhắn mới nên server trả lại -> gỡ khỏi deletedIds
    final nextDeleted = Set<String>.from(current.deletedIds)
      ..removeAll(serverIds);

    final nextPinned = <String>{};
    final nextMuted = <String>{};
    final nextHidden = <String>{};
    final nextForcedUnread = <String>{};

    for (final c in conversations) {
      if (c.isPinned) nextPinned.add(c.id);
      if (c.isMuted) nextMuted.add(c.id);
      if (c.isHidden) nextHidden.add(c.id);
      if (c.markedUnread) nextForcedUnread.add(c.id);
    }

    await _saveConversationPrefs(
      ConversationLocalPrefs(
        pinnedIds: nextPinned,
        mutedIds: nextMuted,
        hiddenIds: nextHidden,
        deletedIds: nextDeleted,
        forcedUnreadIds: nextForcedUnread,
      ),
    );
  }

  Future<void> updateConversationSettings(
      String conversationId, {
        bool? isPinned,
        bool? isMuted,
        bool? isHidden,
        bool? markedUnread,
        bool? deleted,
      }) async {
    await _dio.patch(
      '/conversations/$conversationId/settings',
      data: {
        'isPinned': ?isPinned,
        'isMuted': ?isMuted,
        'isHidden': ?isHidden,
        'markedUnread': ?markedUnread,
        'deleted': ?deleted,
      },
    );
  }

  Future<ConversationLocalPrefs> togglePinConversation(String id) async {
    final current = await getConversationPrefs();
    final next = Set<String>.from(current.pinnedIds);
    final willPin = !next.contains(id);
    if (willPin) {
      next.add(id);
    } else {
      next.remove(id);
    }
    final updated = current.copyWith(pinnedIds: next);
    await _saveConversationPrefs(updated);

    try {
      await updateConversationSettings(id, isPinned: willPin);
    } catch (_) {}

    return updated;
  }

  Future<ConversationLocalPrefs> toggleMuteConversation(String id) async {
    final current = await getConversationPrefs();
    final next = Set<String>.from(current.mutedIds);
    final willMute = !next.contains(id);
    if (willMute) {
      next.add(id);
    } else {
      next.remove(id);
    }
    final updated = current.copyWith(mutedIds: next);
    await _saveConversationPrefs(updated);

    try {
      await updateConversationSettings(id, isMuted: willMute);
    } catch (_) {}

    return updated;
  }

  Future<ConversationLocalPrefs> setConversationHidden(
      String id, {
        required bool hidden,
      }) async {
    final current = await getConversationPrefs();
    final nextHidden = Set<String>.from(current.hiddenIds);
    final nextPinned = Set<String>.from(current.pinnedIds);
    if (hidden) {
      nextHidden.add(id);
      nextPinned.remove(id);
    } else {
      nextHidden.remove(id);
    }
    final updated = current.copyWith(
      hiddenIds: nextHidden,
      pinnedIds: nextPinned,
    );
    await _saveConversationPrefs(updated);

    try {
      await updateConversationSettings(id, isHidden: hidden);
    } catch (_) {}

    return updated;
  }

  Future<ConversationLocalPrefs> setConversationForcedUnread(
      String id, {
        required bool unread,
      }) async {
    final current = await getConversationPrefs();
    final next = Set<String>.from(current.forcedUnreadIds);
    if (unread) {
      next.add(id);
    } else {
      next.remove(id);
    }
    final updated = current.copyWith(forcedUnreadIds: next);
    await _saveConversationPrefs(updated);

    try {
      await updateConversationSettings(id, markedUnread: unread);
    } catch (_) {}

    return updated;
  }

  Future<ConversationLocalPrefs> deleteConversationLocal(String id) async {
    final current = await getConversationPrefs();
    final nextDeleted = Set<String>.from(current.deletedIds)..add(id);
    final nextPinned = Set<String>.from(current.pinnedIds)..remove(id);
    final nextHidden = Set<String>.from(current.hiddenIds)..remove(id);
    final updated = current.copyWith(
      deletedIds: nextDeleted,
      pinnedIds: nextPinned,
      hiddenIds: nextHidden,
    );
    await _saveConversationPrefs(updated);

    try {
      await updateConversationSettings(id, deleted: true);
    } catch (_) {}

    return updated;
  }

  Future<void> reportConversation({
    required String conversationId,
    required String reason,
    String? description,
  }) async {
    await _dio.post(
      '/conversations/$conversationId/report',
      data: {
        'reason': reason.trim(),
        if (description != null && description.trim().isNotEmpty)
          'description': description.trim(),
      },
    );
  }

  Future<ChatPhoneUser?> searchUserByPhone(String rawPhone) async {
    var phone = rawPhone.replaceAll(RegExp(r'[\s.\-()]'), '');
    if (phone.startsWith('+84')) {
      phone = '0${phone.substring(3)}';
    } else if (phone.startsWith('84') && phone.length >= 10) {
      phone = '0${phone.substring(2)}';
    }

    try {
      final response = await _dio.get(
        '/conversations/users/by-phone',
        queryParameters: {'phone': phone},
      );

      final data = response.data;
      if (data is Map && data['id'] != null) {
        return ChatPhoneUser.fromJson(Map<String, dynamic>.from(data));
      }
      return null;
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        return null;
      }
      rethrow;
    }
  }

  Future<ChatConversation> openDirectConversation(String targetUserId) async {
    final response = await _dio.post(
      '/conversations/direct',
      data: {'targetUserId': targetUserId},
    );

    return ChatConversation.fromJson(
      Map<String, dynamic>.from(response.data),
    );
  }

  Future<ChatConversation> getConversationDetails(
      String conversationId,
      ) async {
    final response = await _dio.get('/conversations/$conversationId');
    return ChatConversation.fromJson(
      Map<String, dynamic>.from(response.data),
    );
  }

  Future<ChatConversation> createApplicationConversation(
      String applicationId,
      ) async {
    final response = await _dio.post(
      '/conversations/application/$applicationId',
    );

    return ChatConversation.fromJson(
      Map<String, dynamic>.from(response.data),
    );
  }

  Future<List<ChatConversation>> getConversations() async {
    final response = await _dio.get('/conversations');
    final data = response.data;
    if (data is! List) return [];

    final list = data
        .whereType()
        .map(
          (item) => ChatConversation.fromJson(
        Map<String, dynamic>.from(item),
      ),
    )
        .where((item) => item.id.isNotEmpty)
        .toList();

    await _syncPrefsFromServerList(list);
    return list;
  }

  Future<List<ChatMessage>> getMessages(String conversationId) async {
    final response = await _dio.get(
      '/conversations/$conversationId/messages',
      queryParameters: {'page': 1, 'limit': 50},
    );

    final data = response.data;
    if (data is! Map) return [];

    final items = data['items'];
    if (items is! List) return [];

    return items
        .whereType()
        .map(
          (item) => ChatMessage.fromJson(
        Map<String, dynamic>.from(item),
      ),
    )
        .toList();
  }

  Future<ChatMessage> sendText({
    required String conversationId,
    required String content,
    String? replyToId,
  }) async {
    final response = await _dio.post(
      '/conversations/$conversationId/messages',
      data: {
        'content': content.trim(),
        'replyToId': ?replyToId,
      },
    );

    return ChatMessage.fromJson(
      Map<String, dynamic>.from(response.data),
    );
  }

  Future<ChatMessage> sendCallLog({
    required String conversationId,
    required String content,
  }) async {
    final response = await _dio.post(
      '/conversations/$conversationId/messages',
      data: {
        'messageType': 'CALL_LOG',
        'content': content.trim(),
      },
    );

    return ChatMessage.fromJson(
      Map<String, dynamic>.from(response.data),
    );
  }

  Future<ChatMessage> editMessage({
    required String conversationId,
    required String messageId,
    required String content,
  }) async {
    final response = await _dio.patch(
      '/conversations/$conversationId/messages/$messageId',
      data: {'content': content},
    );

    return ChatMessage.fromJson(
      Map<String, dynamic>.from(response.data),
    );
  }

  Future<ChatMessage> recallMessage({
    required String conversationId,
    required String messageId,
  }) async {
    final response = await _dio.delete(
      '/conversations/$conversationId/messages/$messageId',
    );

    return ChatMessage.fromJson(
      Map<String, dynamic>.from(response.data),
    );
  }

  Future<ChatMessage> toggleReaction({
    required String conversationId,
    required String messageId,
    required String emoji,
  }) async {
    final response = await _dio.put(
      '/conversations/$conversationId/messages/$messageId/reaction',
      data: {'emoji': emoji},
    );

    return ChatMessage.fromJson(
      Map<String, dynamic>.from(response.data),
    );
  }

  Future<String> getCurrentUserId() async {
    final response = await _dio.get('/auth/me');
    final data = Map<String, dynamic>.from(response.data);
    return (data['sub'] ?? data['id'])?.toString() ?? '';
  }

  Future<void> markConversationRead(String conversationId) async {
    final current = await getConversationPrefs();
    if (current.forcedUnreadIds.contains(conversationId)) {
      final next = Set<String>.from(current.forcedUnreadIds)
        ..remove(conversationId);
      await _saveConversationPrefs(current.copyWith(forcedUnreadIds: next));
    }
    await _dio.patch('/conversations/$conversationId/read');
  }

  Future<ChatMessage> uploadFile({
    required String conversationId,
    required String filePath,
    required String fileName,
  }) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(
        filePath,
        filename: fileName,
      ),
    });

    final response = await _dio.post(
      '/conversations/$conversationId/files',
      data: formData,
      options: Options(contentType: 'multipart/form-data'),
    );

    return ChatMessage.fromJson(
      Map<String, dynamic>.from(response.data),
    );
  }

  String resolveFileUrl(String fileUrl) {
    if (fileUrl.startsWith('http://') || fileUrl.startsWith('https://')) {
      return fileUrl;
    }

    var baseUrl = _dio.options.baseUrl;
    baseUrl = baseUrl.replaceFirst(RegExp(r'/api/v1/?$'), '');
    final cleanPath =
    fileUrl.startsWith('/') ? fileUrl.substring(1) : fileUrl;
    return '$baseUrl/$cleanPath';
  }

  Future<int> getTotalUnreadCount() async {
    final conversations = await getConversations();
    final prefs = await getConversationPrefs();

    return conversations
        .where((c) => !prefs.deletedIds.contains(c.id))
        .fold<int>(0, (total, c) {
      final count = c.unreadCount > 0
          ? c.unreadCount
          : (prefs.forcedUnreadIds.contains(c.id) ? 1 : 0);
      return total + count;
    });
  }

  Future<ChatMessage> sendAppointmentCard({
    required String conversationId,
    required DateTime appointmentDate,
    required String location,
    String? instruction,
    String? content,
  }) async {
    final trimmedInstruction = instruction?.trim();
    final trimmedContent = content?.trim();

    final response = await _dio.post(
      '/conversations/$conversationId/messages',
      data: {
        'messageType': 'APPOINTMENT_CARD',
        'appointmentDate': appointmentDate.toUtc().toIso8601String(),
        'location': location.trim(),
        if (trimmedInstruction != null && trimmedInstruction.isNotEmpty)
          'instruction': trimmedInstruction,
        if (trimmedContent != null && trimmedContent.isNotEmpty)
          'content': trimmedContent,
      },
    );

    return ChatMessage.fromJson(
      Map<String, dynamic>.from(response.data),
    );
  }

  Future<ChatMessage?> respondToAppointment({
    required String conversationId,
    required String appointmentId,
    required String status,
  }) async {
    final response = await _dio.patch(
      '/conversations/$conversationId/appointments/$appointmentId/respond',
      data: {'status': status},
    );

    final data = response.data;
    if (data is Map && data['message'] is Map) {
      return ChatMessage.fromJson(
        Map<String, dynamic>.from(data['message'] as Map),
      );
    }
    return null;
  }

  Future<String> uploadGroupAvatar({
    required String groupId,
    required String filePath,
  }) async {
    final fileName = filePath.split(RegExp(r'[/\\]')).last;

    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(
        filePath,
        filename: fileName,
      ),
    });

    final response = await _dio.post(
      '/chat/conversations/$groupId/avatar',
      data: formData,
      options: Options(contentType: 'multipart/form-data'),
    );

    final data = response.data;
    if (data is Map) {
      final avatarUrl = data['avatarUrl'] ??
          data['url'] ??
          (data['data'] is Map ? data['data']['avatarUrl'] : null);
      if (avatarUrl != null && avatarUrl.toString().isNotEmpty) {
        return avatarUrl.toString();
      }
    }

    throw Exception('Phản hồi từ máy chủ không chứa đường dẫn ảnh đại diện.');
  }
}