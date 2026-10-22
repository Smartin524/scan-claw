import 'dart:io';

import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'scan_target.dart';
import 'wifi_payload.dart';

enum LaunchOutcome {
  chrome,
  externalBrowser,
  wechat,
  alipay,
  wifi,
  authenticator,
  failed,
}

class ScanResultLauncher {
  const ScanResultLauncher();

  static const _chromePackage = 'com.android.chrome';
  static const _wechatPackage = 'com.tencent.mm';
  static const _alipayPackage = 'com.eg.android.AlipayGphone';
  static const _wifiChannel = MethodChannel('com.saomaxia.saomaxia/wifi');

  Future<LaunchOutcome> open(String rawValue) async {
    final target = resolveScanTarget(rawValue);

    // Never hand Wi-Fi credentials to the web search fallback.
    if (target.destination == ScanDestination.wifi) {
      return await _connectWifi(target.rawValue) ?? LaunchOutcome.failed;
    }
    // Account secrets go only to an authenticator app, never to web search.
    if (target.destination == ScanDestination.authenticator) {
      return await _openAuthenticator(target.uri) ?? LaunchOutcome.failed;
    }

    if (Platform.isAndroid) {
      final appOutcome = await _openAndroidApp(target);
      if (appOutcome != null) return appOutcome;
    }

    return _openWebFallback(target);
  }

  Future<LaunchOutcome?> _openAndroidApp(ScanTarget target) async {
    if (target.destination == ScanDestination.wechat &&
        shouldOpenWeChatScanner(target.uri)) {
      return _openWeChatScanner();
    }

    final (package, data, outcome) = switch (target.destination) {
      ScanDestination.wechat => (
        _wechatPackage,
        target.uri,
        LaunchOutcome.wechat,
      ),
      ScanDestination.alipay || ScanDestination.text => (
        _alipayPackage,
        buildAlipayRoute(target.rawValue),
        LaunchOutcome.alipay,
      ),
      ScanDestination.chrome => (
        _chromePackage,
        target.uri,
        LaunchOutcome.chrome,
      ),
      ScanDestination.wifi || ScanDestination.authenticator =>
        throw StateError('${target.destination} is handled by open'),
    };

    try {
      await AndroidIntent(
        action: 'android.intent.action.VIEW',
        category: 'android.intent.category.BROWSABLE',
        data: data.toString(),
        package: package,
      ).launch();
      return outcome;
    } on PlatformException {
      return null;
    }
  }

  Future<LaunchOutcome?> _openWeChatScanner() async {
    try {
      await const AndroidIntent(
        action: 'com.tencent.mm.ui.ShortCutDispatchAction',
        package: _wechatPackage,
        arguments: <String, String>{
          'LauncherUI.Shortcut.LaunchType': 'launch_type_scan_qrcode',
        },
      ).launch();
      return LaunchOutcome.wechat;
    } on PlatformException {
      return null;
    }
  }

  /// Lets Android pick the installed authenticator registered for the scheme,
  /// as the system camera does.
  Future<LaunchOutcome?> _openAuthenticator(Uri uri) async {
    try {
      await AndroidIntent(
        action: 'android.intent.action.VIEW',
        data: uri.toString(),
      ).launch();
      return LaunchOutcome.authenticator;
    } on PlatformException {
      return null;
    }
  }

  Future<LaunchOutcome?> _connectWifi(String rawValue) async {
    final wifi = parseWifiPayload(rawValue);
    if (wifi == null) return null;

    try {
      final added = await _wifiChannel
          .invokeMethod<bool>('addNetwork', <String, Object>{
            'ssid': wifi.ssid,
            'password': wifi.password,
            'security': wifi.security,
            'hidden': wifi.hidden,
          });
      if (added == true) return LaunchOutcome.wifi;
    } on PlatformException {
      // Fall back to the system Wi-Fi list below.
    }

    // Older Android versions or unsupported security types: copy the password
    // and let the user pick the network in the system Wi-Fi list.
    if (wifi.password.isNotEmpty) {
      await Clipboard.setData(ClipboardData(text: wifi.password));
    }
    try {
      await const AndroidIntent(
        action: 'android.settings.WIFI_SETTINGS',
      ).launch();
      return LaunchOutcome.wifi;
    } on PlatformException {
      return null;
    }
  }

  Future<LaunchOutcome> _openWebFallback(ScanTarget target) async {
    final fallbackUri =
        target.uri.scheme == 'http' || target.uri.scheme == 'https'
            ? target.uri
            : Uri.https('www.google.com', '/search', <String, String>{
              'q': target.rawValue,
            });

    try {
      final launched = await launchUrl(
        fallbackUri,
        mode: LaunchMode.externalApplication,
      );
      return launched ? LaunchOutcome.externalBrowser : LaunchOutcome.failed;
    } on PlatformException {
      return LaunchOutcome.failed;
    }
  }
}

bool shouldOpenWeChatScanner(Uri uri) {
  if (_isDirectWeChatPayment(uri) || _isDirectMiniProgram(uri)) {
    return false;
  }
  return true;
}

bool _isDirectWeChatPayment(Uri uri) {
  final scheme = uri.scheme.toLowerCase();
  final host = uri.host.toLowerCase();
  return scheme == 'wxp' ||
      (scheme == 'weixin' && host == 'wxpay') ||
      host == 'wx.tenpay.com' ||
      host.endsWith('.wx.tenpay.com') ||
      host == 'payapp.weixin.qq.com';
}

bool _isDirectMiniProgram(Uri uri) {
  final scheme = uri.scheme.toLowerCase();
  final host = uri.host.toLowerCase();
  return (scheme == 'weixin' &&
          host == 'dl' &&
          uri.pathSegments.firstOrNull == 'business') ||
      host == 'wxaurl.cn' ||
      host.endsWith('.wxaurl.cn');
}

Uri buildAlipayRoute(String rawValue) {
  final parsed = Uri.tryParse(rawValue);
  if (parsed?.scheme.toLowerCase() == 'alipays') return parsed!;

  return Uri(
    scheme: 'alipays',
    host: 'platformapi',
    path: '/startapp',
    queryParameters: <String, String>{
      'appId': '10000007',
      'actionType': 'route',
      'qrcode': rawValue,
    },
  );
}
