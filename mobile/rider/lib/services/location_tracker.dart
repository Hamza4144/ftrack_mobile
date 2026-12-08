import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'auth_service.dart';
import 'notification_permission.dart';
import 'rider_api.dart';

class LocationTracker {
  LocationTracker(this._auth);

  final AuthService _auth;
  StreamSubscription<Position>? _subscription;
  static final StreamController<Position> _positions =
      StreamController<Position>.broadcast();
  static DateTime? _lastSentAt;
  static bool _sending = false;
  static bool sharing = false;
  static Position? latest;

  static Stream<Position> get positions => _positions.stream;

  bool get isRunning => _subscription != null;

  /// One location stream for the whole app. A second stream cancels the
  /// foreground service, which stops updates when the screen locks.
  ///
  /// [foregroundService] is only for the online tracker. Map screens pass
  /// false so opening the map does not start a service Android will kill.
  static LocationSettings platformSettings({bool foregroundService = false}) {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 0,
        intervalDuration: const Duration(seconds: 5),
        // Fused location keeps sending while the screen is locked. The legacy
        // location manager stops until the screen turns back on.
        forceLocationManager: false,
        foregroundNotificationConfig: foregroundService
            ? const ForegroundNotificationConfig(
                notificationTitle: 'Fast Track is sharing your location',
                notificationText:
                    'Customers can follow this delivery while the screen is locked.',
                notificationChannelName: 'Live location',
                setOngoing: true,
                enableWakeLock: true,
              )
            : null,
      );
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 0,
        activityType: ActivityType.automotiveNavigation,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: true,
        allowBackgroundLocationUpdates: true,
      );
    }

    return const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 0,
    );
  }

  static void _remember(Position position) {
    latest = position;
    if (!_positions.isClosed) {
      _positions.add(position);
    }
  }

  static Future<void> publish(AuthService auth, double lat, double lng) async {
    final rider = auth.rider;
    if (rider == null || !rider.isOnline || !auth.isAuthenticated || _sending) {
      return;
    }

    final now = DateTime.now();
    if (_lastSentAt != null && now.difference(_lastSentAt!).inSeconds < 5) {
      return;
    }

    _sending = true;
    try {
      await RiderApi(auth.api).sendLocation(lat, lng);
      _lastSentAt = DateTime.now();
    } catch (_) {
      // The next fix retries. A failed post must not stop tracking.
    } finally {
      _sending = false;
    }
  }

  Future<void> start() async {
    await stop();

    if (!await _ensurePermission()) {
      return;
    }

    // Android closes the app about a minute after a location foreground
    // service starts without notification permission.
    final allowForegroundService = await NotificationPermission.ensure();
    sharing = true;
    final settings =
        platformSettings(foregroundService: allowForegroundService);

    try {
      final current =
          await Geolocator.getCurrentPosition(locationSettings: settings)
              .timeout(const Duration(seconds: 12));
      _remember(current);
      await publish(_auth, current.latitude, current.longitude);
    } catch (_) {
      // The stream below still sends the next fix.
    }

    _subscription =
        Geolocator.getPositionStream(locationSettings: settings).listen(
      (position) {
        _remember(position);
        publish(_auth, position.latitude, position.longitude);
      },
      onError: (_) {},
    );
    sharing = true;
  }

  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
    sharing = false;
  }

  Future<bool> _ensurePermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return false;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    // "While in use" is enough for the foreground service. Asking again for
    // background location sends Samsung phones out of the app.
    return permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
  }
}
