import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../core/constants/api_constants.dart';
import '../../models/auth_user.dart';
import '../../services/auth_service.dart';
import '../employer/employer_home_screen.dart';
import '../worker/worker_home_screen.dart';
import 'phone_login_screen.dart';
import 'register_screen.dart';
import 'forgot_password_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  final _authService = AuthService();

  bool _loading = false;
  bool _obscurePassword = true;

  Future<void> _navigateByUser(AuthUser user) async {
    Widget destination;

    if (user.role == 'WORKER') {
      destination = const WorkerHomeScreen();
    } else if (user.role == 'EMPLOYER') {
      destination = const EmployerHomeScreen();
    } else {
      await _authService.logout();

      if (!mounted) return;

      _showMessage(
        'Ứng dụng mobile không dành cho tài khoản Admin',
        isError: true,
      );
      return;
    }

    if (!mounted) return;

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => destination,
      ),
          (_) => false,
    );
  }

  String _extractDioError(
      DioException e, {
        String? fallback401,
        required String fallback,
      }) {
    final data = e.response?.data;
    String? message;

    if (data is Map) {
      final rawMessage = data['message'];

      if (rawMessage is List) {
        message = rawMessage.join('\n');
      } else if (rawMessage != null) {
        message = rawMessage.toString();
      }
    }

    if (e.response == null) {
      debugPrint(
        'Auth API request failed (${ApiConstants.baseUrl}): '
            '${e.type} ${e.message}',
      );
      message = switch (e.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.receiveTimeout =>
        'Kết nối máy chủ quá thời gian. Hãy kiểm tra Wi-Fi và thử lại.',
        DioExceptionType.connectionError =>
        'Không kết nối được máy chủ ${ApiConstants.baseUrl}. '
            'Hãy đảm bảo điện thoại và máy tính chạy backend cùng Wi-Fi.',
        _ => 'Không thể kết nối đến máy chủ. Vui lòng thử lại.',
      };
    }

    if (message != null && message.trim().isNotEmpty) {
      return message;
    }

    if (e.response?.statusCode == 401 && fallback401 != null) {
      return fallback401;
    }

    return fallback;
  }

  Future<void> _login() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _loading = true;
    });

    try {
      final user = await _authService.login(
        email: _emailController.text,
        password: _passwordController.text,
      );

      if (!mounted) return;

      await _navigateByUser(user);
    } on DioException catch (e) {
      _showMessage(
        _extractDioError(
          e,
          fallback401: 'Email hoặc mật khẩu không chính xác',
          fallback: 'Máy chủ gặp lỗi khi đăng nhập. Vui lòng thử lại.',
        ),
        isError: true,
      );
    } catch (error) {
      debugPrint('Login failed: $error');
      _showMessage(
        'Không thể đăng nhập lúc này. Vui lòng thử lại.',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _googleLogin() async {
    FocusScope.of(context).unfocus();

    setState(() {
      _loading = true;
    });

    try {
      final result = await _authService.loginWithGoogle();

      if (!mounted || result == null) return;

      if (result.needsRegistration) {
        final idToken = result.idToken;
        if (idToken == null || idToken.isEmpty) {
          _showMessage(
            'Không xác định được phiên đăng nhập Google. Vui lòng thử lại.',
            isError: true,
          );
          return;
        }

        setState(() {
          _loading = false;
        });

        final choice = await showModalBottomSheet<_GoogleRoleChoice>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.white,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          builder: (_) => _GoogleRoleSheet(
            email: result.email ?? '',
          ),
        );

        if (!mounted || choice == null) return;

        setState(() {
          _loading = true;
        });

        final completed = await _authService.loginWithGoogle(
          existingIdToken: idToken,
          role: choice.role,
          employerType: choice.employerType,
          phone: choice.phone,
        );

        if (!mounted) return;

        if (completed?.user == null) {
          _showMessage(
            'Chưa hoàn tất tạo tài khoản Google. Vui lòng thử lại.',
            isError: true,
          );
          return;
        }

        await _navigateByUser(completed!.user!);
        return;
      }

      if (result.user != null) {
        await _navigateByUser(result.user!);
      } else {
        _showMessage(
          'Không nhận được thông tin tài khoản từ máy chủ.',
          isError: true,
        );
      }
    } on DioException catch (e) {
      _showMessage(
        _extractDioError(
          e,
          fallback401: 'Phiên đăng nhập Google không hợp lệ hoặc đã hết hạn.',
          fallback: 'Đăng nhập Google thất bại. Vui lòng thử lại.',
        ),
        isError: true,
      );
    } catch (error) {
      debugPrint('Google login failed: $error');
      _showMessage(
        'Không thể đăng nhập Google lúc này. Vui lòng thử lại.',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  void _showMessage(
      String message, {
        bool isError = false,
      }) {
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
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF2563EB);
    const backgroundColor = Color(0xFFF5F7FB);

    return Scaffold(
      backgroundColor: backgroundColor,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 28,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 56,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 78,
                      height: 78,
                      decoration: BoxDecoration(
                        color: primaryColor,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: primaryColor.withValues(alpha: 0.25),
                            blurRadius: 25,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.work_rounded,
                        color: Colors.white,
                        size: 42,
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'JobLink',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Kết nối công việc phù hợp với bạn',
                      style: TextStyle(
                        fontSize: 15,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    const SizedBox(height: 32),
                    Container(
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
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Đăng nhập',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Chào mừng bạn quay trở lại JobLink',
                              style: TextStyle(
                                color: Colors.grey.shade600,
                              ),
                            ),
                            const SizedBox(height: 24),
                            TextFormField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [
                                AutofillHints.email,
                              ],
                              decoration: _inputDecoration(
                                label: 'Email',
                                hint: 'example@gmail.com',
                                icon: Icons.email_outlined,
                              ),
                              validator: (value) {
                                final email = value?.trim() ?? '';

                                if (email.isEmpty) {
                                  return 'Vui lòng nhập email';
                                }

                                final validEmail = RegExp(
                                  r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                                ).hasMatch(email);

                                if (!validEmail) {
                                  return 'Email không đúng định dạng';
                                }

                                return null;
                              },
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _passwordController,
                              obscureText: _obscurePassword,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) {
                                if (!_loading) {
                                  _login();
                                }
                              },
                              decoration: _inputDecoration(
                                label: 'Mật khẩu',
                                hint: 'Nhập mật khẩu',
                                icon: Icons.lock_outline_rounded,
                              ).copyWith(
                                suffixIcon: IconButton(
                                  onPressed: () {
                                    setState(() {
                                      _obscurePassword = !_obscurePassword;
                                    });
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
                                  return 'Vui lòng nhập mật khẩu';
                                }

                                return null;
                              },
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: _loading
                                    ? null
                                    : () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          ForgotPasswordScreen(
                                            initialEmail:
                                            _emailController.text.trim(),
                                          ),
                                    ),
                                  );
                                },
                                child: const Text(
                                  'Quên mật khẩu?',
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            SizedBox(
                              width: double.infinity,
                              height: 54,
                              child: FilledButton(
                                onPressed: _loading ? null : _login,
                                style: FilledButton.styleFrom(
                                  backgroundColor: primaryColor,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                child: _loading
                                    ? const SizedBox(
                                  width: 23,
                                  height: 23,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: Colors.white,
                                  ),
                                )
                                    : const Text(
                                  'Đăng nhập',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 22),
                            Row(
                              children: [
                                Expanded(
                                  child: Divider(
                                    color: Colors.grey.shade300,
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  child: Text(
                                    'hoặc',
                                    style: TextStyle(
                                      color: Colors.grey.shade500,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Divider(
                                    color: Colors.grey.shade300,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            SizedBox(
                              width: double.infinity,
                              height: 52,
                              child: OutlinedButton(
                                onPressed: _loading ? null : _googleLogin,
                                style: OutlinedButton.styleFrom(
                                  side: BorderSide(
                                    color: Colors.grey.shade300,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      'G',
                                      style: TextStyle(
                                        fontSize: 21,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    SizedBox(width: 12),
                                    Text(
                                      'Tiếp tục với Google',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              height: 52,
                              child: OutlinedButton.icon(
                                onPressed: _loading
                                    ? null
                                    : () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                      const PhoneLoginScreen(),
                                    ),
                                  );
                                },
                                icon: const Icon(
                                  Icons.phone_android_rounded,
                                  size: 20,
                                ),
                                label: const Text(
                                  'Đăng nhập bằng SĐT (Ứng viên)',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  side: BorderSide(
                                    color: Colors.grey.shade300,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Chưa có tài khoản?',
                          style: TextStyle(
                            color: Colors.grey.shade700,
                          ),
                        ),
                        TextButton(
                          onPressed: _loading
                              ? null
                              : () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const RegisterScreen(),
                              ),
                            );
                          },
                          child: const Text(
                            'Đăng ký ngay',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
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
        borderSide: BorderSide(
          color: Colors.grey.shade200,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: Color(0xFF2563EB),
          width: 1.5,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: Colors.red,
        ),
      ),
    );
  }
}

class _GoogleRoleChoice {
  final String role;
  final String employerType;
  final String? phone;

  const _GoogleRoleChoice({
    required this.role,
    required this.employerType,
    this.phone,
  });
}

class _GoogleRoleSheet extends StatefulWidget {
  const _GoogleRoleSheet({required this.email});

  final String email;

  @override
  State<_GoogleRoleSheet> createState() => _GoogleRoleSheetState();
}

class _GoogleRoleSheetState extends State<_GoogleRoleSheet> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();

  String _role = 'WORKER';
  String _employerType = 'COMPANY';

  String _cleanPhone(String raw) {
    return raw.trim().replaceAll(RegExp(r'[\s().-]'), '');
  }

  void _submit() {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    final cleanedPhone = _cleanPhone(_phoneController.text);

    Navigator.pop(
      context,
      _GoogleRoleChoice(
        role: _role,
        employerType: _employerType,
        phone: (_role == 'EMPLOYER' && cleanedPhone.isNotEmpty)
            ? cleanedPhone
            : null,
      ),
    );
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(22, 20, 22, 22 + bottomInset),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Hoàn tất đăng ký với Google',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              widget.email.isEmpty
                  ? 'Chọn vai trò cho tài khoản mới của bạn.'
                  : 'Email ${widget.email} chưa có trên JobLink. '
                  'Chọn vai trò để tiếp tục:',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13.5),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Người tìm việc'),
                  selected: _role == 'WORKER',
                  onSelected: (_) => setState(() => _role = 'WORKER'),
                ),
                ChoiceChip(
                  label: const Text('Nhà tuyển dụng'),
                  selected: _role == 'EMPLOYER',
                  onSelected: (_) => setState(() => _role = 'EMPLOYER'),
                ),
              ],
            ),
            if (_role == 'EMPLOYER') ...[
              const SizedBox(height: 14),
              const Text(
                'Loại hình nhà tuyển dụng',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Doanh nghiệp / Cửa hàng'),
                    selected: _employerType == 'COMPANY',
                    onSelected: (_) => setState(() => _employerType = 'COMPANY'),
                  ),
                  ChoiceChip(
                    label: const Text('Cá nhân / Hộ gia đình'),
                    selected: _employerType == 'INDIVIDUAL',
                    onSelected: (_) =>
                        setState(() => _employerType = 'INDIVIDUAL'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: 'Số điện thoại liên hệ (tùy chọn)',
                  hintText: '09xxxxxxxx',
                  prefixIcon: const Icon(Icons.phone_outlined),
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
                    borderSide: const BorderSide(
                      color: Color(0xFF2563EB),
                      width: 1.5,
                    ),
                  ),
                  errorBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Colors.red),
                  ),
                ),
                validator: (value) {
                  final cleaned = _cleanPhone(value ?? '');
                  if (cleaned.isNotEmpty &&
                      !RegExp(r'^(?:\+84|84|0)\d{9,10}$').hasMatch(cleaned)) {
                    return 'Số điện thoại chưa đúng định dạng';
                  }
                  return null;
                },
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  'Tiếp tục',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}