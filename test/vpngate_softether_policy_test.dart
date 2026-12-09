import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/core/vpngate_catalog.dart';
import 'package:click2ray/core/vpngate_softether_policy.dart';

VpnGateServer server({
  String ip = '203.0.113.10',
  int tcpPort = 443,
  bool udpAdvertised = false,
}) =>
    VpnGateServer(
      hostName: 'relay.example',
      ip: ip,
      score: 100,
      pingMs: 30,
      speedBytesPerSecond: 1000000,
      country: 'Test',
      countryCode: 'TST',
      sessions: 1,
      uptimeSeconds: 1000,
      totalUsers: 10,
      totalTrafficBytes: 1000,
      logPolicy: '',
      operator: '',
      message: '',
      openVpnConfig: '',
      softEtherTcpPort: tcpPort,
      softEtherUdpAdvertised: udpAdvertised,
    );

void main() {
  group('VPN Gate SoftEther TCP policy', () {
    test('accepts a relay with a published TCP port', () {
      expect(VpnGateSoftEtherPolicy.isEligible(server(tcpPort: 5555)), isTrue);
      expect(VpnGateSoftEtherPolicy.tcpPort(server(tcpPort: 5555)), 5555);
    });

    test('does not infer an RUDP port from a generic UDP flag', () {
      final relay = server(tcpPort: 0, udpAdvertised: true);
      expect(VpnGateSoftEtherPolicy.isEligible(relay), isFalse);
      expect(VpnGateSoftEtherPolicy.tcpPort(relay), isNull);
    });

    test('rejects invalid and private relay addresses', () {
      for (final ip in ['not-an-ip', '10.0.0.2', '192.168.1.5', '127.0.0.1']) {
        expect(
          VpnGateSoftEtherPolicy.isEligible(server(ip: ip, tcpPort: 443)),
          isFalse,
          reason: ip,
        );
      }
    });

    test('rejects out-of-range TCP ports', () {
      expect(VpnGateSoftEtherPolicy.isEligible(server(tcpPort: -1)), isFalse);
      expect(VpnGateSoftEtherPolicy.isEligible(server(tcpPort: 65536)), isFalse);
    });
  });
}
