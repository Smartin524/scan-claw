import 'package:flutter/services.dart';

typedef SharedImageHandler = Future<void> Function(String path);

/// Receives images shared to the Android app and releases their temporary copy.
class SharedImageReceiver {
  static const MethodChannel _channel = MethodChannel(
    'com.saomaxia.saomaxia/shared_image',
  );

  SharedImageHandler? _handler;

  void listen(SharedImageHandler handler) {
    _handler = handler;
    _channel.setMethodCallHandler((MethodCall call) async {
      if (call.method != 'sharedImage' || call.arguments is! String) return;
      await _handler?.call(call.arguments as String);
    });
  }

  Future<String?> takeInitialImage() {
    return _channel.invokeMethod<String>('takeInitialSharedImage');
  }

  Future<void> release(String path) async {
    await _channel.invokeMethod<bool>('releaseSharedImage', <String, String>{
      'path': path,
    });
  }

  void dispose() {
    _handler = null;
    _channel.setMethodCallHandler(null);
  }
}
