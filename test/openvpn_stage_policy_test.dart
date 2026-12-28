import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/core/openvpn_stage_policy.dart';

void main() {
  group('OpenVpnStagePolicy', () {
    test('keeps an established tunnel active while reconnecting', () {
      for (final stage in ['VPNStage.reconnect', 'VPNStage.no_network', 'VPNStage.paused']) {
        expect(OpenVpnStagePolicy.isRecovering(stage), isTrue);
        expect(
          OpenVpnStagePolicy.keepsEstablishedTunnel(
            wasConnected: true,
            stageIsConnected: false,
            stage: stage,
          ),
          isTrue,
        );
      }
    });

    test('keeps the tunnel during a connecting sub-stage after reconnect', () {
      expect(
        OpenVpnStagePolicy.keepsEstablishedTunnel(
          wasConnected: true,
          wasRecovering: true,
          stageIsConnecting: true,
          stageIsConnected: false,
          stage: 'VPNStage.connecting',
        ),
        isTrue,
      );
    });

    test('does not mark an initial connection as established during recovery', () {
      expect(
        OpenVpnStagePolicy.keepsEstablishedTunnel(
          wasConnected: false,
          stageIsConnected: false,
          stage: 'VPNStage.no_network',
        ),
        isFalse,
      );
    });

    test('terminal failure stages release engine ownership', () {
      for (final stage in ['VPNStage.error', 'VPNStage.auth_failed', 'VPNStage.denied', 'VPNStage.disconnected']) {
        expect(OpenVpnStagePolicy.isTerminal(stage), isTrue);
      }
      expect(OpenVpnStagePolicy.isTerminal('VPNStage.reconnect'), isFalse);
      expect(OpenVpnStagePolicy.isDefinitelyStopped('VPNStage.disconnected'), isTrue);
      expect(OpenVpnStagePolicy.isDefinitelyStopped('VPNStage.error'), isFalse);
      expect(OpenVpnStagePolicy.isDefinitelyStopped('VPNStage.auth_failed'), isFalse);
      expect(OpenVpnStagePolicy.isDefinitelyStopped('VPNStage.denied'), isFalse);
    });

    test('connected and disconnected stages follow the engine state', () {
      expect(
        OpenVpnStagePolicy.keepsEstablishedTunnel(
          wasConnected: false,
          stageIsConnected: true,
          stage: 'VPNStage.connected',
        ),
        isTrue,
      );
      expect(
        OpenVpnStagePolicy.keepsEstablishedTunnel(
          wasConnected: true,
          stageIsConnected: false,
          stage: 'VPNStage.disconnected',
        ),
        isFalse,
      );
    });
  });
}
