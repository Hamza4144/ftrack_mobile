import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import 'hosting_gate.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.errors});

  final String message;
  final int? statusCode;
  final Map<String, dynamic>? errors;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({http.Client? client, HostingGate? hostingGate, String? baseUrl})
      : _client = client ?? http.Client(),
        _hostingGate = hostingGate ?? HostingGate(),
        _baseUrl = _trimSlash(baseUrl ?? AppConfig.apiBaseUrl);

  static const Duration _requestTimeout = Duration(seconds: 20);
  static const String _subdirectory = '/ftrack-web/public';

  final http.Client _client;
  final HostingGate _hostingGate;
  final String _baseUrl;
  String? _token;

  static String _trimSlash(String value) {
    return value.endsWith('/') ? value.substring(0, value.length - 1) : value;
  }

  void setToken(String? token) => _token = token;

  Map<String, String> _headers({bool jsonBody = true}) {
    final headers = <String, String>{
      'Accept': 'application/json',
    };
    if (jsonBody) {
      headers['Content-Type'] = 'application/json';
    }
    if (_token != null && _token!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $_token';
    }
    final cookie = _hostingGate.cookieHeader;
    if (cookie != null) {
      headers['Cookie'] = cookie;
    }
    headers['User-Agent'] = 'FastTrackRider/1.0';
    return headers;
  }

  /// InfinityFree answers the first request with an HTML browser check.
  /// A browser would set a cookie and open `location.href` with GET. Login
  /// only accepts POST, so the app keeps the original method and body and
  /// sends them to that pass URL.
  ///
  /// A 404 that says the login route could not be found means this host is
  /// serving Laravel from the other root (domain root vs `/ftrack-web/public`).
  /// Retry that layout before showing the error.
  Future<http.Response> _send(
    String method,
    Uri uri, {
    String? body,
    bool jsonBody = true,
  }) async {
    try {
      var response =
          await _exchange(method, uri, body: body, jsonBody: jsonBody);
      final alternate = _alternateApiUri(uri);
      if (alternate != null && _shouldTryAlternate(response)) {
        response = await _exchange(
          method,
          alternate,
          body: body,
          jsonBody: jsonBody,
        );
      }
      if (_isHtml(response.body) || _hostingGate.isChallenge(response.body)) {
        throw ApiException(
          'The server returned a web page instead of data. Wait a moment and try again.',
        );
      }
      return response;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException(
          'The server took too long to respond. Check your connection and try again.');
    } catch (_) {
      throw ApiException(
          'Unable to reach the server. Check your connection and try again.');
    }
  }

  Future<http.Response> _exchange(
    String method,
    Uri uri, {
    String? body,
    bool jsonBody = true,
  }) async {
    var target = uri;
    var response =
        await _dispatch(method, target, body: body, jsonBody: jsonBody);
    for (var attempt = 0;
        attempt < 2 && _needsAnotherTry(response);
        attempt++) {
      if (_hostingGate.isChallenge(response.body)) {
        if (!_hostingGate.solve(response.body)) {
          break;
        }
        final pass = _hostingGate.passUrl;
        final resolved = pass == null ? null : Uri.tryParse(pass);
        if (resolved != null && resolved.hasScheme) {
          target = resolved;
        }
      }
      response =
          await _dispatch(method, target, body: body, jsonBody: jsonBody);
    }
    return response;
  }

  bool _shouldTryAlternate(http.Response response) {
    if (response.body.contains('could not be found')) {
      return true;
    }
    return response.statusCode >= 400 && _isHtml(response.body);
  }

  /// Same API path on the other known install location.
  Uri? _alternateApiUri(Uri uri) {
    final path = uri.path;
    if (path.contains(_subdirectory)) {
      var stripped = path.replaceFirst(_subdirectory, '');
      if (!stripped.startsWith('/')) {
        stripped = '/$stripped';
      }
      return uri.replace(path: stripped);
    }

    final apiAt = path.indexOf('/api/');
    if (apiAt < 0) {
      return null;
    }
    return uri.replace(
      path: '${path.substring(0, apiAt)}$_subdirectory${path.substring(apiAt)}',
    );
  }

  bool _needsAnotherTry(http.Response response) {
    return _hostingGate.isChallenge(response.body) ||
        _isHtml(response.body) ||
        response.statusCode == 405;
  }

  bool _isHtml(String body) {
    final trimmed = body.trimLeft();
    if (trimmed.isEmpty) {
      return false;
    }
    final head = (trimmed.length > 24 ? trimmed.substring(0, 24) : trimmed)
        .toLowerCase();
    return head.startsWith('<!doctype') ||
        head.startsWith('<html') ||
        head.startsWith('<head') ||
        head.startsWith('<body');
  }

  Future<http.Response> _dispatch(
    String method,
    Uri uri, {
    String? body,
    bool jsonBody = true,
    int hops = 0,
  }) async {
    final request = http.Request(method, uri)
      ..followRedirects = false
      ..maxRedirects = 0
      ..headers.addAll(_headers(jsonBody: jsonBody));
    if (body != null) {
      request.body = body;
    }

    final streamed = await _client.send(request).timeout(_requestTimeout);
    final response =
        await http.Response.fromStream(streamed).timeout(_requestTimeout);
    _hostingGate.rememberSetCookie(response.headers['set-cookie']);

    if (hops < 2 && _isRedirect(response.statusCode)) {
      final location = response.headers['location'];
      if (location != null && location.isNotEmpty) {
        // Keep the original method. Following a login POST as GET returns
        // the website's HTML page and surfaces as a DOCTYPE error.
        return _dispatch(
          method,
          uri.resolve(location),
          body: body,
          jsonBody: jsonBody,
          hops: hops + 1,
        );
      }
    }

    return response;
  }

  bool _isRedirect(int statusCode) {
    return statusCode == 301 ||
        statusCode == 302 ||
        statusCode == 303 ||
        statusCode == 307 ||
        statusCode == 308;
  }

  Uri _uri(String path, [Map<String, String>? query]) {
    return Uri.parse('$_baseUrl${AppConfig.apiPrefix}$path')
        .replace(queryParameters: query);
  }

  Future<Map<String, dynamic>> get(String path) async {
    final response = await _send('GET', _uri(path), jsonBody: false);
    return _decode(response);
  }

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final response = await _send(
      'POST',
      _uri(path),
      body: body == null ? null : jsonEncode(body),
    );
    return _decode(response);
  }

  Future<Map<String, dynamic>> put(
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final response = await _send(
      'PUT',
      _uri(path),
      body: body == null ? null : jsonEncode(body),
    );
    return _decode(response);
  }

  Map<String, dynamic> _decode(http.Response response) {
    Map<String, dynamic> json = {};
    if (response.body.isNotEmpty) {
      if (_isHtml(response.body)) {
        throw ApiException(
            'The server returned a web page instead of data. Wait a moment and try again.');
      }
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          json = decoded;
        }
      } catch (_) {
        throw ApiException(
            'The server returned a response the app could not read. Try again.');
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return json;
    }

    final message = json['message'] as String? ??
        (json['errors'] is Map
            ? ((json['errors'] as Map).values.first is List
                ? ((json['errors'] as Map).values.first as List)
                    .first
                    .toString()
                : (json['errors'] as Map).values.first.toString())
            : 'Request failed (${response.statusCode})');

    throw ApiException(
      message.toString(),
      statusCode: response.statusCode,
      errors: json['errors'] as Map<String, dynamic>?,
    );
  }
}
