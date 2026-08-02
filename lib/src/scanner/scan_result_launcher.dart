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
    final (package, data, outcome) = switch (target.destination) {
      ScanDestination.wechat => (
        _wechatPackage,
        buildWeChatRoute(target.uri),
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

Uri buildWeChatRoute(Uri uri) {
  final host = uri.host.toLowerCase();
  final pathSegments = uri.pathSegments;
  if ((uri.scheme == 'http' || uri.scheme == 'https') &&
      host == 'weixin.qq.com' &&
      pathSegments.length == 2 &&
      pathSegments.first == 'r') {
    return Uri(scheme: 'weixin', host: 'qr', path: '/${pathSegments.last}');
  }
  return uri;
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
