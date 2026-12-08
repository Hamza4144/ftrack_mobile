import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android 13 and later close an app that starts a location foreground
/// service before notification permission is granted.
class NotificationPermission {
  static const MethodChannel _channel =
      MethodChannel('com.ftrack.rider/permissions');

  static Future<bool> ensure() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return true;
    }

    try {
      final granted = await _channel.invokeMethod<bool>('requestNotifications');
      return granted ?? false;
    } catch (_) {
      return false;
    }
  }
}
