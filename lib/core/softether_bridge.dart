import 'package:flutter/services.dart';

class SoftEtherConnectionEvent {
  const SoftEtherConnectionEvent({
    required this.state,
    required this.assignedIp,
  });

  final String state;
  final String assignedIp;

  bool get isConnected => state == 'CONNECTED';
  bool get isDisconnected => state == 'DISCONNECTED' || state == 'ERROR';
  bool get isConnecting => const {
        'CONNECTING',
        'TLS_HANDSHAKE',
        'PROTOCOL_HANDSHAKE',
        'AUTHENTICATING',
        'SESSION_SETUP',
      }.contains(state);

  factory SoftEtherConnectionEvent.fromPlatform(Object? value) {
    if (value is! Map) {
      throw const FormatException('SoftEther event payload is not a map.');
    }
    final state = value['state'];
    final assignedIp = value['assignedIp'];
    if (state is! String || assignedIp is! String) {
      throw const FormatException('SoftEther event payload is incomplete.');
    }
    return SoftEtherConnectionEvent(state: state, assignedIp: assignedIp);
  }
}

class SoftEtherBridge {
  SoftEtherBridge._();

  static const MethodChannel _methods = MethodChannel('click2ray/softether');
  static const EventChannel _events =
      EventChannel('click2ray/softether_events');

  static Stream<SoftEtherConnectionEvent>? _eventStream;

  static Stream<SoftEtherConnectionEvent> get events =>
      _eventStream ??= _events
          .receiveBroadcastStream()
          .map(SoftEtherConnectionEvent.fromPlatform);

  static Future<bool> start({
    required String host,
    required int port,
    String country = '',
  }) async {
    return await _methods.invokeMethod<bool>('start', {
          'host': host,
          'port': port,
          'country': country,
        }) ??
        false;
  }

  static Future<void> stop() => _methods.invokeMethod<void>('stop');

  static Future<SoftEtherConnectionEvent> status() async {
    final value = await _methods.invokeMethod<Object?>('status');
    return SoftEtherConnectionEvent.fromPlatform(value);
  }
}
