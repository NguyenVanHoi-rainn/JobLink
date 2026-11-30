import 'package:dio/dio.dart';

import '../core/constants/api_constants.dart';
import '../core/network/api_client.dart';

class JobInvitationItem {
  const JobInvitationItem({
    required this.id,
    required this.jobId,
    required this.status,
    required this.jobTitle,
    required this.companyName,
    this.employerAvatarUrl,
    required this.location,
    this.salary,
    this.salaryType,
    this.message,
    this.createdAt,
  });

  final String id;
  final String jobId;
  final String status;
  final String jobTitle;
  final String companyName;
  final String? employerAvatarUrl;
  final String location;
  final double? salary;
  final String? salaryType;
  final String? message;
  final DateTime? createdAt;

  bool get isPending => status == 'PENDING';
  bool get isAccepted => status == 'ACCEPTED';
  bool get isDeclined => status == 'DECLINED';

  String get salaryText {
    if (salary == null) return 'Thỏa thuận';
    final amount = salary!.round().toString();
    final buf = StringBuffer();
    for (var i = 0; i < amount.length; i++) {
      final rem = amount.length - i;
      buf.write(amount[i]);
      if (rem > 1 && rem % 3 == 1) buf.write('.');
    }
    final unit = switch (salaryType) {
      'HOURLY' => '/giờ',
      'DAILY' => '/ngày',
      'SHIFT' => '/ca',
      'MONTHLY' => '/tháng',
      _ => '',
    };
    return '$buf VNĐ$unit';
  }

  factory JobInvitationItem.fromJson(Map<String, dynamic> json) {
    final job = json['job'] is Map
        ? Map<String, dynamic>.from(json['job'] as Map)
        : const <String, dynamic>{};

    final rawEmployer = json['employer'] ?? job['employer'];
    final employer = rawEmployer is Map
        ? Map<String, dynamic>.from(rawEmployer)
        : const <String, dynamic>{};

    return JobInvitationItem(
      id: json['id']?.toString() ?? '',
      jobId: (json['jobId'] ?? job['id'])?.toString() ?? '',
      status: json['status']?.toString() ?? 'PENDING',
      jobTitle: job['title']?.toString() ?? 'Công việc',
      companyName: employer['companyName']?.toString() ??
          employer['contactName']?.toString() ??
          'Nhà tuyển dụng',
      employerAvatarUrl: ApiConstants.resolveUrl(
        employer['avatarUrl']?.toString(),
      ),
      location: job['location']?.toString() ?? '',
      salary: double.tryParse(job['salary']?.toString() ?? ''),
      salaryType: job['salaryType']?.toString(),
      message: json['message']?.toString(),
      createdAt: json['createdAt'] == null
          ? null
          : DateTime.tryParse(json['createdAt'].toString()),
    );
  }
}

class JobInvitationService {
  final Dio _dio = ApiClient.dio;

  Future<List<JobInvitationItem>> getMyInvitations() async {
    final response = await _dio.get('/jobs/invitations/me');
    final raw = response.data;
    final list = raw is List
        ? raw
        : (raw is Map && raw['data'] is List ? raw['data'] as List : const []);

    return list
        .whereType()
        .map(
          (item) => JobInvitationItem.fromJson(Map<String, dynamic>.from(item)),
    )
        .where((item) => item.id.isNotEmpty)
        .toList();
  }

  Future<String?> respondToInvitation({
    required String invitationId,
    required bool accept,
  }) async {
    final response = await _dio.patch(
      '/jobs/invitations/$invitationId/respond',
      data: {'accept': accept},
    );

    final data = response.data;
    if (data is Map) {
      final payload = data['data'] is Map
          ? Map<String, dynamic>.from(data['data'] as Map)
          : Map<String, dynamic>.from(data);
      return payload['applicationId']?.toString();
    }
    return null;
  }
}