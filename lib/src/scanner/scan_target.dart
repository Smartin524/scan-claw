import 'code_details.dart';
import 'wifi_payload.dart';

enum ScanDestination {
  web,
  wechat,
  alipay,
  wifi,
  authenticator,
  passkey,
  esim,
  contact,
  event,
  phone,
  sms,
  email,
  map,
  product,
  boardingPass,
  invoice,
  text,
}

class ScanTarget {
  const ScanTarget({
    required this.rawValue,
    required this.uri,
    required this.destination,
  });

  final String rawValue;
  final Uri uri;
  final ScanDestination destination;

  String get destinationLabel => switch (destination) {
    ScanDestination.web => '网页',
    ScanDestination.wechat => '微信',
    ScanDestination.alipay => '支付宝',
    ScanDestination.wifi => 'Wi-Fi',
    ScanDestination.authenticator => '验证器',
    ScanDestination.passkey => '通行密钥',
    ScanDestination.esim => 'eSIM',
    ScanDestination.contact => '联系人',
    ScanDestination.event => '日程',
    ScanDestination.phone => '电话',
    ScanDestination.sms => '短信',
    ScanDestination.email => '邮件',
    ScanDestination.map => '地图',
    ScanDestination.product => '商品',
    ScanDestination.boardingPass => '登机牌',
    ScanDestination.invoice => '发票',
    ScanDestination.text => '文本',
  };

  String get actionLabel => switch (destination) {
    ScanDestination.web => '打开链接',
    ScanDestination.wifi => '连接 Wi-Fi',
    ScanDestination.authenticator => '添加到验证器',
    ScanDestination.passkey => '用通行密钥登录',
    ScanDestination.esim => '添加 eSIM',
    ScanDestination.contact => '添加联系人',
    ScanDestination.event => '添加日程',
    ScanDestination.phone => '拨打电话',
    ScanDestination.sms => '发短信',
    ScanDestination.email => '写邮件',
    ScanDestination.map => '在地图中查看',
    ScanDestination.product => '搜索商品',
    ScanDestination.boardingPass => '查看登机牌',
    ScanDestination.invoice => '查看发票',
    ScanDestination.text => '查看文本',
    _ => '用$destinationLabel打开',
  };

  /// Shown in an in-app sheet instead of being handed to another app.
  bool get opensSheet => const <ScanDestination>{
    ScanDestination.text,
    ScanDestination.product,
    ScanDestination.boardingPass,
    ScanDestination.invoice,
    ScanDestination.esim,
  }.contains(destination);
}

/// Resolves a code payload to a deliberately small set of trusted destinations.
///
/// WeChat and Alipay links go to their own apps; payment codes from Southeast
/// Asia, Japan and Korea go to Alipay for Alipay+ payment. Contacts, events,
/// phone/SMS/e-mail/map links, Wi-Fi, authenticator and passkey codes go to the
/// matching system app. Product codes, boarding passes, invoices, eSIM codes
/// and other text open an in-app sheet. Web links open the installed app for
/// the site when there is one, otherwise a browser.
ScanTarget resolveScanTarget(String rawValue) {
  final value = rawValue.trim();
  final searchUri = Uri.https('www.google.com', '/search', <String, String>{
    'q': value,
  });
  ScanTarget target(ScanDestination destination, [Uri? uri]) => ScanTarget(
    rawValue: value,
    uri: uri ?? searchUri,
    destination: destination,
  );

  if (isWifiPayload(value)) return target(ScanDestination.wifi);
  if (isPasskeyPayload(value)) return target(ScanDestination.passkey);
  if (isAuthenticatorPayload(value)) {
    return target(ScanDestination.authenticator, Uri.parse(value));
  }
  if (parseEsim(value) != null) return target(ScanDestination.esim);
  if (parseContact(value) != null) return target(ScanDestination.contact);
  if (parseEvent(value) != null) return target(ScanDestination.event);
  if (parseCommunication(value) case final communication?) {
    return target(switch (communication.kind) {
      CommunicationKind.phone => ScanDestination.phone,
      CommunicationKind.sms => ScanDestination.sms,
      CommunicationKind.email => ScanDestination.email,
      CommunicationKind.map => ScanDestination.map,
    }, communication.uri);
  }
  if (parseBoardingPass(value) != null) {
    return target(ScanDestination.boardingPass);
  }
  if (parseInvoice(value) != null) return target(ScanDestination.invoice);

  // Checked before URLs and domains: amounts such as "39.85" can make a payment
  // payload look like a domain name.
  if (_isPaymentPayload(value)) return target(ScanDestination.alipay);
  if (isProductCode(value)) return target(ScanDestination.product);

  final parsed = Uri.tryParse(value);
  if (parsed != null && _isWechatTarget(parsed) && !_isWechatArticle(parsed)) {
    return target(ScanDestination.wechat, parsed);
  }
  if (parsed != null && _isAlipayTarget(parsed)) {
    return target(ScanDestination.alipay, parsed);
  }
  if (parsed != null &&
      (parsed.scheme == 'http' || parsed.scheme == 'https') &&
      parsed.host.isNotEmpty) {
    return target(ScanDestination.web, parsed);
  }
  if (_looksLikeDomain(value)) {
    return target(ScanDestination.web, Uri.parse('https://$value'));
  }
  return target(ScanDestination.text);
}

/// Codes that carry secrets: never stored in history, copied or searched.
bool isSecretPayload(String value) =>
    isAuthenticatorPayload(value) ||
    isPasskeyPayload(value) ||
    // One-time eSIM activation codes are copied on request, but not kept.
    parseEsim(value) != null;

/// Cross-device passkey sign-in codes (FIDO hybrid transport) shown by desktop
/// browsers. QR alphanumeric mode uppercases the scheme, so match either case.
bool isPasskeyPayload(String value) => value.toUpperCase().startsWith('FIDO:/');

/// Two-factor account setup codes. They carry a secret, so they are handed only
/// to an installed authenticator app and never stored, copied or searched.
bool isAuthenticatorPayload(String value) {
  final scheme = Uri.tryParse(value)?.scheme.toLowerCase();
  return scheme == 'otpauth' || // TOTP/HOTP, used by most services
      scheme == 'otpauth-migration' || // Google Authenticator export
      scheme == 'phonefactor'; // Microsoft work or school accounts
}

/// EMVCo merchant-presented codes (DuitNow, SGQR/PayNow, UnionPay, ...) open
/// with the payload format indicator tag `00` and close with the `63` CRC tag.
final RegExp _emvPayload = RegExp(r'^0002\d{2}.*6304[0-9A-Fa-f]{4}$');

bool _isPaymentPayload(String value) =>
    _emvPayload.hasMatch(value) || value.startsWith('NETSQPAY');

bool _isWechatTarget(Uri uri) {
  final scheme = uri.scheme.toLowerCase();
  final host = uri.host.toLowerCase();
  return scheme == 'weixin' ||
      scheme == 'wxp' ||
      host == 'weixin.qq.com' ||
      host.endsWith('.weixin.qq.com') ||
      host == 'u.wechat.com' ||
      host.endsWith('.u.wechat.com') ||
      host == 'wxaurl.cn' ||
      host.endsWith('.wxaurl.cn') ||
      host == 'wx.tenpay.com' ||
      host.endsWith('.wx.tenpay.com') ||
      host == 'payapp.weixin.qq.com';
}

/// Official account articles read fine in a browser, so they skip WeChat Scan.
bool _isWechatArticle(Uri uri) =>
    uri.host.toLowerCase() == 'mp.weixin.qq.com' &&
    (uri.path == '/s' || uri.path.startsWith('/s/'));

/// Merchant codes from wallets that accept Alipay+, plus UnionPay codes, which
/// Alipay can also pay.
const Set<String> _alipayPlusHosts = <String>{
  'qr.tngdigital.com.my', // Touch 'n Go (Malaysia)
  'qr.paypay.ne.jp', // PayPay (Japan)
  'qr.kakaopay.com', // Kakao Pay (Korea)
  'qr.95516.com', // UnionPay
};

bool _isAlipayTarget(Uri uri) {
  final scheme = uri.scheme.toLowerCase();
  final host = uri.host.toLowerCase();
  // Any Alipay host (qr., ur., ds., render., ...) goes straight to Alipay;
  // in Chrome these pages would only ask to open Alipay first.
  return scheme == 'alipays' ||
      host == 'alipay.com' ||
      host.endsWith('.alipay.com') ||
      _alipayPlusHosts.contains(host);
}

bool _looksLikeDomain(String value) {
  if (value.isEmpty || value.contains(RegExp(r'\s'))) {
    return false;
  }

  final candidate = Uri.tryParse('https://$value');
  final host = candidate?.host ?? '';
  return host.contains('.') && !host.startsWith('.') && !host.endsWith('.');
}
