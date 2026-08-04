import 'package:flutter/services.dart';

abstract final class AppTaskController {
  static const MethodChannel _channel = MethodChannel(
    'com.saomaxia.saomaxia/app_task',
  );

  /// Finishes the Android activity and removes its task from recent apps.
  static Future<void> finishAndRemove() async {
    try {
      await _channel.invokeMethod<void>('finishAndRemoveTask');
    } on MissingPluginException {
      await SystemNavigator.pop();
    } on PlatformException {
      await SystemNavigator.pop();
    }
  }
}
