import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/auth_service.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({
    super.key,
    this.initialEmail,
  });

  final String? initialEmail;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _emailFormKey = GlobalKey<FormState>();
  final _otpFormKey = GlobalKey<FormState>();
  final _passwordFormKey = GlobalKey<FormState>();

  final _emailController = TextEditingController();
  final _otpController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  final _authService = AuthService();

  int _step = 0; // 0: nhập email, 1: nhập OTP, 2: đặt mật khẩu mới
  bool _loading = false;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  String? _devOtp;
  String? _resetToken;

  int _resendSeconds = 0;
  Timer? _timer;

  bool get _hasMinLength => _newPasswordController.text.length >= 8;
  bool get _hasUppercase =>
      RegExp(r'[A-Z]').hasMatch(_newPasswordController.text);
  bool get _hasLowercase =>
      RegExp(r'[a-z]').hasMatch(_newPasswordController.text);
  bool get _hasNumber => RegExp(r'[0-9]').hasMatch(_newPasswordController.text);
  bool get _hasSpecial =>
      RegExp(r'[^A-Za-z0-9]').hasMatch(_newPasswordController.text);
  bool get _isStrongPassword =>
      _hasMinLength &&
          _hasUppercase &&
          _hasLowercase &&
          _hasNumber &&
          _hasSpecial;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialEmail?.trim() ?? '';
    if (initial.isNotEmpty) {
      _emailController.text = initial;
    }
  }

  void _startCountdown(int seconds) {
    _timer?.cancel();
    setState(() => _resendSeconds = seconds);

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        timer.cancel();
        setState(() => _resendSeconds = 0);
      } else {
        setState(() => _resendSeconds -= 1);
      }
    });
  }

  Future<void> _sendOtp() async {
    FocusScope.of(context).unfocus();
    if (_step == 0 && !_emailFormKey.currentState!.validate()) {
      return;
    }

    setState(() => _loading = true);

    try {
      final result = await _authService.forgotPassword(
        email: _emailController.text,
      );

      if (!mounted) return;

      setState(() {
        _step = 1;
        _devOtp = result.devOtp;
        _resetToken = null;
        _otpController.clear();
      });

      _startCountdown(result.resendAfterSeconds);
      _showMessage(result.message);
    } on DioException catch (e) {
      _showMessage(_extractError(e, 'Không gửi được mã OTP'), isError: true);
    } catch (_) {
      _showMessage('Không thể gửi mã OTP lúc này.', isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _verifyOtp() async {
    FocusScope.of(context).unfocus();
    if (!_otpFormKey.currentState!.validate()) {
      return;
    }

    setState(() => _loading = true);

    try {
      final result = await _authService.verifyPasswordResetOtp(
        email: _emailController.text,
        otp: _otpController.text,
      );

      if (!mounted) return;

      if (result.resetToken.isEmpty) {
        _showMessage('Không nhận được mã phiên đặt lại mật khẩu.', isError: true);
        return;
      }

      _timer?.cancel();
      setState(() {
        _step = 2;
        _resetToken = result.resetToken;
        _devOtp = null;
        _resendSeconds = 0;
      });
    } on DioException catch (e) {
      _showMessage(_extractError(e, 'Xác thực OTP thất bại'), isError: true);
    } catch (_) {
      _showMessage('Không thể xác thực mã OTP lúc này.', isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitNewPassword() async {
    FocusScope.of(context).unfocus();
    if (!_passwordFormKey.currentState!.validate()) {
      return;
    }

    final token = _resetToken;
    if (token == null || token.isEmpty) {
      setState(() => _step = 0);
      _showMessage('Phiên đã hết hạn. Vui lòng thực hiện lại.', isError: true);
      return;
    }

    setState(() => _loading = true);

    try {
      final message = await _authService.resetPassword(
        resetToken: token,
        newPassword: _newPasswordController.text,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('$message Hãy đăng nhập bằng mật khẩu mới.'),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
          ),
        );

      Navigator.pop(context);
    } on DioException catch (e) {
      if (e.response?.statusCode == 401 && mounted) {
        setState(() {
          _step = 0;
          _resetToken = null;
        });
      }
      _showMessage(
        _extractError(e, 'Không thể đặt lại mật khẩu'),
        isError: true,
      );
    } catch (_) {
      _showMessage('Không thể đặt lại mật khẩu lúc này.', isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _extractError(DioException e, String fallback) {
    final data = e.response?.data;
    if (data is Map) {
      final raw = data['message'];
      if (raw is List) return raw.join('\n');
      if (raw != null) return raw.toString();
    }
    return fallback;
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError ? Colors.red.shade700 : null,
        ),
      );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _emailController.dispose();
    _otpController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF2563EB);
    const backgroundColor = Color(0xFFF5F7FB);

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: backgroundColor,
        elevation: 0,
        title: const Text(
          'Quên mật khẩu',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: switch (_step) {
              0 => _buildEmailStep(primaryColor),
              1 => _buildOtpStep(primaryColor),
              _ => _buildNewPasswordStep(primaryColor),
            },
          ),
        ),
      ),
    );
  }

  Widget _buildEmailStep(Color primaryColor) {
    return Form(
      key: _emailFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Khôi phục mật khẩu',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            'Nhập email tài khoản JobLink để nhận mã xác thực 6 chữ số.',
            style: TextStyle(color: Colors.grey.shade600, height: 1.4),
          ),
          const SizedBox(height: 22),
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.email],
            onFieldSubmitted: (_) {
              if (!_loading) _sendOtp();
            },
            decoration: _inputDecoration(
              label: 'Email',
              hint: 'example@gmail.com',
              icon: Icons.email_outlined,
            ),
            validator: (value) {
              final email = (value ?? '').trim();
              if (email.isEmpty) {
                return 'Vui lòng nhập email';
              }
              final validEmail =
              RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
              if (!validEmail) {
                return 'Email không đúng định dạng';
              }
              return null;
            },
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: FilledButton(
              onPressed: _loading ? null : _sendOtp,
              style: FilledButton.styleFrom(
                backgroundColor: primaryColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _loading
                  ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              )
                  : const Text(
                'Gửi mã xác thực',
                style:
                TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOtpStep(Color primaryColor) {
    return Form(
      key: _otpFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Nhập mã xác thực OTP',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            'Nếu email ${_emailController.text.trim()} tồn tại trên JobLink, mã 6 chữ số đã được gửi.',
            style: TextStyle(color: Colors.grey.shade600, height: 1.4),
          ),
          if (_devOtp != null && _devOtp!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFCD34D)),
              ),
              child: Text(
                'Chế độ thử nghiệm (dev) — Mã OTP đặt lại mật khẩu: $_devOtp',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF92400E),
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          TextFormField(
            controller: _otpController,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) {
              if (!_loading) _verifyOtp();
            },
            decoration: _inputDecoration(
              label: 'Mã OTP (6 chữ số)',
              hint: '••••••',
              icon: Icons.pin_outlined,
            ).copyWith(counterText: ''),
            validator: (value) {
              if ((value ?? '').trim().length != 6) {
                return 'Vui lòng nhập đủ 6 chữ số OTP';
              }
              return null;
            },
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: FilledButton(
              onPressed: _loading ? null : _verifyOtp,
              style: FilledButton.styleFrom(
                backgroundColor: primaryColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _loading
                  ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              )
                  : const Text(
                'Xác thực OTP',
                style:
                TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: _loading
                    ? null
                    : () {
                  _timer?.cancel();
                  setState(() {
                    _step = 0;
                    _devOtp = null;
                    _resendSeconds = 0;
                  });
                },
                child: const Text('Đổi email'),
              ),
              TextButton(
                onPressed: (_loading || _resendSeconds > 0) ? null : _sendOtp,
                child: Text(
                  _resendSeconds > 0
                      ? 'Gửi lại (${_resendSeconds}s)'
                      : 'Gửi lại mã',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNewPasswordStep(Color primaryColor) {
    return Form(
      key: _passwordFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Tạo mật khẩu mới',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            'Hãy nhập mật khẩu mới đủ mạnh để bảo vệ tài khoản.',
            style: TextStyle(color: Colors.grey.shade600, height: 1.4),
          ),
          const SizedBox(height: 20),
          TextFormField(
            controller: _newPasswordController,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() {}),
            decoration: _inputDecoration(
              label: 'Mật khẩu mới',
              hint: 'Nhập mật khẩu mới',
              icon: Icons.lock_outline_rounded,
            ).copyWith(
              suffixIcon: IconButton(
                onPressed: () {
                  setState(() => _obscurePassword = !_obscurePassword);
                },
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Vui lòng nhập mật khẩu mới';
              }
              if (!_isStrongPassword) {
                return 'Mật khẩu chưa đáp ứng yêu cầu';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          _PasswordRule(valid: _hasMinLength, text: 'Ít nhất 8 ký tự'),
          _PasswordRule(
            valid: _hasUppercase && _hasLowercase,
            text: 'Có chữ hoa và chữ thường',
          ),
          _PasswordRule(valid: _hasNumber, text: 'Có ít nhất 1 chữ số'),
          _PasswordRule(valid: _hasSpecial, text: 'Có ít nhất 1 ký tự đặc biệt'),
          const SizedBox(height: 16),
          TextFormField(
            controller: _confirmPasswordController,
            obscureText: _obscureConfirm,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) {
              if (!_loading) _submitNewPassword();
            },
            decoration: _inputDecoration(
              label: 'Xác nhận mật khẩu mới',
              hint: 'Nhập lại mật khẩu mới',
              icon: Icons.lock_reset_rounded,
            ).copyWith(
              suffixIcon: IconButton(
                onPressed: () {
                  setState(() => _obscureConfirm = !_obscureConfirm);
                },
                icon: Icon(
                  _obscureConfirm
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Vui lòng xác nhận mật khẩu mới';
              }
              if (value != _newPasswordController.text) {
                return 'Mật khẩu xác nhận không khớp';
              }
              return null;
            },
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: FilledButton(
              onPressed: _loading ? null : _submitNewPassword,
              style: FilledButton.styleFrom(
                backgroundColor: primaryColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _loading
                  ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              )
                  : const Text(
                'Cập nhật mật khẩu',
                style:
                TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.grey.shade200),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.red),
      ),
    );
  }
}

class _PasswordRule extends StatelessWidget {
  const _PasswordRule({required this.valid, required this.text});

  final bool valid;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        children: [
          Icon(
            valid
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            size: 16,
            color: valid ? Colors.green : Colors.grey.shade400,
          ),
          const SizedBox(width: 7),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              color: valid ? Colors.green.shade700 : Colors.grey.shade600,
            ),
          ),
        ],
      ),
    );
  }
}