import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/rider.dart';
import 'api_client.dart';

class AuthService extends ChangeNotifier {
  AuthService({ApiClient? api, FlutterSecureStorage? storage})
      : _api = api ?? ApiClient(),
        _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                // EncryptedSharedPreferences avoids the Samsung Keystore hang
                // that leaves the startup spinner on screen forever.
                encryptedSharedPreferences: true,
                resetOnError: true,
              ),
            );

  final ApiClient _api;
  final FlutterSecureStorage _storage;

  Rider? rider;
  Uint8List? avatarPreview;
  bool bootstrapping = true;
  String? token;

  ApiClient get api => _api;
  bool get isAuthenticated => token != null && token!.isNotEmpty;

  Future<void> bootstrap() async {
    bootstrapping = true;
    notifyListeners();

    try {
      token = await _readToken();
      _api.setToken(token);

      if (isAuthenticated) {
        try {
          final json = await _api.get('/me');
          final data = json['data'] as Map<String, dynamic>? ?? json;
          rider = Rider.fromJson(data);
        } catch (_) {
          await logout(remote: false);
        }
      }
    } finally {
      bootstrapping = false;
      notifyListeners();
    }
  }

  Future<void> login(String email, String password) async {
    final json = await _api.post('/login', body: {
      'email': email.trim(),
      'password': password,
      'device_name': 'flutter-rider',
    });

    token = json['token'] as String?;
    if (token == null || token!.isEmpty) {
      throw ApiException('Login did not return a token.');
    }

    await _writeToken(token!);
    _api.setToken(token);
    rider = Rider.fromJson(json['rider'] as Map<String, dynamic>);
    avatarPreview = null;
    notifyListeners();
  }

  Future<void> logout({bool remote = true}) async {
    if (remote && isAuthenticated) {
      try {
        await _api.post('/logout');
      } catch (_) {}
    }

    token = null;
    rider = null;
    avatarPreview = null;
    _api.setToken(null);
    await _deleteToken();
    notifyListeners();
  }

  /// Samsung Keystore calls can fail to return. A short timeout lets the
  /// screen move on instead of sitting on the startup spinner.
  Future<String?> _readToken() async {
    try {
      return await _storage
          .read(key: 'rider_token')
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeToken(String value) async {
    try {
      await _storage
          .write(key: 'rider_token', value: value)
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // The session still works in memory when secure storage is stuck.
    }
  }

  Future<void> _deleteToken() async {
    try {
      await _storage
          .delete(key: 'rider_token')
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
  }

  void updateRider(Rider next) {
    rider = next;
    notifyListeners();
  }

  void setAvatarPreview(Uint8List? bytes) {
    avatarPreview = bytes;
    notifyListeners();
  }
}
