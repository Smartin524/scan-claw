import 'package:flutter_test/flutter_test.dart';
import 'package:saomaxia/src/scanner/scan_result_launcher.dart';
import 'package:saomaxia/src/scanner/scan_target.dart';

void main() {
  group('resolveScanTarget', () {
    test('keeps valid HTTPS URLs unchanged', () {
      final target = resolveScanTarget('https://example.com/a?b=1');

      expect(target.uri.toString(), 'https://example.com/a?b=1');
      expect(target.destination, ScanDestination.web);
    });

    test('adds HTTPS to domain-like values', () {
      final target = resolveScanTarget('example.com/path');

      expect(target.uri.toString(), 'https://example.com/path');
      expect(target.destination, ScanDestination.web);
    });

    test('shows plain text in the app', () {
      final target = resolveScanTarget('扫码虾 测试');

      expect(target.uri.host, 'www.google.com');
      expect(target.uri.queryParameters['q'], '扫码虾 测试');
      expect(target.destination, ScanDestination.text);
    });

    test('treats unclassified payloads as text without executing them', () {
      final target = resolveScanTarget('javascript:alert(1)');

      expect(target.uri.scheme, 'https');
      expect(target.destination, ScanDestination.text);
    });

    test('routes Southeast Asian payment codes to Alipay', () {
      for (final code in <String>[
        // DuitNow with an amount and no spaces, which also looks like a domain.
        '00020201021226500016A000000615000101068900000216TEST5204581253034585405'
            '39.855802MY5904TEST6002MY6304ABCD',
        // SGQR / PayNow style payload format indicator 01.
        '00020101021126380009SG.PAYNOW010120213T00000000A5303702'
            '5802SG5904TEST6009SINGAPORE63041D89',
        'NETSQPAY023029744###1110101079600251893BC46F860000000730000TESTB445',
        'https://qr.tngdigital.com.my/a/TEST',
      ]) {
        expect(resolveScanTarget(code).destination, ScanDestination.alipay);
      }
    });

    test('routes authenticator setup codes to an authenticator', () {
      for (final code in <String>[
        'otpauth://totp/Example:me@example.com?secret=JBSWY3DPEHPK3PXP&issuer=Example',
        'otpauth-migration://offline?data=CjEKCkhlbGxvId6tvu8',
        'phonefactor://activate_account?code=123456789&url=https://example.com',
      ]) {
        final target = resolveScanTarget(code);
        expect(target.destination, ScanDestination.authenticator);
        expect(target.uri.toString(), code);
      }
    });

    test('routes passkey sign-in codes to the passkey service', () {
      for (final code in <String>['FIDO:/6538686614156099855', 'fido:/123']) {
        final target = resolveScanTarget(code);
        expect(target.destination, ScanDestination.passkey);
        expect(target.rawValue, code);
        expect(isSecretPayload(code), isTrue);
      }
    });

    test('routes structured codes to their handlers', () {
      final cases = <String, ScanDestination>{
        r'LPA:1$smdp.example.com$ABC': ScanDestination.esim,
        'BEGIN:VCARD\nFN:John\nTEL:123\nEND:VCARD': ScanDestination.contact,
        'BEGIN:VEVENT\nDTSTART:20261225\nEND:VEVENT': ScanDestination.event,
        'tel:+6512345678': ScanDestination.phone,
        'SMSTO:+6512345678:hi': ScanDestination.sms,
        'mailto:hi@example.com': ScanDestination.email,
        'geo:1.28,103.86': ScanDestination.map,
        '4006381333931': ScanDestination.product,
        'M1DESMARAIS/LUC       EABC123 YULFRAAC 0834 326J001A0025 100':
            ScanDestination.boardingPass,
        '01,10,033001900111,12345678,100.00,20231201,1234,AB':
            ScanDestination.invoice,
        'SF1234567890123': ScanDestination.text,
      };
      cases.forEach((code, destination) {
        expect(resolveScanTarget(code).destination, destination, reason: code);
      });
      expect(resolveScanTarget('4006381333931').opensSheet, isTrue);
      expect(resolveScanTarget('tel:123').opensSheet, isFalse);
    });

    test('routes Alipay+ wallet and UnionPay codes to Alipay', () {
      for (final link in <String>[
        'https://qr.paypay.ne.jp/abc',
        'https://qr.kakaopay.com/abc',
        'https://qr.95516.com/00010000/abc',
      ]) {
        expect(resolveScanTarget(link).destination, ScanDestination.alipay);
      }
    });

    test('keeps eSIM codes out of history', () {
      expect(isSecretPayload(r'LPA:1$smdp.example.com$ABC'), isTrue);
    });

    test('keeps text that only resembles a payment code', () {
      expect(
        resolveScanTarget('000201 not a payment').destination,
        ScanDestination.text,
      );
    });

    test('routes Wi-Fi credentials to Wi-Fi', () {
      final target = resolveScanTarget('WIFI:T:WPA;S:Home;P:secret;;');

      expect(target.destination, ScanDestination.wifi);
    });

    test('routes WeChat payment schemes to WeChat', () {
      final target = resolveScanTarget('weixin://wxpay/bizpayurl?pr=example');

      expect(target.destination, ScanDestination.wechat);
      expect(target.uri.scheme, 'weixin');
    });

    test('routes WeChat official account links to WeChat', () {
      final target = resolveScanTarget(
        'https://mp.weixin.qq.com/mp/profile_ext?action=home',
      );

      expect(target.destination, ScanDestination.wechat);
    });

    test('opens official account articles in Chrome', () {
      for (final link in <String>[
        'https://mp.weixin.qq.com/s/AbCdEf',
        'https://mp.weixin.qq.com/s?__biz=MzA&mid=1',
      ]) {
        expect(resolveScanTarget(link).destination, ScanDestination.web);
      }
    });

    test('routes Mini Program URL Links to WeChat', () {
      final target = resolveScanTarget('https://wxaurl.cn/example');

      expect(target.destination, ScanDestination.wechat);
    });

    test('routes Alipay payment links to Alipay', () {
      final target = resolveScanTarget('https://qr.alipay.com/example');

      expect(target.destination, ScanDestination.alipay);
    });

    test('routes every Alipay host to Alipay instead of Chrome', () {
      for (final link in <String>[
        'https://ur.alipay.com/abc',
        'https://ds.alipay.com/?scheme=alipays%3A%2F%2Fx',
        'https://render.alipay.com/p/s/i',
      ]) {
        expect(resolveScanTarget(link).destination, ScanDestination.alipay);
      }
      expect(
        resolveScanTarget('https://notalipay.com/x').destination,
        ScanDestination.web,
      );
    });
  });

  group('buildAlipayRoute', () {
    test('passes a generic payment payload to the Alipay QR route', () {
      final route = buildAlipayRoute('000201 test&value');

      expect(route.scheme, 'alipays');
      expect(route.queryParameters['appId'], '10000007');
      expect(route.queryParameters['actionType'], 'route');
      expect(route.queryParameters['qrcode'], '000201 test&value');
    });

    test('keeps an existing Alipay scheme unchanged', () {
      const value = 'alipays://platformapi/startapp?appId=123';

      expect(buildAlipayRoute(value).toString(), value);
    });
  });

  group('shouldOpenWeChatScanner', () {
    test('recognizes official account QR links', () {
      final shouldOpen = shouldOpenWeChatScanner(
        Uri.parse('https://weixin.qq.com/r/bjh8ZLjE7_WQrfwH9218'),
      );

      expect(shouldOpen, isTrue);
    });

    test('does not intercept existing WeChat schemes', () {
      final shouldOpen = shouldOpenWeChatScanner(
        Uri.parse('weixin://wxpay/bizpayurl?pr=example'),
      );

      expect(shouldOpen, isFalse);
    });

    test('does not intercept Mini Program schemes', () {
      final shouldOpen = shouldOpenWeChatScanner(
        Uri.parse('weixin://dl/business/?t=example'),
      );

      expect(shouldOpen, isFalse);
    });

    test('does not intercept Mini Program URL Links', () {
      final shouldOpen = shouldOpenWeChatScanner(
        Uri.parse('https://wxaurl.cn/example'),
      );

      expect(shouldOpen, isFalse);
    });

    test('opens the scanner for other WeChat schemes', () {
      final shouldOpen = shouldOpenWeChatScanner(
        Uri.parse('weixin://contacts/profile/example'),
      );

      expect(shouldOpen, isTrue);
    });
  });
}
