import 'dart:typed_data';

import 'package:encrypt/encrypt.dart';

/// InfinityFree places a JavaScript cookie check in front of the site.
/// The rider app cannot run that script, so this repeats the same AES step
/// and keeps the cookie for later API calls.
class HostingGate {
  String? _testCookie;
  String? passUrl;
  final Map<String, String> _extraCookies = {};

  /// Cookie header for later API calls. Includes the solved `__test` value
  /// and any extra cookies the host set on the challenge response.
  String? get cookieHeader {
    final parts = <String>[
      if (_testCookie != null) _testCookie!,
      for (final entry in _extraCookies.entries) '${entry.key}=${entry.value}',
    ];
    if (parts.isEmpty) {
      return null;
    }
    return parts.join('; ');
  }

  bool isChallenge(String body) {
    return body.contains('/aes.js') &&
        body.contains('toNumbers(') &&
        body.contains('__test=');
  }

  bool solve(String body) {
    final values = RegExp(r'toNumbers\("([0-9a-fA-F]+)"\)')
        .allMatches(body)
        .map((match) => match.group(1)!)
        .toList();
    if (values.length < 3) {
      return false;
    }

    final key = _bytes(values[0]);
    final iv = _bytes(values[1]);
    final cipher = _bytes(values[2]);
    if (key.length != 16 ||
        iv.length != 16 ||
        cipher.isEmpty ||
        cipher.length % 16 != 0) {
      return false;
    }

    final plain =
        Encrypter(AES(Key(key), mode: AESMode.cbc, padding: null)).decryptBytes(
      Encrypted(cipher),
      iv: IV(iv),
    );
    _testCookie = '__test=${_hex(_unpad(plain))}';
    passUrl = RegExp(r'location\.href="([^"]+)"').firstMatch(body)?.group(1);
    return true;
  }

  /// Keeps ordinary `Set-Cookie` values. `__test` comes from [solve].
  void rememberSetCookie(String? header) {
    if (header == null || header.isEmpty) {
      return;
    }

    final pair = header.split(';').first.trim();
    final separator = pair.indexOf('=');
    if (separator <= 0) {
      return;
    }

    final name = pair.substring(0, separator).trim();
    final value = pair.substring(separator + 1).trim();
    const ignored = {
      'expires',
      'path',
      'domain',
      'max-age',
      'samesite',
      'secure',
      'httponly',
      '__test'
    };
    if (name.isEmpty || ignored.contains(name.toLowerCase())) {
      return;
    }
    _extraCookies[name] = value;
  }

  Uint8List _bytes(String hex) {
    final bytes = Uint8List(hex.length ~/ 2);
    for (var index = 0; index < bytes.length; index++) {
      bytes[index] =
          int.parse(hex.substring(index * 2, index * 2 + 2), radix: 16);
    }
    return bytes;
  }

  String _hex(List<int> bytes) {
    return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  }

  List<int> _unpad(List<int> bytes) {
    if (bytes.length <= 16) {
      return bytes;
    }

    final pad = bytes.last;
    if (pad == 0 || pad > 16) {
      return bytes;
    }
    for (var index = 1; index <= pad; index++) {
      if (bytes[bytes.length - index] != pad) {
        return bytes;
      }
    }

    return bytes.sublist(0, bytes.length - pad);
  }
}
