import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/auth_service.dart';
import '../worker/worker_home_screen.dart';

class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final _phoneFormKey = GlobalKey<FormState>();
  final _otpFormKey = GlobalKey<FormState>();

  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  final _nameController = TextEditingController();

  final _authService = AuthService();

  bool _loading = false;
  bool _otpSent = false;
  bool _isNewUser = false;
  String? _devOtp;

  int _resendSeconds = 0;
  Timer? _timer;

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
    if (!_otpSent && !_phoneFormKey.currentState!.validate()) {
      return;
    }

    setState(() => _loading = true);

    try {
      final result = await _authService.sendPhoneOtp(
        phone: _phoneController.text,
      );

      if (!mounted) return;

      setState(() {
        _otpSent = true;
        _isNewUser = result.isNewUser;
        _devOtp = result.devOtp;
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
      final user = await _authService.verifyPhoneOtp(
        phone: _phoneController.text,
        otp: _otpController.text,
        fullName: _isNewUser ? _nameController.text : null,
      );

      if (!mounted) return;

      if (user.role != 'WORKER') {
        await _authService.logout();
        if (!mounted) return;
        _showMessage(
          'Đăng nhập bằng số điện thoại chỉ dành cho Người tìm việc.',
          isError: true,
        );
        return;
      }

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const WorkerHomeScreen()),
            (_) => false,
      );
    } on DioException catch (e) {
      _showMessage(_extractError(e, 'Xác thực OTP thất bại'), isError: true);
    } catch (_) {
      _showMessage('Không thể đăng nhập lúc này.', isError: true);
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
    _phoneController.dispose();
    _otpController.dispose();
    _nameController.dispose();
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
          'Đăng nhập bằng SĐT',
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
            child: _otpSent ? _buildOtpStep(primaryColor) : _buildPhoneStep(primaryColor),
          ),
        ),
      ),
    );
  }

  Widget _buildPhoneStep(Color primaryColor) {
    return Form(
      key: _phoneFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Dành cho Người tìm việc',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            'Nhập số điện thoại Việt Nam để nhận mã xác thực 6 chữ số.',
            style: TextStyle(color: Colors.grey.shade600, height: 1.4),
          ),
          const SizedBox(height: 22),
          TextFormField(
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) {
              if (!_loading) _sendOtp();
            },
            decoration: _inputDecoration(
              label: 'Số điện thoại',
              hint: '09xxxxxxxx',
              icon: Icons.phone_android_rounded,
            ),
            validator: (value) {
              final cleaned = (value ?? '').trim().replaceAll(RegExp(r'[\s().-]'), '');
              if (cleaned.isEmpty) {
                return 'Vui lòng nhập số điện thoại';
              }
              if (!RegExp(r'^(?:\+84|84|0)\d{9}$').hasMatch(cleaned)) {
                return 'Số điện thoại Việt Nam không hợp lệ';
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
                'Gửi mã OTP',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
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
            'Mã đã được gửi tới ${_phoneController.text.trim()}.',
            style: TextStyle(color: Colors.grey.shade600),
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
                'Chế độ thử nghiệm (dev) — Mã OTP của bạn: $_devOtp',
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
            textInputAction: _isNewUser ? TextInputAction.next : TextInputAction.done,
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
          if (_isNewUser) ...[
            const SizedBox(height: 16),
            TextFormField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              decoration: _inputDecoration(
                label: 'Họ và tên (tùy chọn)',
                hint: 'Nhập tên hiển thị của bạn',
                icon: Icons.badge_outlined,
              ),
            ),
          ],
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
                'Xác nhận & Đăng nhập',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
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
                    _otpSent = false;
                    _devOtp = null;
                    _resendSeconds = 0;
                  });
                },
                child: const Text('Đổi số điện thoại'),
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