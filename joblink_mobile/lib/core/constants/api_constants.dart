import 'dart:io';

class ApiConstants {
  ApiConstants._();

  static const String _apiHost = String.fromEnvironment(
    'JOBLINK_API_HOST',
    defaultValue: '192.168.1.30',
  );
  static const String _configuredBaseUrl = String.fromEnvironment(
    'JOBLINK_API_BASE_URL',
  );

  static const String googleWebClientId =
      '448979997020-3fvgtckuuhv1g1p5agkpnla2kki5hfgi.apps.googleusercontent.com';

  static String get baseUrl {
    if (_configuredBaseUrl.isNotEmpty) {
      return _configuredBaseUrl;
    }

    if (Platform.isAndroid) {
      return 'http://$_apiHost:3000/api/v1';
    }
    return 'http://localhost:3000/api/v1';
  }

  static String get serverUrl {
    return baseUrl
        .replaceFirst(RegExp(r'/api(/v\d+)?/?$'), '')
        .replaceAll(RegExp(r'/$'), '');
  }

  static String? resolveUrl(String? rawUrl) {
    if (rawUrl == null) return null;
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }

    final cleanPath = trimmed.startsWith('/') ? trimmed : '/$trimmed';
    return '$serverUrl$cleanPath';
  }
}