import 'package:flutter/services.dart';

/// Method-channel bridge to the optional Android Aether SOCKS process.
/// Xray remains the default and production backend.
class AetherBridge {
  AetherBridge._();

  static const MethodChannel _channel = MethodChannel('flutter_v2ray_client');

  static Future<void> start({
    required bool ipv6Enabled,
    bool psiphonEnabled = false,
  }) async {
    final ready = await _channel.invokeMethod<bool>(
      'startAether',
      <String, Object>{
        'ipv6': ipv6Enabled,
        'psiphon': psiphonEnabled,
      },
    );
    if (ready != true) {
      throw StateError('Aether SOCKS5 did not report ready');
    }
  }

  static Future<void> stop() async {
    await _channel.invokeMethod<void>('stopAether');
  }

  static Future<bool> isRunning() async {
    return await _channel.invokeMethod<bool>('aetherStatus') ?? false;
  }

  static Future<String> lastLog() async {
    return await _channel.invokeMethod<String>('aetherLastLog') ?? '';
  }
}