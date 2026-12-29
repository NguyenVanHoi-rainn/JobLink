import 'package:dio/dio.dart';

import '../../core/network/api_client.dart';
import '../../models/employer_directory.dart';

class EmployerDirectoryService {
  final Dio _dio = ApiClient.dio;

  Future<EmployerListResult> getEmployers({
    String? keyword,
    String? employerType,
    bool? verifiedOnly,
    double? minRating,
    String sort = 'rating',
    int page = 1,
    int limit = 20,
  }) async {
    final query = <String, dynamic>{
      'page': page,
      'limit': limit,
      'sort': sort,
    };

    final cleanKeyword = keyword?.trim();
    if (cleanKeyword != null && cleanKeyword.isNotEmpty) {
      query['q'] = cleanKeyword;
    }

    if (employerType != null && employerType.isNotEmpty) {
      query['employerType'] = employerType;
    }

    if (verifiedOnly == true) {
      query['verifiedOnly'] = 'true';
    }

    if (minRating != null && minRating > 0) {
      query['minRating'] = minRating;
    }

    final response = await _dio.get('/employers', queryParameters: query);
    final raw = response.data;

    Map<String, dynamic> container = {};
    if (raw is Map) {
      container = Map<String, dynamic>.from(raw);
      if (container['data'] is Map) {
        container = Map<String, dynamic>.from(container['data'] as Map);
      }
    }

    final rawList = _extractList(raw);
    final items = rawList
        .whereType()
        .map((e) => EmployerSummary.fromJson(Map<String, dynamic>.from(e)))
        .where((e) => e.id.isNotEmpty)
        .toList();

    final meta = container['pagination'] is Map
        ? Map<String, dynamic>.from(container['pagination'] as Map)
        : container['meta'] is Map
        ? Map<String, dynamic>.from(container['meta'] as Map)
        : container;

    final parsedPage = _toInt(meta['page']) ?? page;
    final parsedLimit = _toInt(meta['limit']) ?? limit;
    final total = _toInt(meta['total']) ?? items.length;
    final totalPages = _toInt(meta['totalPages']) ??
        (total == 0 ? 0 : (total / parsedLimit).ceil());

    return EmployerListResult(
      items: items,
      page: parsedPage,
      limit: parsedLimit,
      total: total,
      totalPages: totalPages,
    );
  }

  Future<EmployerDetail> getEmployerDetail(String employerId) async {
    final response = await _dio.get('/employers/$employerId');
    final raw = response.data;

    Map<String, dynamic> map = {};
    if (raw is Map) {
      map = Map<String, dynamic>.from(raw);
      if (map['data'] is Map) {
        map = Map<String, dynamic>.from(map['data'] as Map);
      }
    }

    return EmployerDetail.fromJson(map);
  }

  Future<void> submitReview({
    required String employerId,
    required int rating,
    String? comment,
    String? jobId,
  }) async {
    final payload = <String, dynamic>{
      'rating': rating,
    };

    final cleanComment = comment?.trim();
    if (cleanComment != null && cleanComment.isNotEmpty) {
      payload['comment'] = cleanComment;
    }

    if (jobId != null && jobId.isNotEmpty) {
      payload['jobId'] = jobId;
    }

    await _dio.post('/employers/$employerId/reviews', data: payload);
  }

  List<dynamic> _extractList(dynamic raw) {
    if (raw is List) return raw;
    if (raw is Map) {
      for (final key in ['items', 'data', 'employers', 'results']) {
        final val = raw[key];
        if (val is List) return val;
        if (val is Map) {
          for (final nested in ['items', 'data', 'employers']) {
            if (val[nested] is List) return val[nested] as List;
          }
        }
      }
    }
    return const [];
  }

  int? _toInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }
}