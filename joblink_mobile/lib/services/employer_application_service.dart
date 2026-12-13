
import 'package:dio/dio.dart';

import '../core/network/api_client.dart';

class EmployerApplicationService {
  final Dio _dio = ApiClient.dio;

  Future<List<Map<String, dynamic>>> getJobApplications(
      String jobId, {
        String? status,
        String? branchId,
        double? minShiftMatch,
        double? maxDistanceKm,
        String? keyword,
        String? sortBy,
      }) async {
    final query = <String, dynamic>{};

    if (status != null && status.isNotEmpty) {
      query['status'] = status;
    }

    if (branchId != null && branchId.isNotEmpty) {
      query['branchId'] = branchId;
    }

    if (minShiftMatch != null) {
      query['minShiftMatch'] = minShiftMatch;
    }

    if (maxDistanceKm != null) {
      query['maxDistanceKm'] = maxDistanceKm;
    }

    if (keyword != null && keyword.trim().isNotEmpty) {
      query['keyword'] = keyword.trim();
    }

    if (sortBy != null && sortBy.isNotEmpty) {
      query['sortBy'] = sortBy;
    }

    final response = await _dio.get(
      '/employers/me/jobs/$jobId/applications',
      queryParameters: query.isEmpty ? null : query,
    );

    return _extractList(response.data);
  }

  Future<Map<String, dynamic>> bulkUpdateApplications({
    required String jobId,
    required List<String> applicationIds,
    required String action,
    String? assignedBranchId,
  }) async {
    final response = await _dio.patch(
      '/employers/me/jobs/$jobId/applications/bulk',
      data: {
        'applicationIds': applicationIds,
        'action': action,
        if (assignedBranchId != null && assignedBranchId.isNotEmpty)
          'assignedBranchId': assignedBranchId,
      },
    );

    return _extractMap(response.data);
  }

  Future<Map<String, dynamic>> markShiftOutcome({
    required String applicationId,
    required String outcome,
  }) async {
    final response = await _dio.patch(
      '/employers/me/applications/$applicationId/outcome',
      data: {'outcome': outcome},
    );

    return _extractMap(response.data);
  }

  Future<Map<String, dynamic>> getApplicationDetail(
      String applicationId,
      ) async {
    final response = await _dio.get(
      '/employers/me/applications/$applicationId',
    );

    return _extractMap(response.data);
  }

  Future<Map<String, dynamic>> updateApplicationStatus({
    required String applicationId,
    required String status,
  }) async {
    final response = await _dio.patch(
      '/employers/me/applications/$applicationId/status',
      data: {'status': status},
    );

    return _extractMap(response.data);
  }

  Future<Map<String, dynamic>> getCandidateMatch(
      String applicationId,
      ) async {
    final response = await _dio.get(
      '/employers/me/applications/$applicationId/match',
    );

    return _extractMap(response.data);
  }

  Future<Map<String, dynamic>> createPrivateChat(
      String targetUserId,
      ) async {
    final response = await _dio.post(
      '/conversations/private',
      data: {'targetUserId': targetUserId},
    );

    return _extractMap(response.data);
  }

  // Tạo Selected Group cho các ứng viên đậu
  Future<Map<String, dynamic>> createSelectedGroup({
    required String jobId,
    required String groupName,
    required List<String> workerUserIds,
  }) async {
    final response = await _dio.post(
      '/employers/me/jobs/$jobId/selected-groups',
      data: {
        'name': groupName,
        'memberUserIds': workerUserIds,
      },
    );

    return _extractMap(response.data);
  }

  Future<void> createWorkAppointment({
    required String applicationId,
    required DateTime appointmentDate,
    required String location,
    String? instruction,
  }) async {
    await _dio.post(
      '/employers/me/applications/$applicationId/appointment',
      data: {
        'appointmentDate': appointmentDate.toUtc().toIso8601String(),
        'location': location,
        if (instruction != null && instruction.trim().isNotEmpty)
          'instruction': instruction.trim(),
      },
    );
  }

  String resolveFileUrl(String fileUrl) {
    var baseUrl = _dio.options.baseUrl;

    baseUrl = baseUrl.replaceFirst(
      RegExp(r'/api/v1/?$'),
      '',
    );

    if (fileUrl.startsWith('http://') ||
        fileUrl.startsWith('https://')) {
      final parsed = Uri.tryParse(fileUrl);
      final baseUri = Uri.tryParse(baseUrl);

      if (parsed != null &&
          baseUri != null &&
          (parsed.host == 'localhost' ||
              parsed.host == '127.0.0.1')) {
        return parsed.replace(
          scheme: baseUri.scheme,
          host: baseUri.host,
          port: baseUri.hasPort ? baseUri.port : null,
        ).toString();
      }

      return fileUrl;
    }

    final cleanPath = fileUrl.startsWith('/')
        ? fileUrl.substring(1)
        : fileUrl;

    return '$baseUrl/$cleanPath';
  }

  List<Map<String, dynamic>> _extractList(dynamic data) {
    if (data is List) {
      return data
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }

    if (data is Map) {
      for (final key in const [
        'items',
        'data',
        'applications',
        'results',
      ]) {
        final value = data[key];

        if (value is List) {
          return value
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
        }
      }
    }

    return [];
  }

  Map<String, dynamic> _extractMap(dynamic data) {
    if (data is! Map) {
      throw StateError('Dữ liệu không hợp lệ');
    }

    final map = Map<String, dynamic>.from(data);
    final nested = map['data'];

    if (nested is Map) {
      return Map<String, dynamic>.from(nested);
    }

    return map;
  }


  Future<Map<String, dynamic>> toggleApplicationStar({
    required String applicationId,
    required bool isStarred,
  }) async {
    final response = await _dio.patch(
      '/employers/me/applications/$applicationId/star',
      data: {'isStarred': isStarred},
    );

    return _extractMap(response.data);
  }
}
