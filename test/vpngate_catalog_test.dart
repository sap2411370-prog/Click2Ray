import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:crypto/crypto.dart';
import 'package:http/testing.dart';
import 'package:click2ray/core/vpngate_catalog.dart';

void main() {
  group('VpnGateCatalog', () {
    test('parses official CSV fields and decodes the OpenVPN profile', () async {
      const config = 'client\nremote relay.example 1194 udp\n';
      final encoded = base64Encode(utf8.encode(config));
      final body = [
        '#vpn_servers',
        'HostName,IP,Score,Ping,Speed,CountryLong,CountryShort,NumVpnSessions,Uptime,TotalUsers,TotalTraffic,LogType,Operator,Message,OpenVPN_ConfigData_Base64',
        'relay-one,8.8.8.8,100,35,2000000,"United, States",US,2,900,20,5000,2weeks,"Operator, One","hello, world",$encoded',
        '',
      ].join('\n');
      final catalog = VpnGateCatalog(client: MockClient(
        (_) async => http.Response(body, 200),
      ));

      final report = await catalog.fetch();
      catalog.close();

      expect(report.servers, hasLength(1));
      final server = report.servers.single;
      expect(server.hostName, 'relay-one');
      expect(server.ip, '8.8.8.8');
      expect(server.country, 'United, States');
      expect(server.operator, 'Operator, One');
      expect(server.message, 'hello, world');
      expect(server.supportsOpenVpn, isTrue);
      expect(server.openVpnConfig, config);
      expect(server.connectionConfig, 'client\nremote 8.8.8.8 1194 udp\n');
      expect(server.speedMbps, closeTo(16, 0.001));
    });

    test('accepts a header-only CSV layout and reports rejected rows', () async {
      const config = 'client\nremote relay.example 1194 udp\n';
      final encoded = base64Encode(utf8.encode(config));
      final body = [
        '#HostName,IP,Score,Ping,Speed,CountryLong,CountryShort,NumVpnSessions,Uptime,TotalUsers,TotalTraffic,LogType,Operator,Message,OpenVPN_ConfigData_Base64',
        'relay-one,8.8.8.8,100,35,2000000,Japan,JP,2,900,20,5000,2weeks,Operator,Message,$encoded',
        'bad-relay,192.168.1.4,100,10,2000000,Private,XX,1,100,2,100,2weeks,Operator,Message,$encoded',
      ].join('\n');
      final catalog = VpnGateCatalog(client: MockClient(
        (_) async => http.Response(body, 200),
      ));

      final report = await catalog.fetch();
      catalog.close();

      expect(report.servers, hasLength(1));
      expect(report.rawRows, 2);
      expect(report.rejectedRows, 1);
    });

    test('enriches CSV servers with official multi-protocol table metadata', () async {
      const config = 'client\nremote relay.example 1194 udp\n';
      final encoded = base64Encode(utf8.encode(config));
      final csv = [
        '#vpn_servers',
        'HostName,IP,Score,Ping,Speed,CountryLong,CountryShort,NumVpnSessions,Uptime,TotalUsers,TotalTraffic,LogType,Operator,Message,OpenVPN_ConfigData_Base64',
        'relay-one,8.8.8.8,100,35,2000000,Japan,JP,2,900,20,5000,2weeks,Operator,Message,$encoded',
      ].join('\n');
      const html = '''
        <table id="vg_hosts_table_id"><tr><td>layout</td></tr></table>
        <table id="vg_hosts_table_id"><tr><td>layout</td></tr></table>
        <table id="vg_hosts_table_id">
          <tr>
            <td>Japan</td><td>relay.opengw.net 8.8.8.8</td><td>2</td><td>Ping: 35 ms</td>
            <td>TCP: 1768<br>UDP: Supported</td>
            <td><a href="howto_l2tp.aspx">L2TP</a></td>
            <td><a href="do_openvpn.aspx?fqdn=relay.opengw.net&ip=8.8.8.8&tcp=1768&udp=1344">OpenVPN</a></td>
            <td><a href="howto_sstp.aspx">SSTP</a><br>SSTP Hostname: relay.opengw.net:1768</td>
            <td>Operator</td><td>100</td>
          </tr>
        </table>
      ''';
      final catalog = VpnGateCatalog(client: MockClient((request) async {
        if (request.url.path == '/en/') return http.Response(html, 200);
        return http.Response(csv, 200);
      }));

      final report = await catalog.fetch();
      catalog.close();

      final server = report.servers.single;
      expect(report.protocolMetadataAvailable, isTrue);
      expect(server.supportsOpenVpn, isTrue);
      expect(server.supportsSoftEther, isTrue);
      expect(server.softEtherTcpPort, 1768);
      expect(server.softEtherUdpAdvertised, isTrue);
      expect(server.supportsSstp, isTrue);
      expect(server.sstpPort, 1768);
      expect(server.supportsL2tp, isTrue);
    });

    test('filters non-public relay addresses', () async {
      final encoded = base64Encode(
        utf8.encode('client\nremote 8.8.8.8 1194 udp\n'),
      );
      final body = [
        '#vpn_servers',
        'HostName,IP,Score,Ping,Speed,CountryLong,CountryShort,NumVpnSessions,Uptime,TotalUsers,TotalTraffic,LogType,Operator,Message,OpenVPN_ConfigData_Base64',
        'private-relay,192.168.1.10,100,10,2000000,Private,XX,1,100,2,100,2weeks,Operator,Message,',
        'public-relay,8.8.8.8,100,10,2000000,Public,US,1,100,2,100,2weeks,Operator,Message,$encoded',
      ].join('\n');
      final catalog = VpnGateCatalog(client: MockClient((request) async {
        if (request.url.path == '/en/') {
          return http.Response('<html><body></body></html>', 200);
        }
        return http.Response(body, 200);
      }));

      final report = await catalog.fetch();
      catalog.close();

      expect(report.servers, hasLength(1));
      expect(report.servers.single.ip, '8.8.8.8');
      expect(report.servers.any((server) => server.ip == '192.168.1.10'), isFalse);
    });

    test('rejects an unrecognized CSV schema', () async {
      final catalog = VpnGateCatalog(client: MockClient(
        (_) async => http.Response('#vpn_servers\nname,ip\nnode,192.0.2.1', 200),
      ));

      await expectLater(catalog.fetch(), throwsException);
      catalog.close();
    });

    test('rejects a CSV response attributed to an unexpected host', () async {
      final catalog = VpnGateCatalog(client: MockClient(
        (_) async => http.Response(
          'unexpected',
          200,
          request: http.Request('GET', Uri.parse('https://evil.example/')),
        ),
      ));

      await expectLater(catalog.fetch(), throwsException);
      catalog.close();
    });

    test('falls back to the verified community mirror when official VPN Gate is unavailable', () async {
      const config = 'client\nremote 8.8.8.8 1194 udp\n';
      final serversBytes = utf8.encode(jsonEncode({
        'servers': [
          {
            'hostname': 'mirror-relay',
            'ip': '8.8.8.8',
            'country_name': 'Japan',
            'country_code': 'JP',
            'score': 100,
            'ping_ms': 25,
            'speed_bps': 2000000,
            'num_vpn_sessions': 3,
            'openvpn_config_base64': base64Encode(utf8.encode(config)),
          }
        ]
      }));
      const commit = '0123456789abcdef0123456789abcdef01234567';
      final index = {
        'schema_version': 1,
        'data_commit': commit,
        'fetched_at': '2026-12-10T09:29:45.505Z',
        'server_count': 1,
        'files': {
          'data/servers.json': {
            'bytes': serversBytes.length,
            'server_count': 1,
            'sha256': sha256.convert(serversBytes).toString(),
          }
        }
      };
      final client = MockClient((request) async {
        if (request.url.host == 'www.vpngate.net') {
          return http.Response('unavailable', 503);
        }
        if (request.url.host == 'cdn.jsdelivr.net' &&
            request.url.path.endsWith('/latest.json')) {
          return http.Response(jsonEncode(index), 200);
        }
        if (request.url.host == 'cdn.jsdelivr.net' &&
            request.url.path.endsWith('/data/servers.json')) {
          return http.Response.bytes(serversBytes, 200);
        }
        return http.Response('not found', 404);
      });
      final catalog = VpnGateCatalog(client: client);

      final report = await catalog.fetch();
      catalog.close();

      expect(report.servers, hasLength(1));
      expect(report.servers.single.hostName, 'mirror-relay');
      expect(report.servers.single.countryCode, 'JP');
      expect(report.servers.single.connectionConfig, config);
      expect(report.source, contains('Community mirror'));
      expect(report.errors, isNotEmpty);
    });

    test('round-trips VPN Gate server data through the persistent cache format', () {
      const original = VpnGateServer(
        hostName: 'relay-one',
        ip: '8.8.8.8',
        score: 100,
        pingMs: 35,
        speedBytesPerSecond: 2000000,
        country: 'Japan',
        countryCode: 'JP',
        sessions: 2,
        uptimeSeconds: 900,
        totalUsers: 20,
        totalTrafficBytes: 5000,
        logPolicy: '2weeks',
        operator: 'Operator',
        message: 'hello',
        openVpnConfig: 'client\nremote relay.example 1194 udp\n',
        openVpnTcpPort: 443,
        openVpnUdpPort: 1194,
        softEtherTcpPort: 443,
        softEtherUdpAdvertised: true,
        l2tpSupported: true,
        sstpSupported: true,
        sstpPort: 443,
      );

      final restored = VpnGateServer.fromJson(original.toJson());

      expect(restored.id, original.id);
      expect(restored.openVpnConfig, original.openVpnConfig);
      expect(restored.connectionConfig,
          'client\nremote 8.8.8.8 1194 udp\n');
      expect(restored.softEtherTcpPort, 443);
      expect(restored.softEtherUdpAdvertised, isTrue);
      expect(restored.l2tpSupported, isTrue);
      expect(restored.sstpSupported, isTrue);
    });

    test('rejects malformed or incomplete cached VPN Gate entries', () {
      expect(
        () => VpnGateServer.fromJson({
          'hostName': 'invalid',
          'ip': 'not-an-ip',
          'openVpnConfig': 'client\nremote invalid 1194 udp',
        }),
        throwsFormatException,
      );
    });

    test('rejects non-success HTTP responses', () async {
      final catalog = VpnGateCatalog(client: MockClient(
        (_) async => http.Response('unavailable', 503),
      ));

      await expectLater(catalog.fetch(), throwsException);
      catalog.close();
    });
  });
}
