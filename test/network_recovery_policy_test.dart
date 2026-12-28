import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/core/network_recovery_policy.dart';

void main() {
  group('NetworkRecoveryPolicy', () {
    test('remembers outage when engine drops after an armed session', () {
      expect(
        NetworkRecoveryPolicy.shouldRememberOutage(
          sessionRecoveryArmed: true,
          tunnelConnected: false,
          manualDisconnectRequested: false,
        ),
        isTrue,
      );
    });

    test('does not arm recovery after user disconnect', () {
      expect(
        NetworkRecoveryPolicy.shouldRememberOutage(
          sessionRecoveryArmed: true,
          tunnelConnected: false,
          manualDisconnectRequested: true,
        ),
        isFalse,
      );
    });

    test('does not remember an outage without an active session', () {
      expect(
        NetworkRecoveryPolicy.shouldRememberOutage(
          sessionRecoveryArmed: false,
          tunnelConnected: false,
          manualDisconnectRequested: false,
        ),
        isFalse,
      );
    });

    test('recovers when the same network returns after an outage', () {
      expect(
        NetworkRecoveryPolicy.shouldRecover(
          previousSignature: 'wifi',
          nextSignature: 'wifi',
          outageObserved: true,
          tunnelConnected: true,
          autoReconnectEnabled: true,
          manualDisconnectRequested: false,
          recoveryInProgress: false,
          openVpnOwnsTunnel: false,
        ),
        isTrue,
      );
    });

    test('does not recover for an unchanged network without an outage', () {
      expect(
        NetworkRecoveryPolicy.shouldRecover(
          previousSignature: 'wifi',
          nextSignature: 'wifi',
          outageObserved: false,
          tunnelConnected: true,
          autoReconnectEnabled: true,
          manualDisconnectRequested: false,
          recoveryInProgress: false,
          openVpnOwnsTunnel: false,
        ),
        isFalse,
      );
    });

    test('does not recover after a user-initiated disconnect', () {
      expect(
        NetworkRecoveryPolicy.shouldRecover(
          previousSignature: 'wifi',
          nextSignature: 'wifi',
          outageObserved: true,
          tunnelConnected: true,
          autoReconnectEnabled: true,
          manualDisconnectRequested: true,
          recoveryInProgress: false,
          openVpnOwnsTunnel: false,
        ),
        isFalse,
      );
    });

    test('leaves OpenVPN recovery to its own engine', () {
      expect(
        NetworkRecoveryPolicy.shouldRecover(
          previousSignature: 'wifi',
          nextSignature: 'mobile',
          outageObserved: false,
          tunnelConnected: true,
          autoReconnectEnabled: true,
          manualDisconnectRequested: false,
          recoveryInProgress: false,
          openVpnOwnsTunnel: true,
        ),
        isFalse,
      );
    });

    test('recovers when network type changes during an active session', () {
      expect(
        NetworkRecoveryPolicy.shouldRecover(
          previousSignature: 'wifi',
          nextSignature: 'mobile',
          outageObserved: false,
          tunnelConnected: true,
          autoReconnectEnabled: true,
          manualDisconnectRequested: false,
          recoveryInProgress: false,
          openVpnOwnsTunnel: false,
        ),
        isTrue,
      );
    });
  });
}
