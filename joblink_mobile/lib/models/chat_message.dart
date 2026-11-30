import 'work_appointment.dart';

class ChatMessageReaction {
  final String userId;
  final String emoji;

  const ChatMessageReaction({
    required this.userId,
    required this.emoji,
  });

  factory ChatMessageReaction.fromJson(
      Map<String, dynamic> json,
      ) {
    return ChatMessageReaction(
      userId: json['userId']?.toString() ?? '',
      emoji: json['emoji']?.toString() ?? '',
    );
  }
}

class ChatMessage {
  final String id;
  final String conversationId;
  final String senderId;

  final String? content;
  final String messageType;
  final String? fileUrl;
  final String? replyToId;
  final String? appointmentId;
  final WorkAppointment? appointment;
  final Map<String, dynamic>? metadata;

  final DateTime? sentAt;
  final DateTime? editedAt;
  final DateTime? recalledAt;
  final List<ChatMessageReaction> reactions;

  final String senderName;
  final String? senderRole;
  final String? senderCompanyName;
  final String? senderAvatarUrl;

  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    this.content,
    required this.messageType,
    this.fileUrl,
    this.replyToId,
    this.appointmentId,
    this.appointment,
    this.metadata,
    this.sentAt,
    this.editedAt,
    this.recalledAt,
    this.reactions = const [],
    required this.senderName,
    this.senderRole,
    this.senderCompanyName,
    this.senderAvatarUrl,
  });

  bool get isAppointmentCard => messageType == 'APPOINTMENT_CARD';

  factory ChatMessage.fromJson(
      Map<String, dynamic> json,
      ) {
    final rawSender = json['sender'];
    final rawReactions = json['reactions'];
    final reactions = rawReactions is List
        ? rawReactions
        .whereType()
        .map(
          (item) => ChatMessageReaction.fromJson(
        Map<String, dynamic>.from(item),
      ),
    )
        .toList()
        : <ChatMessageReaction>[];

    String senderName = 'Người dùng';
    String? senderRole;
    String? senderCompanyName;
    String? senderAvatarUrl;

    if (rawSender is Map) {
      senderName = rawSender['displayName']?.toString() ?? 'Người dùng';
      senderRole = rawSender['role']?.toString();
      senderCompanyName = rawSender['companyName']?.toString();
      senderAvatarUrl = rawSender['avatarUrl']?.toString();
    }

    final rawMetadata = json['metadata'] is Map
        ? Map<String, dynamic>.from(json['metadata'] as Map)
        : null;
    final appointmentId = json['appointmentId']?.toString();

    WorkAppointment? appointment;
    if (json['appointment'] is Map) {
      final merged = <String, dynamic>{
        ...?rawMetadata,
        ...Map<String, dynamic>.from(json['appointment'] as Map),
      };
      appointment = WorkAppointment.fromJson(merged);
    } else if (rawMetadata != null &&
        (rawMetadata['appointmentId'] != null || appointmentId != null)) {
      final merged = <String, dynamic>{
        ...rawMetadata,
        'id': (rawMetadata['appointmentId'] ?? appointmentId).toString(),
      };
      appointment = WorkAppointment.fromJson(merged);
    }

    return ChatMessage(
      id: json['id']?.toString() ?? '',
      conversationId: json['conversationId']?.toString() ?? '',
      senderId: json['senderId']?.toString() ?? '',
      content: json['content']?.toString(),
      messageType: json['messageType']?.toString() ?? 'TEXT',
      fileUrl: json['fileUrl']?.toString(),
      replyToId: json['replyToId']?.toString(),
      appointmentId: appointmentId,
      appointment: appointment,
      metadata: rawMetadata,
      sentAt: json['sentAt'] == null
          ? null
          : DateTime.tryParse(json['sentAt'].toString()),
      editedAt: json['editedAt'] == null
          ? null
          : DateTime.tryParse(json['editedAt'].toString()),
      recalledAt: json['recalledAt'] == null
          ? null
          : DateTime.tryParse(json['recalledAt'].toString()),
      reactions: reactions,
      senderName: senderName,
      senderRole: senderRole,
      senderCompanyName: senderCompanyName,
      senderAvatarUrl: senderAvatarUrl,
    );
  }

  String get timeText {
    if (sentAt == null) {
      return '';
    }

    final time = sentAt!.toLocal();

    return '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}';
  }
}