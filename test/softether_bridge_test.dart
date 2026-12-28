import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/core/softether_bridge.dart';

void main() {
  group('SoftEtherConnectionEvent', () {
    test('parses connected state and assigned IP', () {
      final event = SoftEtherConnectionEvent.fromPlatform({
        'state': 'CONNECTED',
        'assignedIp': '10.21.0.2',
      });

      expect(event.isConnected, isTrue);
      expect(event.isDisconnected, isFalse);
      expect(event.isConnecting, isFalse);
      expect(event.assignedIp, '10.21.0.2');
    });

    test('recognizes intermediate handshake states', () {
      for (final state in [
        'CONNECTING',
        'TLS_HANDSHAKE',
        'PROTOCOL_HANDSHAKE',
        'AUTHENTICATING',
        'SESSION_SETUP',
      ]) {
        final event = SoftEtherConnectionEvent.fromPlatform({
          'state': state,
          'assignedIp': '',
        });
        expect(event.isConnecting, isTrue, reason: state);
      }
    });

    test('treats error as a terminal disconnected state', () {
      final event = SoftEtherConnectionEvent.fromPlatform({
        'state': 'ERROR',
        'assignedIp': '',
      });

      expect(event.isDisconnected, isTrue);
    });

    test('rejects malformed platform payloads', () {
      expect(
        () => SoftEtherConnectionEvent.fromPlatform('CONNECTED'),
        throwsFormatException,
      );
      expect(
        () => SoftEtherConnectionEvent.fromPlatform({
          'state': 'CONNECTED',
          'assignedIp': 42,
        }),
        throwsFormatException,
      );
    });
  });
}
