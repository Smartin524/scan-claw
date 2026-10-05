import 'package:flutter_test/flutter_test.dart';
import 'package:saomaxia/src/scanner/wifi_payload.dart';

void main() {
  test('parses a WPA network', () {
    final wifi = parseWifiPayload('WIFI:T:WPA;S:Home;P:secret;H:true;;');

    expect(wifi?.ssid, 'Home');
    expect(wifi?.password, 'secret');
    expect(wifi?.security, 'WPA');
    expect(wifi?.hidden, isTrue);
  });

  test('unescapes special characters in any field order', () {
    final wifi = parseWifiPayload(r'WIFI:S:My\;Net\:5G;P:a\\b\,c;T:SAE;;');

    expect(wifi?.ssid, 'My;Net:5G');
    expect(wifi?.password, r'a\b,c');
    expect(wifi?.security, 'SAE');
    expect(wifi?.hidden, isFalse);
  });

  test('parses an open network', () {
    final wifi = parseWifiPayload('WIFI:S:Cafe;T:nopass;;');

    expect(wifi?.ssid, 'Cafe');
    expect(wifi?.password, isEmpty);
    expect(wifi?.security, 'NOPASS');
  });

  test('rejects payloads without an SSID', () {
    expect(parseWifiPayload('WIFI:T:WPA;P:secret;;'), isNull);
    expect(parseWifiPayload('https://example.com'), isNull);
  });
}
