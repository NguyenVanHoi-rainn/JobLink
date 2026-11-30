import 'chat_message.dart';

class ConversationMember {
  final String userId;
  final String memberRole;
  final DateTime? lastReadAt;
  final String displayName;
  final String? role;
  final String? companyName;
  final String? avatarUrl;

  const ConversationMember({
    required this.userId,
    required this.memberRole,
    required this.displayName,
    this.role,
    this.companyName,
    this.avatarUrl,
    this.lastReadAt,
  });

  factory ConversationMember.fromJson(
      Map<String, dynamic> json,
      ) {
    return ConversationMember(
      userId: json['userId']?.toString() ?? '',
      memberRole: json['memberRole']?.toString() ?? 'MEMBER',
      displayName: json['displayName']?.toString() ?? 'Người dùng',
      role: json['role']?.toString(),
      companyName: json['companyName']?.toString(),
      avatarUrl: json['avatarUrl']?.toString(),
      lastReadAt: json['lastReadAt'] == null
          ? null
          : DateTime.tryParse(json['lastReadAt'].toString()),
    );
  }
}

class ChatPhoneUser {
  final String id;
  final String displayName;
  final String phone;
  final String? avatarUrl;
  final String? role;
  final String? companyName;

  const ChatPhoneUser({
    required this.id,
    required this.displayName,
    required this.phone,
    this.avatarUrl,
    this.role,
    this.companyName,
  });

  factory ChatPhoneUser.fromJson(Map<String, dynamic> json) {
    return ChatPhoneUser(
      id: json['id']?.toString() ?? '',
      displayName: json['displayName']?.toString() ?? 'Người dùng',
      phone: json['phone']?.toString() ?? '',
      avatarUrl: json['avatarUrl']?.toString(),
      role: json['role']?.toString(),
      companyName: json['companyName']?.toString(),
    );
  }

  String get roleLabel {
    if (role == 'EMPLOYER') {
      if (companyName != null &&
          companyName!.isNotEmpty &&
          companyName != displayName) {
        return 'Nhà tuyển dụng · $companyName';
      }
      return 'Nhà tuyển dụng';
    }
    if (role == 'WORKER') {
      return 'Người lao động';
    }
    return 'Thành viên JobLink';
  }
}

class ChatConversation {
  final String id;
  final String type;

  final String? name;
  final String? avatarUrl;
  final String? jobId;
  final String? createdBy;

  final DateTime? createdAt;

  final int unreadCount;

  // Backend trả thêm
  final String displayName;
  final String subtitle;
  final String? jobTitle;
  final String? jobLocation;
  final String? defaultAppointmentLocation;

  // Đồng bộ đa thiết bị
  final bool isPinned;
  final bool isMuted;
  final bool isHidden;
  final bool markedUnread;

  final List<ConversationMember> members;
  final ChatMessage? lastMessage;

  const ChatConversation({
    required this.id,
    required this.type,
    this.name,
    this.avatarUrl,
    this.jobId,
    this.createdBy,
    this.createdAt,
    required this.unreadCount,
    required this.displayName,
    required this.subtitle,
    this.jobTitle,
    this.jobLocation,
    this.defaultAppointmentLocation,
    this.isPinned = false,
    this.isMuted = false,
    this.isHidden = false,
    this.markedUnread = false,
    this.members = const [],
    this.lastMessage,
  });

  factory ChatConversation.fromJson(
      Map<String, dynamic> json,
      ) {
    final rawMembers = json['members'];
    final members = <ConversationMember>[];

    if (rawMembers is List) {
      for (final item in rawMembers) {
        if (item is Map) {
          members.add(
            ConversationMember.fromJson(
              Map<String, dynamic>.from(item),
            ),
          );
        }
      }
    }

    ChatMessage? lastMessage;
    final rawLastMessage = json['lastMessage'];

    if (rawLastMessage is Map) {
      lastMessage = ChatMessage.fromJson(
        Map<String, dynamic>.from(rawLastMessage),
      );
    }

    final rawJob = json['job'];
    final jobLocation = json['jobLocation']?.toString() ??
        (rawJob is Map ? rawJob['location']?.toString() : null);

    return ChatConversation(
      id: json['id']?.toString() ?? '',
      type: json['type']?.toString() ?? 'PRIVATE',
      name: json['name']?.toString(),
      avatarUrl: json['avatarUrl']?.toString(),
      jobId: json['jobId']?.toString(),
      createdBy: json['createdBy']?.toString(),
      createdAt: json['createdAt'] == null
          ? null
          : DateTime.tryParse(json['createdAt'].toString()),
      displayName: json['displayName']?.toString() ?? 'Cuộc trò chuyện',
      subtitle: json['subtitle']?.toString() ?? 'Tin nhắn',
      jobTitle: json['jobTitle']?.toString(),
      jobLocation: jobLocation,
      defaultAppointmentLocation:
      json['defaultAppointmentLocation']?.toString(),
      unreadCount: int.tryParse(json['unreadCount']?.toString() ?? '0') ?? 0,
      isPinned: json['isPinned'] == true,
      isMuted: json['isMuted'] == true,
      isHidden: json['isHidden'] == true,
      markedUnread: json['markedUnread'] == true,
      members: members,
      lastMessage: lastMessage,
    );
  }

  ChatConversation copyWith({
    String? id,
    String? type,
    String? name,
    String? avatarUrl,
    String? jobId,
    String? createdBy,
    DateTime? createdAt,
    int? unreadCount,
    String? displayName,
    String? subtitle,
    String? jobTitle,
    String? jobLocation,
    String? defaultAppointmentLocation,
    bool? isPinned,
    bool? isMuted,
    bool? isHidden,
    bool? markedUnread,
    List<ConversationMember>? members,
    ChatMessage? lastMessage,
  }) {
    return ChatConversation(
      id: id ?? this.id,
      type: type ?? this.type,
      name: name ?? this.name,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      jobId: jobId ?? this.jobId,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      unreadCount: unreadCount ?? this.unreadCount,
      displayName: displayName ?? this.displayName,
      subtitle: subtitle ?? this.subtitle,
      jobTitle: jobTitle ?? this.jobTitle,
      jobLocation: jobLocation ?? this.jobLocation,
      defaultAppointmentLocation:
      defaultAppointmentLocation ?? this.defaultAppointmentLocation,
      isPinned: isPinned ?? this.isPinned,
      isMuted: isMuted ?? this.isMuted,
      isHidden: isHidden ?? this.isHidden,
      markedUnread: markedUnread ?? this.markedUnread,
      members: members ?? this.members,
      lastMessage: lastMessage ?? this.lastMessage,
    );
  }

  String get typeText {
    switch (type) {
      case 'PRIVATE':
        return 'Tin nhắn riêng';

      case 'APPLICANT_GROUP':
        return 'Nhóm ứng viên';

      case 'SELECTED_GROUP':
        return 'Nhóm được chọn';

      default:
        return type;
    }
  }
}