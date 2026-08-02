enum ScanDestination { chrome, wechat, alipay }

class ScanTarget {
  const ScanTarget({
    required this.rawValue,
    required this.uri,
    required this.destination,
    this.isSearch = false,
  });

  final String rawValue;
  final Uri uri;
  final ScanDestination destination;
  final bool isSearch;

  String get destinationLabel => switch (destination) {
    ScanDestination.chrome => 'Chrome',
    ScanDestination.wechat => '微信',
    ScanDestination.alipay => '支付宝',
  };
}

/// Resolves a QR payload to a deliberately small set of trusted destinations.
///
/// WeChat and Alipay payment links are routed to their own apps. Ordinary web
/// links stay in Chrome. Non-web or otherwise unclassified payloads are handed
/// to Alipay as the preferred universal QR handler.
ScanTarget resolveScanTarget(String rawValue) {
  final value = rawValue.trim();
  final parsed = Uri.tryParse(value);

  if (parsed != null && _isWechatTarget(parsed)) {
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
    uri: Uri.https('www.google.com', '/search', <String, String>{'q': value}),
    destination: ScanDestination.alipay,
    isSearch: true,
  );
}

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

bool _isAlipayTarget(Uri uri) {
  final scheme = uri.scheme.toLowerCase();
  final host = uri.host.toLowerCase();
  return scheme == 'alipays' ||
      host == 'qr.alipay.com' ||
      host.endsWith('.qr.alipay.com') ||
      host == 'render.alipay.com';
}

bool _looksLikeDomain(String value) {
  if (value.isEmpty || value.contains(RegExp(r'\s'))) {
    return false;
  }

  final candidate = Uri.tryParse('https://$value');
  final host = candidate?.host ?? '';
  return host.contains('.') && !host.startsWith('.') && !host.endsWith('.');
}
