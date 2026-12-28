import 'dart:async';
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

  /// Starts SoftEther and waits for a terminal tunnel state.
  ///
  /// The native start method only confirms that Android accepted the service
  /// start request; it does not mean the VPN handshake or traffic is ready.
  /// Subscribe before issuing start so a fast state transition cannot be lost.
  static Future<SoftEtherConnectionEvent> connectAndWait({
    required String host,
    required int port,
    String country = '',
    Duration timeout = const Duration(seconds: 45),
  }) async {
    final terminal = Completer<SoftEtherConnectionEvent>();
    final subscription = events.listen(
      (event) {
        if ((event.isConnected || event.isDisconnected) &&
            !terminal.isCompleted) {
          terminal.complete(event);
        }
      },
      onError: (Object error, StackTrace stack) {
        if (!terminal.isCompleted) terminal.completeError(error, stack);
      },
    );

    try {
      final accepted = await start(host: host, port: port, country: country);
      if (!accepted) {
        throw StateError('Android did not accept the SoftEther start request.');
      }
      final event = await terminal.future.timeout(timeout);
      if (!event.isConnected) {
        throw StateError('SoftEther ended in state ${event.state}.');
      }
      return event;
    } on TimeoutException {
      // A timed-out handshake must not leave a background VPN service running.
      try {
        await stop().timeout(const Duration(seconds: 8));
      } catch (_) {
        // Preserve the original timeout; the caller must still treat engine
        // ownership as uncertain until Android reports DISCONNECTED.
      }
      rethrow;
    } finally {
      await subscription.cancel();
    }
  }

  static Future<void> stop() => _methods.invokeMethod<void>('stop');

  static Future<SoftEtherConnectionEvent> status() async {
    final value = await _methods.invokeMethod<Object?>('status');
    return SoftEtherConnectionEvent.fromPlatform(value);
  }
}
