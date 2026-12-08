import 'dart:typed_data';

import 'package:encrypt/encrypt.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ftrack_rider/services/api_client.dart';
import 'package:http/http.dart' as http;

void main() {
  test('first login solves the browser check before reading json', () async {
    final passUrl =
        'https://ftrack.is-great.net/ftrack-web/public/api/v1/rider/login?i=1';
    final client = _QueueClient([
      http.Response(_challenge(passUrl: passUrl), 200),
      http.Response('{"token":"abc","rider":{}}', 200),
    ]);

    final json = await ApiClient(client: client).post('/login', body: {
      'email': 'rider@example.com',
    });

    expect(json['token'], 'abc');
    expect(client.sent, hasLength(2));
    expect(client.sent[0].headers['cookie'], isNull);
    expect(client.sent[0].method, 'POST');
    expect(client.sent[1].method, 'POST');
    expect(client.sent[1].url.toString(), passUrl);
    expect(client.sent[1].headers['cookie'], startsWith('__test='));
    expect(
        (client.sent[1] as http.Request).body, contains('rider@example.com'));
    expect(client.sent.where((request) => request.method == 'GET'), isEmpty);
  });

  test('a doctype page is retried and never shown as the login error',
      () async {
    final client = _QueueClient([
      http.Response('<!DOCTYPE html><html><body>warming</body></html>', 200),
      http.Response(_challenge(), 200),
      http.Response('{"token":"abc"}', 200),
    ]);

    final json = await ApiClient(client: client).post('/login', body: {
      'email': 'rider@example.com',
    });

    expect(json['token'], 'abc');
    expect(client.sent[0].headers['cookie'], isNull);
    expect(client.sent[2].headers['cookie'], startsWith('__test='));
  });

  test('a redirect after the browser check stays a post', () async {
    final client = _QueueClient([
      http.Response(_challenge(passUrl: 'https://host.test/pass'), 200),
      http.Response(
        '<!DOCTYPE html><html><body>moved</body></html>',
        302,
        headers: {'location': '?i=1'},
      ),
      http.Response('{"token":"abc"}', 200),
    ]);

    final json = await ApiClient(client: client).post('/login', body: {
      'email': 'rider@example.com',
    });

    expect(json['token'], 'abc');
    expect(client.sent[1].method, 'POST');
    expect(client.sent[1].url.toString(), 'https://host.test/pass');
    expect(client.sent[2].method, 'POST');
    expect(client.sent[2].url.query, 'i=1');
    expect(
        (client.sent[2] as http.Request).body, contains('rider@example.com'));
  });

  test('a rejected GET to login is retried as POST', () async {
    final client = _QueueClient([
      http.Response(
        '{"message":"The GET method is not supported for route api/v1/rider/login. Supported methods: POST."}',
        405,
      ),
      http.Response('{"token":"abc"}', 200),
    ]);

    final json = await ApiClient(client: client).post('/login', body: {
      'email': 'rider@example.com',
    });

    expect(json['token'], 'abc');
    expect(client.sent, hasLength(2));
    expect(client.sent[0].method, 'POST');
    expect(client.sent[1].method, 'POST');
    expect(
        (client.sent[1] as http.Request).body, contains('rider@example.com'));
  });

  test('html that never becomes json does not include the page source',
      () async {
    final client = _QueueClient([
      http.Response('<!DOCTYPE html><html><body>no</body></html>', 200),
      http.Response('<!DOCTYPE html><html><body>no</body></html>', 200),
      http.Response('<!DOCTYPE html><html><body>no</body></html>', 200),
    ]);

    await expectLater(
      ApiClient(client: client).post('/login'),
      throwsA(
        isA<ApiException>().having(
          (error) => error.message,
          'message',
          isNot(contains('<')),
        ),
      ),
    );
  });

  test('a missing login route is retried under the public subdirectory',
      () async {
    final client = _QueueClient([
      http.Response(
        '{"message":"The route api/v1/rider/login could not be found."}',
        404,
      ),
      http.Response('{"token":"abc"}', 200),
    ]);

    final json = await ApiClient(
      client: client,
      baseUrl: 'https://ftrack.is-great.net',
    ).post('/login', body: {'email': 'rider@example.com'});

    expect(json['token'], 'abc');
    expect(client.sent[0].url.path, '/api/v1/rider/login');
    expect(
      client.sent[1].url.path,
      '/ftrack-web/public/api/v1/rider/login',
    );
    expect(client.sent[1].method, 'POST');
    expect(
      (client.sent[1] as http.Request).body,
      contains('rider@example.com'),
    );
  });

  test('a missing subdirectory login route is retried at the domain root',
      () async {
    final client = _QueueClient([
      http.Response(
        '{"message":"The route api/v1/rider/login could not be found."}',
        404,
      ),
      http.Response('{"token":"abc"}', 200),
    ]);

    final json = await ApiClient(
      client: client,
      baseUrl: 'https://ftrack.is-great.net/ftrack-web/public',
    ).post('/login', body: {'email': 'rider@example.com'});

    expect(json['token'], 'abc');
    expect(
      client.sent[0].url.path,
      '/ftrack-web/public/api/v1/rider/login',
    );
    expect(client.sent[1].url.path, '/api/v1/rider/login');
    expect(client.sent[1].method, 'POST');
  });

  test('api error messages stay the server message', () async {
    final client = _QueueClient([
      http.Response('{"message":"Invalid credentials."}', 422),
    ]);

    await expectLater(
      ApiClient(client: client).post('/login', body: {'email': 'a@b.co'}),
      throwsA(
        isA<ApiException>().having(
            (error) => error.message, 'message', 'Invalid credentials.'),
      ),
    );
  });
}

class _QueueClient extends http.BaseClient {
  _QueueClient(this._responses);

  final List<http.Response> _responses;
  final List<http.BaseRequest> sent = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    sent.add(request);
    final response = _responses.removeAt(0);
    return http.StreamedResponse(
      Stream<List<int>>.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
      request: request,
    );
  }
}

String _challenge({String? passUrl}) {
  final key = Uint8List.fromList(List<int>.generate(16, (index) => index + 1));
  final iv = Uint8List.fromList(List<int>.generate(16, (index) => 16 - index));
  final plain = Uint8List.fromList('rider-ok'.codeUnits);
  final cipher = Encrypter(AES(Key(key), mode: AESMode.cbc))
      .encryptBytes(plain, iv: IV(iv))
      .bytes;
  final next = passUrl == null ? '' : 'location.href="$passUrl";';
  return '''
<html><body><script type="text/javascript" src="/aes.js" ></script><script>
var a=toNumbers("${_hex(key)}"),b=toNumbers("${_hex(iv)}"),c=toNumbers("${_hex(cipher)}");
document.cookie="__test="+toHex(slowAES.decrypt(c,2,a,b))+"; path=/"; $next
</script></body></html>
''';
}

String _hex(List<int> bytes) {
  return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}
