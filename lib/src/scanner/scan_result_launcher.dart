import 'dart:io';

import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'code_details.dart';
import 'scan_target.dart';
import 'wifi_payload.dart';

enum LaunchOutcome { app, browser, failed }

class ScanResultLauncher {
  const ScanResultLauncher();

  static const _chromePackage = 'com.android.chrome';
  static const _wechatPackage = 'com.tencent.mm';
  static const _alipayPackage = 'com.eg.android.AlipayGphone';
  static const _taobaoPackage = 'com.taobao.taobao';
  static const _wifiChannel = MethodChannel('com.saomaxia.saomaxia/wifi');

  // Intent.FLAG_ACTIVITY_REQUIRE_NON_BROWSER (Android 11+).
  static const _requireNonBrowser = 0x00000400;

  Future<LaunchOutcome> open(String rawValue) async {
    final target = resolveScanTarget(rawValue);
    final raw = target.rawValue;

    final LaunchOutcome? outcome = switch (target.destination) {
      // Never hand Wi-Fi credentials to the web search fallback.
      ScanDestination.wifi => await _connectWifi(raw),
      // Secrets go only to the app registered for them, never to web search.
      ScanDestination.authenticator ||
      ScanDestination.passkey => await _openSecretHandler(raw),
      ScanDestination.contact => await _insertContact(raw),
      ScanDestination.event => await _insertEvent(raw),
      ScanDestination.phone => await _intent(
        'android.intent.action.DIAL',
        data: target.uri.toString(),
      ),
      ScanDestination.sms => await _intent(
        'android.intent.action.SENDTO',
        data: target.uri.toString(),
        arguments: <String, Object>{
          if (parseCommunication(raw)?.body case final body?
              when body.isNotEmpty)
            'sms_body': body,
        },
      ),
      ScanDestination.email => await _intent(
        'android.intent.action.SENDTO',
        data: target.uri.toString(),
      ),
      ScanDestination.map => await _intent(
        'android.intent.action.VIEW',
        data: target.uri.toString(),
      ),
      ScanDestination.web => await openWeb(target.uri),
      ScanDestination.wechat => await _openWeChat(target),
      // Text reaches here only when the user picks "open with Alipay".
      ScanDestination.alipay || ScanDestination.text => await _intent(
        'android.intent.action.VIEW',
        category: 'android.intent.category.BROWSABLE',
        data: buildAlipayRoute(raw).toString(),
        package: _alipayPackage,
      ),
      ScanDestination.product ||
      ScanDestination.boardingPass ||
      ScanDestination.invoice ||
      ScanDestination.esim =>
        throw StateError('${target.destination} is shown in an in-app sheet'),
    };
    if (outcome != null) return outcome;

    // Codes with secrets or local actions have no sensible web fallback.
    return switch (target.destination) {
      ScanDestination.wechat ||
      ScanDestination.alipay ||
      ScanDestination.text => _openInBrowser(target.uri),
      _ => LaunchOutcome.failed,
    };
  }

  /// Opens the site's own app when one is installed (Taobao, Xiaohongshu,
  /// WhatsApp, Grab, Google Maps, ...), otherwise Chrome, then any browser.
  Future<LaunchOutcome> openWeb(Uri uri) async {
    if (Platform.isAndroid) {
      final app = await _intent(
        'android.intent.action.VIEW',
        category: 'android.intent.category.BROWSABLE',
        data: uri.toString(),
        flags: const <int>[_requireNonBrowser],
      );
      if (app != null) return app;

      final chrome = await _intent(
        'android.intent.action.VIEW',
        category: 'android.intent.category.BROWSABLE',
        data: uri.toString(),
        package: _chromePackage,
      );
      if (chrome != null) return LaunchOutcome.browser;
    }
    return _openInBrowser(uri);
  }

  /// Searches a product code in Taobao (app first), JD.com or Google.
  Future<LaunchOutcome> searchProduct(ProductStore store, String code) async {
    switch (store) {
      case ProductStore.taobao:
        final app = await _intent(
          'android.intent.action.VIEW',
          data:
              'taobao://s.taobao.com/search?q=${Uri.encodeQueryComponent(code)}',
          package: _taobaoPackage,
        );
        if (app != null) return app;
        return openWeb(
          Uri.https('s.taobao.com', '/search', <String, String>{'q': code}),
        );
      case ProductStore.jd:
        return openWeb(
          Uri.https('so.m.jd.com', '/ware/search.action', <String, String>{
            'keyword': code,
          }),
        );
      case ProductStore.google:
        return openWeb(
          Uri.https('www.google.com', '/search', <String, String>{'q': code}),
        );
    }
  }

  /// Opens the system's eSIM / SIM management screen.
  Future<LaunchOutcome> openSimSettings() async {
    for (final action in <String>[
      'android.settings.MANAGE_ALL_SIM_PROFILES_SETTINGS',
      'android.settings.WIRELESS_SETTINGS',
    ]) {
      if (await _intent(action) != null) return LaunchOutcome.app;
    }
    return LaunchOutcome.failed;
  }

  Future<LaunchOutcome?> _openWeChat(ScanTarget target) {
    if (shouldOpenWeChatScanner(target.uri)) return _openWeChatScanner();
    return _intent(
      'android.intent.action.VIEW',
      category: 'android.intent.category.BROWSABLE',
      data: target.uri.toString(),
      package: _wechatPackage,
    );
  }

  Future<LaunchOutcome?> _insertContact(String raw) {
    final card = parseContact(raw);
    if (card == null) return Future<LaunchOutcome?>.value();
    final notes = <String>[card.url, card.note].where((v) => v.isNotEmpty);
    // ContactsContract.Intents.Insert extras.
    return _intent(
      'android.intent.action.INSERT',
      type: 'vnd.android.cursor.dir/contact',
      arguments: <String, Object>{
        if (card.name.isNotEmpty) 'name': card.name,
        for (final (index, key)
            in const <String>[
              'phone',
              'secondary_phone',
              'tertiary_phone',
            ].indexed)
          if (index < card.phones.length) key: card.phones[index],
        if (card.email.isNotEmpty) 'email': card.email,
        if (card.organization.isNotEmpty) 'company': card.organization,
        if (card.title.isNotEmpty) 'job_title': card.title,
        if (card.address.isNotEmpty) 'postal': card.address,
        if (notes.isNotEmpty) 'notes': notes.join('\n'),
      },
    );
  }

  Future<LaunchOutcome?> _insertEvent(String raw) {
    final event = parseEvent(raw);
    if (event == null) return Future<LaunchOutcome?>.value();
    // CalendarContract extras.
    return _intent(
      'android.intent.action.INSERT',
      data: 'content://com.android.calendar/events',
      arguments: <String, Object>{
        if (event.title.isNotEmpty) 'title': event.title,
        if (event.location.isNotEmpty) 'eventLocation': event.location,
        if (event.description.isNotEmpty) 'description': event.description,
        'beginTime': event.start.millisecondsSinceEpoch,
        if (event.end case final end?) 'endTime': end.millisecondsSinceEpoch,
        'allDay': event.allDay,
      },
    );
  }

  /// Launches an intent; null when no app can handle it.
  Future<LaunchOutcome?> _intent(
    String action, {
    String? data,
    String? type,
    String? category,
    String? package,
    List<int>? flags,
    Map<String, Object>? arguments,
  }) async {
    try {
      await AndroidIntent(
        action: action,
        data: data,
        type: type,
        category: category,
        package: package,
        flags: flags,
        arguments: arguments,
      ).launch();
      return LaunchOutcome.app;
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
      return LaunchOutcome.app;
    } on PlatformException {
      return null;
    }
  }

  /// Lets Android pick the authenticator or passkey service registered for the
  /// scheme, as the system camera does. The raw value is passed unchanged
  /// because scheme matching is case-sensitive (passkey codes use "FIDO:").
  Future<LaunchOutcome?> _openSecretHandler(String data) async {
    try {
      await AndroidIntent(
        action: 'android.intent.action.VIEW',
        data: data,
      ).launch();
      return LaunchOutcome.app;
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
      if (added == true) return LaunchOutcome.app;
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
      return LaunchOutcome.app;
    } on PlatformException {
      return null;
    }
  }

  Future<LaunchOutcome> _openInBrowser(Uri uri) async {
    final webUri =
        uri.scheme == 'http' || uri.scheme == 'https'
            ? uri
            : Uri.https('www.google.com', '/search', <String, String>{
              'q': uri.toString(),
            });
    try {
      final launched = await launchUrl(
        webUri,
        mode: LaunchMode.externalApplication,
      );
      return launched ? LaunchOutcome.browser : LaunchOutcome.failed;
    } on PlatformException {
      return LaunchOutcome.failed;
    }
  }
}

enum ProductStore { taobao, jd, google }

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
