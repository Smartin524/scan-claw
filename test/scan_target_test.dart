import 'package:flutter_test/flutter_test.dart';
import 'package:saomaxia/src/scanner/scan_target.dart';

void main() {
  group('resolveScanTarget', () {
    test('keeps valid HTTPS URLs unchanged', () {
      final target = resolveScanTarget('https://example.com/a?b=1');

      expect(target.uri.toString(), 'https://example.com/a?b=1');
      expect(target.isSearch, isFalse);
    });

    test('adds HTTPS to domain-like values', () {
      final target = resolveScanTarget('example.com/path');

      expect(target.uri.toString(), 'https://example.com/path');
      expect(target.isSearch, isFalse);
    });

    test('searches for plain text', () {
      final target = resolveScanTarget('扫码虾 测试');

      expect(target.uri.host, 'www.google.com');
      expect(target.uri.queryParameters['q'], '扫码虾 测试');
      expect(target.isSearch, isTrue);
    });

    test('does not execute arbitrary URI schemes', () {
      final target = resolveScanTarget('javascript:alert(1)');

      expect(target.uri.scheme, 'https');
      expect(target.isSearch, isTrue);
    });
  });
}
