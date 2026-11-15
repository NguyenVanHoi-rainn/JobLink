import 'dart:io';

class ApiConstants {
  ApiConstants._();

  static const String _apiHost = String.fromEnvironment(
    'JOBLINK_API_HOST',
    defaultValue: '192.168.1.14',
  );
  static const String _configuredBaseUrl = String.fromEnvironment(
    'JOBLINK_API_BASE_URL',
  );

  static String get baseUrl {
    if (_configuredBaseUrl.isNotEmpty) {
      return _configuredBaseUrl;
    }

    if (Platform.isAndroid) {
      return 'http://$_apiHost:3000/api/v1';
    }
    return 'http://localhost:3000/api/v1';
  }
}