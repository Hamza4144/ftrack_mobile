import 'dart:typed_data';

import 'package:encrypt/encrypt.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ftrack_rider/services/hosting_gate.dart';

void main() {
  test('hosting check cookie matches the decrypted browser value', () {
    final key =
        Uint8List.fromList(List<int>.generate(16, (index) => index + 1));
    final iv =
        Uint8List.fromList(List<int>.generate(16, (index) => 16 - index));
    final plain = Uint8List.fromList('rider-ok'.codeUnits);
    final cipher = Encrypter(AES(Key(key), mode: AESMode.cbc))
        .encryptBytes(plain, iv: IV(iv))
        .bytes;
    final page = '''
<html><body><script src="/aes.js"></script><script>
var a=toNumbers("${_hex(key)}"),b=toNumbers("${_hex(iv)}"),c=toNumbers("${_hex(cipher)}");
document.cookie="__test="+toHex(slowAES.decrypt(c,2,a,b));
</script></body></html>
''';

    final gate = HostingGate();

    expect(gate.isChallenge(page), isTrue);
    expect(gate.solve(page), isTrue);
    expect(gate.cookieHeader, '__test=${_hex(plain)}0808080808080808');
    expect(gate.passUrl, isNull);
  });

  test('live browser-check page exposes the pass-through url', () {
    const page = '''
<html><body><script type="text/javascript" src="/aes.js" ></script><script>
var a=toNumbers("f655ba9d09a112d4968c63579db590b4"),b=toNumbers("98344c2eee86c3994890592585b49f80"),c=toNumbers("115a33e0477ea8f6d60da00852764951");
document.cookie="__test="+toHex(slowAES.decrypt(c,2,a,b))+"; path=/"; location.href="https://ftrack.is-great.net/ftrack-web/public/api/v1/rider/login?i=1";
</script></body></html>
''';

    final gate = HostingGate();

    expect(gate.isChallenge(page), isTrue);
    expect(gate.solve(page), isTrue);
    expect(gate.passUrl,
        'https://ftrack.is-great.net/ftrack-web/public/api/v1/rider/login?i=1');
    expect(gate.cookieHeader, startsWith('__test='));
  });

  test('a normal html error page is not a browser check', () {
    final gate = HostingGate();
    expect(
      gate.isChallenge('<!DOCTYPE html><html><body>Server Error</body></html>'),
      isFalse,
    );
  });

  test('set-cookie is kept beside the solved test cookie', () {
    final gate = HostingGate();
    gate.rememberSetCookie('PHPSESSID=abc; Path=/; HttpOnly');
    expect(gate.cookieHeader, 'PHPSESSID=abc');
  });
}

String _hex(List<int> bytes) {
  return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}
