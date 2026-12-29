import 'package:dio/dio.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../core/constants/api_constants.dart';
import '../core/network/api_client.dart';
import '../core/storage/token_storage.dart';
import '../models/auth_user.dart';
import 'push_notification_service.dart';

class GoogleLoginResult {
  final AuthUser? user;
  final bool needsRegistration;
  final String? idToken;
  final String? email;
  final String? name;
  final String? avatarUrl;

  const GoogleLoginResult({
    this.user,
    required this.needsRegistration,
    this.idToken,
    this.email,
    this.name,
    this.avatarUrl,
  });
}

class PhoneOtpSendResult {
  final String message;
  final int expiresInSeconds;
  final int resendAfterSeconds;
  final bool isNewUser;
  final String? devOtp;

  const PhoneOtpSendResult({
    required this.message,
    required this.expiresInSeconds,
    required this.resendAfterSeconds,
    required this.isNewUser,
    this.devOtp,
  });
}

class ForgotPasswordSendResult {
  final String message;
  final int expiresInSeconds;
  final int resendAfterSeconds;
  final String? devOtp;

  const ForgotPasswordSendResult({
    required this.message,
    required this.expiresInSeconds,
    required this.resendAfterSeconds,
    this.devOtp,
  });
}

class VerifyResetOtpResult {
  final String message;
  final String resetToken;
  final int expiresInSeconds;

  const VerifyResetOtpResult({
    required this.message,
    required this.resetToken,
    required this.expiresInSeconds,
  });
}

class AuthService {
  final Dio _dio = ApiClient.dio;

  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: const ['email', 'profile'],
    serverClientId: ApiConstants.googleWebClientId,
  );

  Future<AuthUser> login({
    required String email,
    required String password,
  }) async {
    final response = await _dio.post(
      '/auth/login',
      data: {
        'email': email.trim(),
        'password': password,
      },
    );

    return _finalizeSession(Map<String, dynamic>.from(response.data));
  }

  /// Trả về `null` nếu người dùng đóng cửa sổ chọn tài khoản Google.
  Future<GoogleLoginResult?> loginWithGoogle({
    String? role,
    String? employerType,
    String? phone,
    String? existingIdToken,
  }) async {
    String? idToken = existingIdToken;

    if (idToken == null || idToken.isEmpty) {
      // Sign out trước để người dùng có thể đổi tài khoản Worker / Employer dễ dàng
      try {
        await _googleSignIn.signOut();
      } catch (_) {}

      final account = await _googleSignIn.signIn();
      if (account == null) {
        return null;
      }

      final auth = await account.authentication;
      idToken = auth.idToken;

      if (idToken == null || idToken.isEmpty) {
        throw Exception(
          'Không lấy được Google idToken. Kiểm tra lại googleWebClientId (serverClientId) và SHA-1 Android.',
        );
      }
    }

    final response = await _dio.post(
      '/auth/google',
      data: {
        'idToken': idToken,
        'role': ?role,
        if (role == 'EMPLOYER') 'employerType': ?employerType,
        if (role == 'EMPLOYER' && phone != null && phone.trim().isNotEmpty)
          'phone': phone.trim(),
      },
    );

    final data = Map<String, dynamic>.from(response.data);

    if (data['needsRegistration'] == true) {
      final profile = data['profile'] is Map
          ? Map<String, dynamic>.from(data['profile'] as Map)
          : <String, dynamic>{};

      return GoogleLoginResult(
        needsRegistration: true,
        idToken: idToken,
        email: profile['email']?.toString(),
        name: profile['name']?.toString(),
        avatarUrl: profile['avatarUrl']?.toString(),
      );
    }

    final user = await _finalizeSession(data);
    return GoogleLoginResult(
      needsRegistration: false,
      user: user,
    );
  }

  Future<PhoneOtpSendResult> sendPhoneOtp({
    required String phone,
  }) async {
    final response = await _dio.post(
      '/auth/phone/send-otp',
      data: {'phone': phone.trim()},
    );

    final data = Map<String, dynamic>.from(response.data);

    return PhoneOtpSendResult(
      message: data['message']?.toString() ?? 'Đã gửi mã OTP',
      expiresInSeconds: (data['expiresInSeconds'] as num?)?.toInt() ?? 300,
      resendAfterSeconds: (data['resendAfterSeconds'] as num?)?.toInt() ?? 60,
      isNewUser: data['isNewUser'] == true,
      devOtp: data['devOtp']?.toString(),
    );
  }

  Future<AuthUser> verifyPhoneOtp({
    required String phone,
    required String otp,
    String? fullName,
  }) async {
    final response = await _dio.post(
      '/auth/phone/verify-otp',
      data: {
        'phone': phone.trim(),
        'otp': otp.trim(),
        if (fullName != null && fullName.trim().isNotEmpty)
          'fullName': fullName.trim(),
      },
    );

    return _finalizeSession(Map<String, dynamic>.from(response.data));
  }

  Future<void> register({
    required String email,
    required String password,
    required String role,
    required String name,
    String? phone,
    String employerType = 'COMPANY',
  }) async {
    await _dio.post(
      '/auth/register',
      data: {
        'email': email.trim(),
        'password': password,
        'role': role,
        'name': name.trim(),
        if (role == 'EMPLOYER') ...{
          'employerType': employerType,
          if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        },
      },
    );
  }

  Future<AuthUser> getMe() async {
    final response = await _dio.get('/auth/me');

    return AuthUser.fromJson(
      Map<String, dynamic>.from(response.data),
    );
  }

  Future<bool> hasToken() async {
    final token = await TokenStorage.getToken();
    return token != null && token.isNotEmpty;
  }

  Future<ForgotPasswordSendResult> forgotPassword({
    required String email,
  }) async {
    final response = await _dio.post(
      '/auth/forgot-password',
      data: {'email': email.trim()},
    );

    final data = Map<String, dynamic>.from(response.data);

    return ForgotPasswordSendResult(
      message: data['message']?.toString() ?? 'Đã gửi yêu cầu đặt lại mật khẩu',
      expiresInSeconds: (data['expiresInSeconds'] as num?)?.toInt() ?? 300,
      resendAfterSeconds: (data['resendAfterSeconds'] as num?)?.toInt() ?? 60,
      devOtp: data['devOtp']?.toString(),
    );
  }

  Future<VerifyResetOtpResult> verifyPasswordResetOtp({
    required String email,
    required String otp,
  }) async {
    final response = await _dio.post(
      '/auth/forgot-password/verify-otp',
      data: {
        'email': email.trim(),
        'otp': otp.trim(),
      },
    );

    final data = Map<String, dynamic>.from(response.data);

    return VerifyResetOtpResult(
      message: data['message']?.toString() ?? 'Xác thực OTP thành công',
      resetToken: data['resetToken']?.toString() ?? '',
      expiresInSeconds: (data['expiresInSeconds'] as num?)?.toInt() ?? 600,
    );
  }

  Future<String> resetPassword({
    required String resetToken,
    required String newPassword,
  }) async {
    final response = await _dio.post(
      '/auth/reset-password',
      data: {
        'resetToken': resetToken,
        'newPassword': newPassword,
      },
    );

    final data = Map<String, dynamic>.from(response.data);
    return data['message']?.toString() ?? 'Đặt lại mật khẩu thành công.';
  }

  Future<void> logout() async {
    await PushNotificationService.instance.unregisterCurrentToken();
    try {
      await _googleSignIn.signOut();
    } catch (_) {}
    await TokenStorage.deleteToken();
  }

  Future<AuthUser> _finalizeSession(Map<String, dynamic> data) async {
    final token = data['accessToken']?.toString();

    if (token == null || token.isEmpty) {
      throw Exception('Backend không trả accessToken');
    }

    await TokenStorage.saveToken(token);
    await PushNotificationService.instance.syncToken();

    return getMe();
  }


}