import 'package:dio/dio.dart';

import '../core/network/api_client.dart';
import '../models/work_appointment.dart';

class WorkAppointmentService {
  final Dio _dio = ApiClient.dio;

  Future<List<WorkAppointment>> getMyAppointments() async {
    final response = await _dio.get('/workers/me/appointments');
    final raw = response.data;

    final List<dynamic> list;
    if (raw is List) {
      list = raw;
    } else if (raw is Map && raw['data'] is List) {
      list = raw['data'] as List;
    } else if (raw is Map && raw['items'] is List) {
      list = raw['items'] as List;
    } else {
      throw FormatException('Dữ liệu lịch làm việc không hợp lệ: ${raw.runtimeType}');
    }

    final results = <WorkAppointment>[];
    for (final item in list.whereType()) {
      try {
        final parsed = WorkAppointment.fromJson(Map<String, dynamic>.from(item));
        if (parsed.id.isNotEmpty) {
          results.add(parsed);
        }
      } catch (_) {
      }
    }
    return results;
  }

  Future<void> confirm(String appointmentId, {bool ignoreConflict = false}) async {
    await _dio.patch(
      '/workers/me/appointments/$appointmentId/confirm',
      data: {'ignoreScheduleConflict': ignoreConflict},
    );
  }

  Future<void> decline(String appointmentId) async {
    await _dio.patch('/workers/me/appointments/$appointmentId/decline');
  }
}