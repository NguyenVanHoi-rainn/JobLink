
import 'package:dio/dio.dart';

import '../core/network/api_client.dart';

class EmployerJobService {
  final Dio _dio = ApiClient.dio;

  // GET JOBS

  Future<List<Map<String, dynamic>>> getMyJobs() async {
    final response = await _dio.get('/employers/me/jobs');
    return _extractList(response.data);
  }

  Future<Map<String, dynamic>> getMyJobById(String jobId) async {
    final response = await _dio.get('/employers/me/jobs/$jobId');
    return _extractMap(response.data);
  }

  // META & QUICK AI PARSE

  Future<List<Map<String, dynamic>>> getCategories() async {
    final response = await _dio.get('/employers/me/jobs/meta/categories');
    return _extractList(response.data);
  }

  Future<List<Map<String, dynamic>>> getSkills({
    String? categoryId,
  }) async {
    final response = await _dio.get(
      '/employers/me/jobs/meta/skills',
      queryParameters: (categoryId != null && categoryId.isNotEmpty)
          ? {'categoryId': categoryId}
          : null,
    );
    return _extractList(response.data);
  }

  Future<Map<String, dynamic>> quickParseJob(String prompt) async {
    final response = await _dio.post(
      '/employers/me/jobs/quick-parse',
      data: {'prompt': prompt.trim()},
    );
    return _extractMap(response.data);
  }

  Future<Map<String, dynamic>> duplicateJob(String jobId) async {
    final response = await _dio.post(
      '/employers/me/jobs/$jobId/duplicate',
    );
    return _extractMap(response.data);
  }

  // CREATE JOB

  Future<Map<String, dynamic>> createJob({
    required String title,
    required String description,
    String requirements = '',
    required String categoryId,
    required double salary,
    required String salaryType,
    required String location,
    double? latitude,
    double? longitude,
    required String shiftType,
    required String startTime,
    required String endTime,
    required List<String> workDays,
    required bool cvRequired,
    DateTime? deadline,
    List<String> skillIds = const [],
    int? headcount,
    String? workType,
    bool? flexibleSchedule,
    String? payoutFrequency,
    String? contactPerson,
    String? contactPhone,
    String? experienceLevel,
    String? benefits,
    String? hireMode,
    String? shiftSelectionMode,
    int? minShiftsPerWeek,
    bool? autoCloseWhenFull,
    double? maxRadiusKm,
    double? minReliabilityScore,
    bool? requireReconfirm,
    List<Map<String, dynamic>>? branches,
    List<Map<String, dynamic>>? shifts,
  }) async {
    final data = <String, dynamic>{
      'title': title.trim(),
      'description': description.trim(),
      'requirements':
      requirements.trim().isEmpty ? null : requirements.trim(),
      'categoryId': categoryId,
      'salary': salary,
      'salaryType': salaryType,
      'location': location.trim(),
      'shiftType': shiftType,
      'startTime': startTime,
      'endTime': endTime,
      'workDays': workDays,
      'cvRequired': cvRequired,
      'workType': workType,
      'flexibleSchedule': flexibleSchedule,
      'payoutFrequency': payoutFrequency,
      'contactPerson': contactPerson,
      'contactPhone': contactPhone,
      'experienceLevel': experienceLevel,
      'benefits': benefits,
      'skillIds': skillIds,
    };

    if (headcount != null && headcount >= 1) {
      data['headcount'] = headcount;
    }

    if (latitude != null) data['latitude'] = latitude;
    if (longitude != null) data['longitude'] = longitude;

    if (deadline != null) {
      data['deadline'] = deadline.toUtc().toIso8601String();
    }

    if (hireMode != null) data['hireMode'] = hireMode;

    if (shiftSelectionMode != null) {
      data['shiftSelectionMode'] = shiftSelectionMode;
    }

    if (minShiftsPerWeek != null) {
      data['minShiftsPerWeek'] = minShiftsPerWeek;
    }

    if (autoCloseWhenFull != null) {
      data['autoCloseWhenFull'] = autoCloseWhenFull;
    }

    if (maxRadiusKm != null) data['maxRadiusKm'] = maxRadiusKm;

    if (minReliabilityScore != null) {
      data['minReliabilityScore'] = minReliabilityScore;
    }

    if (requireReconfirm != null) {
      data['requireReconfirm'] = requireReconfirm;
    }

    if (branches != null && branches.isNotEmpty) {
      data['branches'] = branches;
    }

    if (shifts != null && shifts.isNotEmpty) {
      data['shifts'] = shifts;
    }

    final response = await _dio.post(
      '/employers/me/jobs',
      data: data,
    );

    return _extractMap(response.data);
  }

  // UPDATE JOB

  Future<Map<String, dynamic>> updateJob({
    required String jobId,
    String? title,
    String? description,
    String? requirements,
    String? categoryId,
    double? salary,
    String? salaryType,
    String? location,
    double? latitude,
    double? longitude,
    String? shiftType,
    String? startTime,
    String? endTime,
    List<String>? workDays,
    bool? cvRequired,
    DateTime? deadline,
    List<String>? skillIds,
    bool clearDeadline = false,
    String? workType,
    bool? flexibleSchedule,
    String? payoutFrequency,
    String? contactPerson,
    String? contactPhone,
    String? experienceLevel,
    String? benefits,
    int? headcount,
    String? hireMode,
    String? shiftSelectionMode,
    int? minShiftsPerWeek,
    bool? autoCloseWhenFull,
    double? maxRadiusKm,
    double? minReliabilityScore,
    bool? requireReconfirm,
    List<Map<String, dynamic>>? branches,
    List<Map<String, dynamic>>? shifts,
  }) async {
    final data = <String, dynamic>{};

    if (title != null) data['title'] = title.trim();
    if (description != null) data['description'] = description.trim();

    if (requirements != null) {
      data['requirements'] =
      requirements.trim().isEmpty ? null : requirements.trim();
    }

    if (categoryId != null) data['categoryId'] = categoryId;
    if (salary != null) data['salary'] = salary;
    if (salaryType != null) data['salaryType'] = salaryType;
    if (location != null) data['location'] = location.trim();
    if (latitude != null) data['latitude'] = latitude;
    if (longitude != null) data['longitude'] = longitude;
    if (shiftType != null) data['shiftType'] = shiftType;
    if (startTime != null) data['startTime'] = startTime;
    if (endTime != null) data['endTime'] = endTime;
    if (workDays != null) data['workDays'] = workDays;
    if (cvRequired != null) data['cvRequired'] = cvRequired;

    if (clearDeadline) {
      data['deadline'] = null;
    } else if (deadline != null) {
      data['deadline'] = deadline.toUtc().toIso8601String();
    }

    if (skillIds != null) data['skillIds'] = skillIds;
    if (workType != null) data['workType'] = workType;
    if (flexibleSchedule != null) {
      data['flexibleSchedule'] = flexibleSchedule;
    }

    if (payoutFrequency != null) {
      data['payoutFrequency'] = payoutFrequency;
    }

    if (contactPerson != null) data['contactPerson'] = contactPerson;
    if (contactPhone != null) data['contactPhone'] = contactPhone;
    if (experienceLevel != null) data['experienceLevel'] = experienceLevel;
    if (benefits != null) data['benefits'] = benefits;
    if (headcount != null) data['headcount'] = headcount;
    if (hireMode != null) data['hireMode'] = hireMode;

    if (shiftSelectionMode != null) {
      data['shiftSelectionMode'] = shiftSelectionMode;
    }

    if (minShiftsPerWeek != null) {
      data['minShiftsPerWeek'] = minShiftsPerWeek;
    }

    if (autoCloseWhenFull != null) {
      data['autoCloseWhenFull'] = autoCloseWhenFull;
    }

    if (maxRadiusKm != null) data['maxRadiusKm'] = maxRadiusKm;

    if (minReliabilityScore != null) {
      data['minReliabilityScore'] = minReliabilityScore;
    }

    if (requireReconfirm != null) {
      data['requireReconfirm'] = requireReconfirm;
    }

    if (branches != null) data['branches'] = branches;
    if (shifts != null) data['shifts'] = shifts;

    final response = await _dio.patch(
      '/employers/me/jobs/$jobId',
      data: data,
    );

    return _extractMap(response.data);
  }

  // PUBLISH / CLOSE / REPUBLISH

  Future<Map<String, dynamic>> publishJob(String jobId) async {
    final response = await _dio.patch(
      '/employers/me/jobs/$jobId/publish',
    );
    return _extractMap(response.data);
  }

  Future<Map<String, dynamic>> closeJob(String jobId) async {
    final response = await _dio.patch(
      '/employers/me/jobs/$jobId/close',
    );
    return _extractMap(response.data);
  }

  Future<Map<String, dynamic>> republishJob(String jobId) async {
    final response = await _dio.patch(
      '/employers/me/jobs/$jobId/republish',
    );
    return _extractMap(response.data);
  }

  // NEARBY TALENTS & DIRECT INVITE

  Future<Map<String, dynamic>> getNearbyTalents({
    required String jobId,
    double? maxDistanceKm,
    double? minReliability,
    bool onlyMatchingSchedule = false,
    int page = 1,
    int limit = 20,
  }) async {
    final response = await _dio.get(
      '/employers/me/jobs/$jobId/nearby-talents',
      queryParameters: {
        'maxDistanceKm': ?maxDistanceKm,
        'minReliability': ?minReliability,
        if (onlyMatchingSchedule) 'onlyMatchingSchedule': 'true',
        'page': page,
        'limit': limit,
      },
    );

    return _extractMap(response.data);
  }

  Future<Map<String, dynamic>> inviteWorker({
    required String jobId,
    required String workerId,
    String? message,
  }) async {
    final trimmed = message?.trim();

    final response = await _dio.post(
      '/employers/me/jobs/$jobId/invite',
      data: {
        'workerId': workerId,
        if (trimmed != null && trimmed.isNotEmpty)
          'message': trimmed,
      },
    );

    return _extractMap(response.data);
  }

  // APPLICATIONS

  Future<List<Map<String, dynamic>>> getJobApplications(
      String jobId,
      ) async {
    final response = await _dio.get(
      '/employers/me/jobs/$jobId/applications',
    );

    return _extractList(response.data);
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

  String resolveFileUrl(String fileUrl) {
    if (fileUrl.startsWith('http://') ||
        fileUrl.startsWith('https://')) {
      return fileUrl;
    }

    var baseUrl = _dio.options.baseUrl;

    baseUrl = baseUrl.replaceFirst(
      RegExp(r'/api/v1/?$'),
      '',
    );

    final cleanPath = fileUrl.startsWith('/')
        ? fileUrl.substring(1)
        : fileUrl;

    return '$baseUrl/$cleanPath';
  }

  // RESPONSE HELPERS

  List<Map<String, dynamic>> _extractList(dynamic data) {
    List<Map<String, dynamic>> convertList(dynamic value) {
      if (value is! List) return [];

      return value
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }

    if (data is List) {
      return convertList(data);
    }

    if (data is Map) {
      for (final key in const [
        'items',
        'data',
        'jobs',
        'results',
      ]) {
        final value = data[key];

        if (value is List) {
          return convertList(value);
        }

        if (value is Map) {
          for (final nestedKey in const [
            'items',
            'jobs',
            'results',
          ]) {
            final nested = value[nestedKey];

            if (nested is List) {
              return convertList(nested);
            }
          }
        }
      }
    }

    return [];
  }

  Map<String, dynamic> _extractMap(dynamic data) {
    if (data is! Map) {
      throw StateError('Dữ liệu backend không hợp lệ');
    }

    final map = Map<String, dynamic>.from(data);
    final nested = map['data'];

    if (nested is Map) {
      return Map<String, dynamic>.from(nested);
    }

    return map;
  }
}
