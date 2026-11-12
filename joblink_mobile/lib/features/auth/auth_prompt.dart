import 'package:flutter/material.dart';

import 'login_screen.dart';
import 'register_screen.dart';

class AuthPrompt {
  const AuthPrompt._();

  static Future<void> show(
    BuildContext context, {
    required String action,
    String role = 'WORKER',
  }) async {
    final title = role == 'EMPLOYER'
        ? 'Tiếp tục với tài khoản Nhà tuyển dụng'
        : 'Đăng nhập để $action';
    final message = role == 'EMPLOYER'
        ? 'Đăng nhập bằng tài khoản Nhà tuyển dụng hoặc tạo tài khoản mới để đăng tin và quản lý tuyển dụng.'
        : 'Đăng nhập hoặc tạo tài khoản miễn phí để $action.';

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(
          role == 'EMPLOYER'
              ? Icons.storefront_rounded
              : Icons.lock_open_rounded,
          color: const Color(0xFF2563EB),
          size: 32,
        ),
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Để sau'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => RegisterScreen(initialRole: role),
                ),
              );
            },
            child: const Text('Đăng ký'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
              );
            },
            child: const Text('Đăng nhập'),
          ),
        ],
      ),
    );
  }
}
