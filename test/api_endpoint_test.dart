import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/api/api_endpoint.dart';

void main() {
  test('Explicit API deployment configuration wins', () {
    expect(resolveApiBaseUrl(configured:'https://api.example.test/api/v1/',
      pageUri:Uri.parse('http://localhost:5173/')), 'https://api.example.test/api/v1');
  });
  test('Local development works without the old machine LAN address', () {
    for (final host in ['localhost','127.0.0.1','192.168.1.20']) {
      expect(resolveApiBaseUrl(pageUri:Uri.parse('http://$host:5173/#/login')),
        'http://$host:3000/api/v1');
    }
    expect(resolveApiBaseUrl(pageUri:Uri.parse('http://0.0.0.0:5173/')),
      'http://127.0.0.1:3000/api/v1');
  });
  test('LAN preview follows a changed hotspot address', () {
    for (final host in ['172.20.10.2','192.168.2.3','10.0.1.23']) {
      expect(resolveApiBaseUrl(pageUri: Uri.parse('http://$host:58436/')),
          'http://$host:3000/api/v1');
    }
    expect(resolveApiBaseUrl(pageUri: Uri.parse('http://172.32.0.2:58436/')),
        'http://172.32.0.2:58436/api/v1');
  });
  test('Hosted web uses the same origin and native development uses loopback', () {
    expect(resolveApiBaseUrl(pageUri:Uri.parse('https://yoran.example.test/#/login')),
      'https://yoran.example.test/api/v1');
    expect(resolveApiBaseUrl(),'http://127.0.0.1:3000/api/v1');
  });
}
