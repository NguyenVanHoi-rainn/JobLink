import 'package:dio/dio.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/network/api_client.dart';
import '../models/worker_profile.dart';

class CvAnalysisResult {
  const CvAnalysisResult({
    required this.score,
    required this.summary,
    required this.strengths,
    required this.improvements,
    required this.detectedSkills,
    required this.missingKeywords,
  });

  final int score;
  final String summary;
  final List<String> strengths;
  final List<String> improvements;
  final List<String> detectedSkills;
  final List<String> missingKeywords;

  factory CvAnalysisResult.fromJson(Map<String, dynamic> json) {
    List<String> stringList(dynamic raw) {
      if (raw is List) {
        return raw
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList();
      }
      return const [];
    }

    final rawScore = json['score'];
    final score = rawScore is num
        ? rawScore.round().clamp(0, 100)
        : (int.tryParse(rawScore?.toString() ?? '') ?? 75).clamp(0, 100);

    return CvAnalysisResult(
      score: score,
      summary: json['summary']?.toString().trim().isNotEmpty == true
          ? json['summary'].toString().trim()
          : 'CV đã có thông tin cơ bản, có thể tối ưu thêm từ khóa kỹ năng để tăng tỷ lệ được chọn.',
      strengths: stringList(json['strengths']),
      improvements: stringList(json['improvements']),
      detectedSkills: stringList(json['detectedSkills']),
      missingKeywords: stringList(json['missingKeywords']),
    );
  }
}

class CvAssistantService {
  final Dio _dio = ApiClient.dio;

  String resolveFileUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }

    var baseUrl = _dio.options.baseUrl;
    baseUrl = baseUrl.replaceFirst(RegExp(r'/api/v1/?$'), '');

    final cleanPath = trimmed.startsWith('/') ? trimmed.substring(1) : trimmed;
    return '$baseUrl/$cleanPath';
  }

  /// Tìm đường dẫn CV PDF (dùng cho cả Worker và Employer)
  Future<String?> findCvUrl({
    String? cvId,
    String? fileName,
    String? directUrl,
  }) async {
    if (directUrl != null && directUrl.trim().isNotEmpty) {
      return resolveFileUrl(directUrl);
    }

    try {
      final response = await _dio.get('/workers/me/cvs');
      final raw = response.data;
      final List<dynamic> list = raw is List
          ? raw
          : (raw is Map && raw['data'] is List)
          ? raw['data'] as List
          : (raw is Map && raw['items'] is List)
          ? raw['items'] as List
          : const [];

      for (final item in list.whereType()) {
        final idMatch = cvId != null &&
            cvId.isNotEmpty &&
            item['id']?.toString() == cvId;
        final nameMatch = fileName != null &&
            fileName.isNotEmpty &&
            item['fileName']?.toString() == fileName;

        if (idMatch || nameMatch) {
          final rawPath = (item['fileUrl'] ??
              item['url'] ??
              item['path'] ??
              item['filePath'])
              ?.toString();
          if (rawPath != null && rawPath.trim().isNotEmpty) {
            return resolveFileUrl(rawPath);
          }
        }
      }
    } catch (_) {
      // Fallback sang endpoint tải trực tiếp theo id bên dưới
    }

    if (cvId != null && cvId.trim().isNotEmpty) {
      return resolveFileUrl('/api/v1/workers/me/cvs/${cvId.trim()}/file');
    }

    return null;
  }

  /// Mở xem / tải file CV PDF bằng trình xem PDF hoặc trình duyệt thiết bị
  Future<void> openCv({
    String? cvId,
    String? fileName,
    String? directUrl,
  }) async {
    final resolvedUrl = await findCvUrl(
      cvId: cvId,
      fileName: fileName,
      directUrl: directUrl,
    );

    if (resolvedUrl == null || resolvedUrl.isEmpty) {
      throw Exception('Không tìm thấy đường dẫn file CV.');
    }

    final uri = Uri.tryParse(resolvedUrl);
    if (uri == null) {
      throw Exception('Đường dẫn CV không hợp lệ.');
    }

    final launched = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );

    if (!launched) {
      throw Exception('Không thể mở trình xem PDF trên thiết bị.');
    }
  }

  /// Tạo CV PDF tự động từ thông tin hồ sơ Worker
  Future<void> generateCvFromProfile({
    required WorkerProfile profile,
    required String templateId,
    required String targetRole,
    required String objective,
    required String experienceNote,
    required List<String> skills,
  }) async {
    await _dio.post(
      '/workers/me/cvs/generate',
      data: {
        'templateId': templateId,
        'targetRole': targetRole.trim(),
        'fullName': (profile.fullName ?? '').trim(),
        'email': profile.email.trim(),
        'phone': (profile.phone ?? '').trim(),
        'searchArea': (profile.searchArea ?? '').trim(),
        'objective': objective.trim(),
        'experienceNote': experienceNote.trim(),
        'skills': skills,
        'categories': profile.categories.map((c) => c.name).toList(),
        'availabilities': profile.availabilities
            .map(
              (a) => {
            'dayOfWeek': a.dayOfWeek,
            'startTime': a.startTime,
            'endTime': a.endTime,
          },
        )
            .toList(),
        'preferredMinSalary': profile.preferredMinSalary,
        'preferredSalaryType': profile.preferredSalaryType,
      },
    );
  }

  /// AI phân tích chất lượng CV & trích xuất kỹ năng gợi ý
  Future<CvAnalysisResult> analyzeCv({
    required WorkerCv cv,
    required WorkerProfile profile,
    required List<WorkerOption> allSkills,
  }) async {
    try {
      final response = await _dio.post('/workers/me/cvs/${cv.id}/analyze');
      final data = response.data;
      if (data is Map) {
        final payload = data['data'] is Map
            ? Map<String, dynamic>.from(data['data'] as Map)
            : Map<String, dynamic>.from(data);
        return CvAnalysisResult.fromJson(payload);
      }
    } on DioException catch (e) {
      // Nếu backend chưa bật route /analyze (404/501), tự động phân tích thông minh trên client
      final statusCode = e.response?.statusCode ?? 0;
      if (statusCode != 404 && statusCode != 501) {
        rethrow;
      }
    }

    return _buildSmartLocalAnalysis(
      cv: cv,
      profile: profile,
      allSkills: allSkills,
    );
  }

  CvAnalysisResult _buildSmartLocalAnalysis({
    required WorkerCv cv,
    required WorkerProfile profile,
    required List<WorkerOption> allSkills,
  }) {
    int score = 52;
    final strengths = <String>[];
    final improvements = <String>[];

    if (cv.fileName.toLowerCase().endsWith('.pdf')) {
      score += 8;
      strengths.add('Định dạng PDF chuẩn, tương thích tốt với nhà tuyển dụng.');
    }

    if ((profile.fullName ?? '').trim().isNotEmpty &&
        (profile.phone ?? '').trim().isNotEmpty) {
      score += 10;
      strengths.add('Đầy đủ họ tên và số điện thoại liên hệ trực tiếp.');
    } else {
      improvements.add('Bổ sung đầy đủ họ tên và số điện thoại ở phần đầu CV.');
    }

    if ((profile.bio ?? '').trim().length >= 30) {
      score += 10;
      strengths.add('Có phần giới thiệu mục tiêu nghề nghiệp rõ ràng.');
    } else {
      improvements.add(
        'Viết thêm 2–3 câu mô tả kinh nghiệm thực tế hoặc tinh thần trách nhiệm.',
      );
    }

    if (profile.skills.length >= 3) {
      score += 10;
      strengths.add('Đã liệt kê ${profile.skills.length} kỹ năng chuyên môn.');
    } else {
      improvements.add(
        'Nên bổ sung ít nhất 3–5 kỹ năng liên quan để AI tăng độ khớp việc làm.',
      );
    }

    if (profile.availabilities.isNotEmpty) {
      score += 10;
      strengths.add(
        'Đã khai báo ${profile.availabilities.length} khung lịch rảnh trong tuần.',
      );
    } else {
      improvements.add(
        'Thêm khung giờ rảnh trong tuần để ưu tiên các ca làm phù hợp.',
      );
    }

    // Trích xuất kỹ năng gợi ý từ tên file CV & danh mục quan tâm
    final existingNames =
    profile.skills.map((s) => s.name.toLowerCase()).toSet();
    final sourceText =
    '${cv.fileName} ${profile.bio ?? ''} ${profile.categories.map((c) => c.name).join(' ')}'
        .toLowerCase();

    final detected = <String>[];
    for (final skill in allSkills) {
      final lower = skill.name.toLowerCase();
      if (!existingNames.contains(lower) && sourceText.contains(lower)) {
        detected.add(skill.name);
      }
    }

    // Gợi ý thêm tối đa 3 kỹ năng phổ biến nếu chưa phát hiện đủ
    if (detected.length < 3) {
      for (final skill in allSkills) {
        if (!existingNames.contains(skill.name.toLowerCase()) &&
            !detected.contains(skill.name)) {
          detected.add(skill.name);
          if (detected.length >= 3) break;
        }
      }
    }

    final missingKeywords = profile.categories.isEmpty
        ? ['Giao tiếp khách hàng', 'Đúng giờ', 'Làm việc nhóm']
        : profile.categories.map((c) => c.name).take(3).toList();

    return CvAnalysisResult(
      score: score.clamp(0, 100),
      summary: score >= 80
          ? 'CV và hồ sơ của bạn đạt mức độ hoàn thiện cao, sẵn sàng ứng tuyển các công việc yêu cầu CV.'
          : 'CV đã đạt yêu cầu cơ bản. Bổ sung thêm các gợi ý dưới đây sẽ giúp tăng tỷ lệ nhà tuyển dụng phản hồi.',
      strengths: strengths,
      improvements: improvements,
      detectedSkills: detected,
      missingKeywords: missingKeywords,
    );
  }
}