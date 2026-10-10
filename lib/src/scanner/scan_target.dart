import 'wifi_payload.dart';

enum ScanDestination { chrome, wechat, alipay, wifi, text }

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
    ScanDestination.text => '文本',
  };

  String get actionLabel => switch (destination) {
    ScanDestination.wifi => '连接 Wi-Fi',
    ScanDestination.text => '查看文本',
    _ => '用$destinationLabel打开',
  };
}

/// Resolves a QR payload to a deliberately small set of trusted destinations.
///
/// WeChat and Alipay payment links are routed to their own apps. Ordinary web
/// links stay in Chrome. Wi-Fi credentials are offered to the system, generic
/// EMVCo payment codes go to Alipay, and any other text is shown in the app.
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
    destination:
        _isEmvPaymentCode(value)
            ? ScanDestination.alipay
            : ScanDestination.text,
  );
}

/// EMVCo merchant-presented payment codes (UnionPay and others) start with the
/// payload format indicator `000201`.
bool _isEmvPaymentCode(String value) => value.startsWith('000201');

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
      host.endsWith('.alipay.com');
}

bool _looksLikeDomain(String value) {
  if (value.isEmpty || value.contains(RegExp(r'\s'))) {
    return false;
  }

  final candidate = Uri.tryParse('https://$value');
  final host = candidate?.host ?? '';
  return host.contains('.') && !host.startsWith('.') && !host.endsWith('.');
}
