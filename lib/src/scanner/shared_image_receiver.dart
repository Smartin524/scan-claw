import 'package:flutter/services.dart';

/// An image to scan, either shared from another app or captured from the screen.
class SharedImage {
  const SharedImage({required this.path, required this.fromScreen});

  factory SharedImage.fromMessage(Map<Object?, Object?> message) {
    return SharedImage(
      path: message['path']! as String,
      fromScreen: message['fromScreen'] == true,
    );
  }

  final String path;

  /// Captured by the "扫屏幕" tile; shown frozen without starting the camera.
  final bool fromScreen;
}

typedef SharedImageHandler = Future<void> Function(SharedImage image);

/// Receives images shared to the Android app and releases their temporary copy.
class SharedImageReceiver {
  static const MethodChannel _channel = MethodChannel(
    'com.saomaxia.saomaxia/shared_image',
  );

  SharedImageHandler? _handler;

  void listen(SharedImageHandler handler) {
    _handler = handler;
    _channel.setMethodCallHandler((MethodCall call) async {
      if (call.method != 'sharedImage' || call.arguments is! Map) return;
      await _handler?.call(
        SharedImage.fromMessage(call.arguments as Map<Object?, Object?>),
      );
    });
  }

  Future<SharedImage?> takeInitialImage() async {
    final message = await _channel.invokeMapMethod<Object?, Object?>(
      'takeInitialSharedImage',
    );
    return message == null ? null : SharedImage.fromMessage(message);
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
