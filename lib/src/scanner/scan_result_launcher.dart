import 'dart:io';

import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'scan_target.dart';

enum LaunchOutcome { chrome, externalBrowser, failed }

class ScanResultLauncher {
  const ScanResultLauncher();

  static const _chromePackage = 'com.android.chrome';

  Future<LaunchOutcome> open(String rawValue) async {
    final target = resolveScanTarget(rawValue);

    if (Platform.isAndroid) {
      try {
        await AndroidIntent(
          action: 'android.intent.action.VIEW',
          category: 'android.intent.category.BROWSABLE',
          data: target.uri.toString(),
          package: _chromePackage,
        ).launch();
        return LaunchOutcome.chrome;
      } on PlatformException {
        // Chrome may not be installed or may be disabled on some ColorOS ROMs.
      }
    }

    try {
      final launched = await launchUrl(
        target.uri,
        mode: LaunchMode.externalApplication,
      );
      return launched ? LaunchOutcome.externalBrowser : LaunchOutcome.failed;
    } on PlatformException {
      return LaunchOutcome.failed;
    }
  }
}
