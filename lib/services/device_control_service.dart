import 'dart:io';

import 'package:flutter/services.dart';

class DeviceControlService {
  static const MethodChannel _channel = MethodChannel('pro_video_player/device');

  static void listenPipChanges(void Function(bool isInPip) onChanged) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onPipChanged') {
        final bool active = call.arguments == true;
        onChanged(active);
      }
    });
  }

  static void clearListeners() {
    _channel.setMethodCallHandler(null);
  }

  static Future<bool> isPipAvailable() async {
    if (!Platform.isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>('isPipAvailable');
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> enterPip({int width = 16, int height = 9}) async {
    if (!Platform.isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>('enterPip', {
        'width': width,
        'height': height,
      });
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<double> getBrightness() async {
    if (!Platform.isAndroid) return 0.5;
    try {
      final result = await _channel.invokeMethod<double>('getBrightness');
      return (result ?? 0.5).clamp(0.05, 1.0);
    } catch (_) {
      return 0.5;
    }
  }

  static Future<void> setBrightness(double value) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('setBrightness', {
        'value': value.clamp(0.01, 1.0),
      });
    } catch (_) {}
  }

  static Future<double> getVolume() async {
    if (!Platform.isAndroid) return 0.5;
    try {
      final result = await _channel.invokeMethod<double>('getVolume');
      return (result ?? 0.5).clamp(0.0, 1.0);
    } catch (_) {
      return 0.5;
    }
  }

  static Future<void> setVolume(double value) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('setVolume', {
        'value': value.clamp(0.0, 1.0),
      });
    } catch (_) {}
  }
}
