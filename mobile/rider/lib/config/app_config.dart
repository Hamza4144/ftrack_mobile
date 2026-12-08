class AppConfig {
  /// Base URL of the Laravel app (no trailing slash).
  ///
  /// Android emulator → http://10.0.2.2/ftrack-web/public
  /// Physical device (Wi‑Fi) → http://192.168.100.35/ftrack-web/public
  /// Physical device (USB)   → http://127.0.0.1:8080/ftrack-web/public
  ///   with: adb reverse tcp:8080 tcp:80
  /// Production              → https://your-domain.com
  ///
  /// Override at build/run time:
  /// flutter run --dart-define=API_BASE_URL=http://192.168.100.35/ftrack-web/public
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8080/ftrack-web/public',
  );

  static const String apiPrefix = '/api/v1/rider';

  static String get apiRoot => '$apiBaseUrl$apiPrefix';
}
