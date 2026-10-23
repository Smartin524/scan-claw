import 'wifi_payload.dart';

enum ScanDestination {
  chrome,
  wechat,
  alipay,
  wifi,
  authenticator,
  passkey,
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
    ScanDestination.chrome => 'Chrome',
    ScanDestination.wechat => '微信',
    ScanDestination.alipay => '支付宝',
    ScanDestination.wifi => 'Wi-Fi',
    ScanDestination.authenticator => '验证器',
    ScanDestination.passkey => '通行密钥',
    ScanDestination.text => '文本',
  };

  String get actionLabel => switch (destination) {
    ScanDestination.wifi => '连接 Wi-Fi',
    ScanDestination.authenticator => '添加到验证器',
    ScanDestination.passkey => '用通行密钥登录',
    ScanDestination.text => '查看文本',
    _ => '用$destinationLabel打开',
  };
}

/// Resolves a QR payload to a deliberately small set of trusted destinations.
///
/// WeChat and Alipay payment links are routed to their own apps. Ordinary web
/// links stay in Chrome. Wi-Fi credentials are offered to the system, Southeast
/// Asian merchant codes (DuitNow, SGQR/PayNow, NETS, Touch 'n Go) go to Alipay
/// for Alipay+ payment, and any other text is shown in the app.
ScanTarget resolveScanTarget(String rawValue) {
  final value = rawValue.trim();
  final searchUri = Uri.https('www.google.com', '/search', <String, String>{
    'q': value,
  });

  if (isWifiPayload(value)) {
    return ScanTarget(
      rawValue: value,
      uri: searchUri,
      destination: ScanDestination.wifi,
    );
  }

  if (isPasskeyPayload(value)) {
    return ScanTarget(
      rawValue: value,
      uri: searchUri,
      destination: ScanDestination.passkey,
    );
  }

  if (isAuthenticatorPayload(value)) {
    return ScanTarget(
      rawValue: value,
      uri: Uri.parse(value),
      destination: ScanDestination.authenticator,
    );
  }

  // Checked before URLs and domains: amounts such as "39.85" can make a payment
  // payload look like a domain name.
  if (_isPaymentPayload(value)) {
    return ScanTarget(
      rawValue: value,
      uri: searchUri,
      destination: ScanDestination.alipay,
    );
  }

  final parsed = Uri.tryParse(value);

  if (parsed != null && _isWechatTarget(parsed) && !_isWechatArticle(parsed)) {
    return ScanTarget(
      rawValue: value,
      uri: parsed,
      destination: ScanDestination.wechat,
    );
  }

  if (parsed != null && _isAlipayTarget(parsed)) {
    return ScanTarget(
      rawValue: value,
      uri: parsed,
      destination: ScanDestination.alipay,
    );
  }

  if (parsed != null &&
      (parsed.scheme == 'http' || parsed.scheme == 'https') &&
      parsed.host.isNotEmpty) {
    return ScanTarget(
      rawValue: value,
      uri: parsed,
      destination: ScanDestination.chrome,
    );
  }

  if (_looksLikeDomain(value)) {
    return ScanTarget(
      rawValue: value,
      uri: Uri.parse('https://$value'),
      destination: ScanDestination.chrome,
    );
  }

  return ScanTarget(
    rawValue: value,
    uri: searchUri,
    destination: ScanDestination.text,
  );
}

/// Codes that carry secrets: never stored in history, copied or searched.
bool isSecretPayload(String value) =>
    isAuthenticatorPayload(value) || isPasskeyPayload(value);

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

bool _isAlipayTarget(Uri uri) {
  final scheme = uri.scheme.toLowerCase();
  final host = uri.host.toLowerCase();
  // Any Alipay host (qr., ur., ds., render., ...) goes straight to Alipay;
  // in Chrome these pages would only ask to open Alipay first.
  return scheme == 'alipays' ||
      host == 'alipay.com' ||
      host.endsWith('.alipay.com') ||
      // Touch 'n Go merchant codes are payable with Alipay+.
      host == 'qr.tngdigital.com.my';
}

bool _looksLikeDomain(String value) {
  if (value.isEmpty || value.contains(RegExp(r'\s'))) {
    return false;
  }

  final candidate = Uri.tryParse('https://$value');
  final host = candidate?.host ?? '';
  return host.contains('.') && !host.startsWith('.') && !host.endsWith('.');
}
