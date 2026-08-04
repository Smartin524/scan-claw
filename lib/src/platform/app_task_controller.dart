import 'package:flutter/services.dart';

abstract final class AppTaskController {
  static const MethodChannel _channel = MethodChannel(
    'com.saomaxia.saomaxia/app_task',
  );

  /// Finishes only the scanner activity, leaving the launched target untouched.
  static Future<void> finish() async {
    try {
      await _channel.invokeMethod<void>('finishActivity');
    } on MissingPluginException {
      await SystemNavigator.pop();
    } on PlatformException {
      await SystemNavigator.pop();
    }
  }
}
