import 'maps_platform_stub.dart' if (dart.library.io) 'maps_platform_io.dart'
    as impl;

/// Android-only Google Maps surface setup. Safe no-op on iOS.
void configureGoogleMapsPlatform() => impl.configureGoogleMapsPlatform();
