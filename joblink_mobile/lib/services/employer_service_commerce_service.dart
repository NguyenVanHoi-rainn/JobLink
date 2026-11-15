import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';

import '../core/network/api_client.dart';

class EmployerServiceCommerceService {
  final Dio _dio = ApiClient.dio;

  Future<Map<String, dynamic>> getPackages() async {
    final response = await _dio.get('/employers/me/service-packages');
    return _extractMap(response.data);
  }

  Future<Map<String, dynamic>> getCommerceStatus() async {
    final response = await _dio.get('/employers/me/service-commerce/status');
    return _extractMap(response.data);
  }

  Future<List<Map<String, dynamic>>> getOrders() async {
    final response = await _dio.get('/employers/me/service-orders');
    return _extractList(response.data);
  }

  Future<List<Map<String, dynamic>>> getTransactions() async {
    final response = await _dio.get('/employers/me/service-transactions');
    return _extractList(response.data);
  }

  Future<List<Map<String, dynamic>>> getEntitlements() async {
    final response = await _dio.get('/employers/me/service-entitlements');
    return _extractList(response.data);
  }

  Future<Map<String, dynamic>> createOrder({
    required String packageId,
    required String idempotencyKey,
  }) async {
    final response = await _dio.post(
      '/employers/me/service-orders',
      data: {'packageId': packageId, 'idempotencyKey': idempotencyKey},
    );
    return _extractMap(response.data);
  }

  Future<Map<String, dynamic>> startCheckout({
    required String orderId,
    required String idempotencyKey,
  }) async {
    final response = await _dio.post(
      '/employers/me/service-orders/$orderId/checkout',
      data: {'idempotencyKey': idempotencyKey},
    );
    return _extractMap(response.data);
  }

  Future<void> cancelOrder({
    required String orderId,
    required String reason,
  }) async {
    await _dio.patch(
      '/employers/me/service-orders/$orderId/cancel',
      data: {'reason': reason},
    );
  }

  List<Map<String, dynamic>> _extractList(dynamic data) {
    if (data is List) {
      return data
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }

    if (data is Map) {
      final map = Map<String, dynamic>.from(data);
      final nested = map['items'] ?? map['data'];
      if (nested is List) {
        return nested
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      }
      if (nested is Map) {
        final nestedMap = Map<String, dynamic>.from(nested);
        final items = nestedMap['items'];
        if (items is List) {
          return items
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
      throw const FormatException('Dữ liệu dịch vụ không hợp lệ');
    }
    final map = Map<String, dynamic>.from(data);
    final nested = map['data'];
    if (nested is Map) {
      return Map<String, dynamic>.from(nested);
    }
    return map;
  }

  static String createIdempotencyKey() {
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final random = Random.secure();
    final entropy = base64Url
        .encode(List<int>.generate(12, (_) => random.nextInt(256)))
        .replaceAll('=', '');
    return 'mobile-$timestamp-$entropy';
  }

  static String createPaymentIdempotencyKey() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}
