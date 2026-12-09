import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/core/vpngate_html_protocols.dart';

void main() {
  group('VpnGateProtocolMetadata', () {
    test('reads SoftEther, SSTP, L2TP and OpenVPN details from the live table', () {
      const html = '''
        <table id="vg_hosts_table_id"><tr><td>layout one</td></tr></table>
        <table id="vg_hosts_table_id"><tr><td>layout two</td></tr></table>
        <table id="vg_hosts_table_id">
          <tr>
            <td>Japan</td>
            <td>relay.opengw.net 8.8.8.8</td>
            <td>12 sessions</td>
            <td>100 Mbps Ping: 20 ms</td>
            <td>TCP: 1768<br>UDP: Supported</td>
            <td><a href="howto_l2tp.aspx">L2TP/IPsec</a></td>
            <td><a href="do_openvpn.aspx?fqdn=relay.opengw.net&ip=8.8.8.8&tcp=1768&udp=1344">OpenVPN</a></td>
            <td><a href="howto_sstp.aspx">MS-SSTP</a><br>SSTP Hostname: relay.opengw.net:1768</td>
            <td>Operator</td>
            <td>12345</td>
          </tr>
        </table>
      ''';

      final result = VpnGateProtocolMetadata.parse(html);
      expect(result, hasLength(1));
      final server = result['8.8.8.8']!;
      expect(server.openVpnTcpPort, 1768);
      expect(server.openVpnUdpPort, 1344);
      expect(server.softEtherTcpPort, 1768);
      expect(server.softEtherUdpAdvertised, isTrue);
      expect(server.supportsSoftEther, isTrue);
      expect(server.l2tpSupported, isTrue);
      expect(server.sstpSupported, isTrue);
      expect(server.sstpPort, 1768);
    });

    test('does not advertise UDP-only SoftEther as a usable TCP engine', () {
      const html = '''
        <table id="vg_hosts_table_id">
          <tr>
            <td>Japan</td><td>udp.opengw.net 9.9.9.9</td><td>1</td><td>Ping: 30 ms</td>
            <td>UDP: Supported</td><td></td>
            <td><a href="do_openvpn.aspx?ip=9.9.9.9&tcp=1194&udp=1195">OpenVPN</a></td>
            <td></td><td>Operator</td><td>10</td>
          </tr>
        </table>
      ''';

      final server = VpnGateProtocolMetadata.parse(html)['9.9.9.9']!;
      expect(server.softEtherTcpPort, 0);
      expect(server.softEtherUdpAdvertised, isTrue);
      expect(server.supportsSoftEther, isFalse);
    });

    test('uses the standard SSTP port when the table omits an explicit port', () {
      const html = '''
        <table id="vg_hosts_table_id">
          <tr>
            <td>Japan</td><td>sstp.opengw.net 8.8.4.4</td><td>1</td><td>Ping: 30 ms</td>
            <td>TCP: 443</td><td></td><td></td>
            <td><a href="howto_sstp.aspx">MS-SSTP</a><br>SSTP Hostname: sstp.opengw.net</td>
            <td>Operator</td><td>10</td>
          </tr>
        </table>
      ''';

      final server = VpnGateProtocolMetadata.parse(html)['8.8.4.4']!;
      expect(server.supportsSstp, isTrue);
      expect(server.sstpPort, 443);
    });

    test('finds relay rows regardless of repeated table-id position', () {
      const html = '''
        <table id="vg_hosts_table_id"><tr><td>layout</td></tr></table>
        <table id="vg_hosts_table_id">
          <tr>
            <td>Japan</td><td>relay.opengw.net 1.1.1.1</td><td>1</td><td>Ping: 30 ms</td>
            <td>TCP: 443</td><td></td>
            <td><a href="do_openvpn.aspx?ip=1.1.1.1&tcp=443&udp=1194">OpenVPN</a></td>
            <td></td><td>Operator</td>
          </tr>
        </table>
      ''';

      final result = VpnGateProtocolMetadata.parse(html);
      expect(result.keys, contains('1.1.1.1'));
    });

    test('returns an empty result when the live server table is absent', () {
      expect(VpnGateProtocolMetadata.parse('<html><body>No table</body></html>'), isEmpty);
    });
  });
}
