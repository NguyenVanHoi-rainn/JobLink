import 'package:dio/dio.dart';

import '../core/network/api_client.dart';

class EmployerProfileService {
  final Dio _dio = ApiClient.dio;

  // =====================================================
  // GET PROFILE
  // =====================================================

  Future<Map<String, dynamic>> getProfile() async {
    final response = await _dio.get('/employers/me');

    return _extractMap(response.data);
  }

  // =====================================================
  // UPDATE
  // =====================================================

  Future<Map<String, dynamic>> updateProfile({
    String? employerType,
    String? companyName,
    String? contactName,
    String? phone,
    String? address,
    String? description,
    String? taxCode,
    String? industry,
    String? companySize,
    String? website,
    String? logoUrl,
  }) async {
    final data = <String, dynamic>{};
    if (employerType != null) data['employerType'] = employerType;
    if (companyName != null) data['companyName'] = companyName.trim();
    if (contactName != null) data['contactName'] = contactName.trim();
    if (phone != null) data['phone'] = phone.trim();
    if (address != null) data['address'] = address.trim();
    if (description != null) data['description'] = description.trim();
    if (taxCode != null) data['taxCode'] = taxCode.trim();
    if (industry != null) data['industry'] = industry.trim();
    if (companySize != null) data['companySize'] = companySize.trim();
    if (website != null) data['website'] = website.trim();
    if (logoUrl != null) data['logoUrl'] = logoUrl.trim();

    final response = await _dio.patch('/employers/me', data: data);

    return _extractMap(response.data);
  }

  // =====================================================
  // SUBMIT VERIFICATION
  // =====================================================

  Future<Map<String, dynamic>> lookupTaxCode(String taxCode) async {
    final response = await _dio.post(
      '/employers/me/verification/tax-lookup',
      data: {'taxCode': taxCode.trim()},
    );

    return _extractMap(response.data);
  }

  Future<void> requestPhoneOtp() async {
    await _dio.post('/employers/me/verification/phone-otp');
  }

  Future<Map<String, dynamic>> verifyPhoneOtp(String code) async {
    final response = await _dio.post(
      '/employers/me/verification/phone-otp/verify',
      data: {'code': code.trim()},
    );
    return _extractMap(response.data);
  }

  Future<Map<String, dynamic>> startIdentitySession() async {
    final response = await _dio.post(
      '/employers/me/verification/identity-session',
    );
    return _extractMap(response.data);
  }

  Future<Map<String, dynamic>> refreshIdentitySession() async {
    final response = await _dio.post(
      '/employers/me/verification/identity-session/refresh',
    );
    return _extractMap(response.data);
  }

  Future<List<int>> downloadBusinessLicense() async {
    final response = await _dio.get<List<int>>(
      '/employers/me/verification/file',
      options: Options(responseType: ResponseType.bytes),
    );
    final bytes = response.data;
    if (bytes == null || bytes.isEmpty) {
      throw StateError('Tệp giấy phép kinh doanh không có dữ liệu.');
    }
    return bytes;
  }

  Future<Map<String, dynamic>> submitVerification({
    required String taxCode,
    required String filePath,
    required String fileName,
  }) async {
    final response = await _dio.post(
      '/employers/me/verification',
      data: FormData.fromMap({
        'taxCode': taxCode.trim(),
        'businessLicense': await MultipartFile.fromFile(
          filePath,
          filename: fileName,
        ),
      }),
    );

    return _extractMap(response.data);
  }

  Future<Map<String, dynamic>> uploadAvatar(String path, String fileName) async {
    if (path.isEmpty) {
      throw StateError('Không đọc được file ảnh đã chọn');
    }

    final response = await _dio.patch(
      '/employers/me/avatar',
      data: FormData.fromMap({
        'file': await MultipartFile.fromFile(path, filename: fileName),
      }),
    );

    return _extractMap(response.data);
  }

  // =====================================================
  // HELPER
  // =====================================================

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
