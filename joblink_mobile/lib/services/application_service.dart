import 'package:dio/dio.dart';

import '../core/network/api_client.dart';
import '../models/application.dart';

class ApplicationService {
  final Dio _dio = ApiClient.dio;

  Future<List<JobApplication>> getMyApplications() async {
    final response = await _dio.get('/applications/me');
    final list = _extractList(response.data);

    return list
        .whereType()
        .map(
          (item) => JobApplication.fromJson(Map<String, dynamic>.from(item)),
    )
        .where((application) => application.id.isNotEmpty)
        .toList();
  }

  Future<Map<String, dynamic>> getMyApplicationById(
      String applicationId,
      ) async {
    final response = await _dio.get('/applications/me/$applicationId');
    return _extractMap(response.data);
  }

  Future<Map<String, dynamic>> quickApplyJob(
      String jobId, {
        String? note,
      }) async {
    final response = await _dio.post(
      '/jobs/$jobId/quick-apply',
      data: {
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    return _extractMap(response.data);
  }

  Future<Map<String, dynamic>> withdrawApplication(String applicationId) async {
    final response = await _dio.patch(
      '/applications/me/$applicationId/withdraw',
    );
    return _extractMap(response.data);
  }

  Future<Map<String, dynamic>> reconfirmApplication(
      String applicationId,
      ) async {
    final response = await _dio.patch(
      '/applications/me/$applicationId/reconfirm',
    );
    return _extractMap(response.data);
  }

  Future<Map<String, dynamic>> claimWaitlistOffer(
      String applicationId,
      ) async {
    final response = await _dio.post(
      '/applications/me/$applicationId/claim-waitlist',
    );
    return _extractMap(response.data);
  }

  Future<Map<String, dynamic>> confirmArrivalCheckIn(
      String applicationId, {
        required double lat,
        required double lng,
      }) async {
    final response = await _dio.post(
      '/applications/me/$applicationId/arrival-checkin',
      data: {
        'lat': lat,
        'lng': lng,
      },
    );
    return _extractMap(response.data);
  }

  String resolveFileUrl(String fileUrl) {
    if (fileUrl.startsWith('http://') || fileUrl.startsWith('https://')) {
      return fileUrl;
    }
    var baseUrl = _dio.options.baseUrl;
    baseUrl = baseUrl.replaceFirst(RegExp(r'/api/v1/?$'), '');
    final cleanPath = fileUrl.startsWith('/') ? fileUrl.substring(1) : fileUrl;
    return '$baseUrl/$cleanPath';
  }

  Map<String, dynamic> _extractMap(dynamic data) {
    if (data is Map) {
      final map = Map<String, dynamic>.from(data);
      if (map['data'] is Map) {
        return Map<String, dynamic>.from(map['data']);
      }
      return map;
    }
    throw StateError('Dữ liệu phản hồi không hợp lệ');
  }

  List<dynamic> _extractList(dynamic data) {
    if (data is List) {
      return data;
    }

    if (data is Map) {
      for (final key in ['items', 'data', 'applications', 'results']) {
        final value = data[key];

        if (value is List) {
          return value;
        }

        if (value is Map) {
          for (final nestedKey in [
            'items',
            'applications',
            'data',
            'results',
          ]) {
            final nested = value[nestedKey];
            if (nested is List) {
              return nested;
            }
          }
        }
      }
    }

    return [];
  }

  Future<List<Map<String, dynamic>>> getJobApplications(String jobId) async {
    final response = await _dio.get('/jobs/$jobId/applications');
    final list = _extractList(response.data);
    return list
        .whereType()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<Map<String, dynamic>> toggleApplicationStar(
      String applicationId,
      bool isStarred,
      ) async {
    final response = await _dio.patch(
      '/applications/$applicationId/star',
      data: {'isStarred': isStarred},
    );
    return _extractMap(response.data);
  }

}