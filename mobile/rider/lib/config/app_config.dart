import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

class AppConfig {
  /// Live site that actually serves `POST /api/v1/rider/login`.
  ///
  /// iOS cannot use `adb reverse`. The old default of
  /// `http://127.0.0.1:8080/...` only works for Android over USB, so an iOS
  /// build either never reaches Laravel or hits a different install and shows
  /// "The route api/v1/rider/login could not be found."
  static const String productionBaseUrl =
      'https://ftrack.is-great.net/ftrack-web/public';

  /// Android USB: `adb reverse tcp:8080 tcp:80`
  static const String localAndroidBaseUrl =
      'http://127.0.0.1:8080/ftrack-web/public';

  static const String _override = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  /// Base URL of the Laravel app (no trailing slash).
  ///
  /// Android emulator → http://10.0.2.2/ftrack-web/public
  /// Physical device (Wi‑Fi) → http://192.168.100.35/ftrack-web/public
  /// Physical device (USB)   → http://127.0.0.1:8080/ftrack-web/public
  ///   with: adb reverse tcp:8080 tcp:80
  /// Production              → https://ftrack.is-great.net/ftrack-web/public
  ///
  /// Override at build/run time:
  /// flutter run --dart-define=API_BASE_URL=http://192.168.100.35/ftrack-web/public
  static String get apiBaseUrl {
    if (_override.isNotEmpty) {
      return _override;
    }
    if (!kIsWeb && Platform.isIOS) {
      return productionBaseUrl;
    }
    return localAndroidBaseUrl;
  }

  static const String apiPrefix = '/api/v1/rider';

  static String get apiRoot => '$apiBaseUrl$apiPrefix';
}
