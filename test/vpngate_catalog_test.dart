import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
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
        'relay-one,198.51.100.10,100,35,2000000,"United, States",US,2,900,20,5000,2weeks,"Operator, One","hello, world",$encoded',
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
      expect(server.ip, '198.51.100.10');
      expect(server.country, 'United, States');
      expect(server.operator, 'Operator, One');
      expect(server.message, 'hello, world');
      expect(server.supportsOpenVpn, isTrue);
      expect(server.openVpnConfig, config);
      expect(server.speedMbps, closeTo(16, 0.001));
    });

    test('rejects an unrecognized CSV schema', () async {
      final catalog = VpnGateCatalog(client: MockClient(
        (_) async => http.Response('#vpn_servers\nname,ip\nnode,192.0.2.1', 200),
      ));

      expect(catalog.fetch(), throwsFormatException);
      catalog.close();
    });

    test('rejects non-success HTTP responses', () async {
      final catalog = VpnGateCatalog(client: MockClient(
        (_) async => http.Response('unavailable', 503),
      ));

      expect(catalog.fetch(), throwsException);
      catalog.close();
    });
  });
}
