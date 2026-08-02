import 'dart:io';

import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'scan_target.dart';

enum LaunchOutcome { chrome, externalBrowser, wechat, alipay, failed }

class ScanResultLauncher {
  const ScanResultLauncher();

  static const _chromePackage = 'com.android.chrome';
  static const _wechatPackage = 'com.tencent.mm';
  static const _alipayPackage = 'com.eg.android.AlipayGphone';

  Future<LaunchOutcome> open(String rawValue) async {
    final target = resolveScanTarget(rawValue);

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
      ScanDestination.alipay => (
        _alipayPackage,
        buildAlipayRoute(target.rawValue),
        LaunchOutcome.alipay,
      ),
      ScanDestination.chrome => (
        _chromePackage,
        target.uri,
        LaunchOutcome.chrome,
      ),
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
