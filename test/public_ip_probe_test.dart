import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:click2ray/core/public_ip_probe.dart';

void main() {
  test('falls back to another HTTPS provider and reports its identity', () async {
    final client = MockClient((request) async {
      if (request.url.host == 'api.ipify.org') {
        return http.Response('unavailable', 503);
      }
      if (request.url.host == 'checkip.amazonaws.com') {
        return http.Response('203.0.113.9\n', 200);
      }
      return http.Response('1.0.0.1', 200);
    });
    final probe = PublicIpProbe(client: client);
    try {
      final result = await probe.fetch();
      expect(result?.provider, 'ifconfig-me');
      expect(result?.ip, '1.0.0.1');
    } finally {
      probe.close();
    }
  });

  test('uses a later healthy provider when the first endpoint fails', () async {
    final client = MockClient((request) async {
      if (request.url.host == 'api.ipify.org') {
        return http.Response('unavailable', 503);
      }
      if (request.url.host == 'checkip.amazonaws.com') {
        return http.Response('8.8.8.8\n', 200);
      }
      return http.Response('1.1.1.1', 200);
    });
    final probe = PublicIpProbe(client: client);
    try {
      final result = await probe.fetch();
      expect(result?.provider, 'aws-checkip');
      expect(result?.ip, '8.8.8.8');
    } finally {
      probe.close();
    }
  });

  test('pins verification to the baseline provider without cross-provider fallback', () async {
    final requestedHosts = <String>[];
    final client = MockClient((request) async {
      requestedHosts.add(request.url.host);
      if (request.url.host == 'checkip.amazonaws.com') {
        return http.Response('unavailable', 503);
      }
      return http.Response('8.8.4.4', 200);
    });
    final probe = PublicIpProbe(client: client);
    try {
      final result = await probe.fetch(preferredProvider: 'aws-checkip');
      expect(result, isNull);
      expect(requestedHosts, ['checkip.amazonaws.com']);
    } finally {
      probe.close();
    }
  });

  test('rejects private, loopback and reserved IPs', () async {
    for (final value in [
      '10.0.0.1',
      '127.0.0.1',
      '192.168.1.2',
      '169.254.1.2',
      '100.64.0.1',
      '224.0.0.1',
      '::1',
      'fc00::1',
      'ff02::1',
      '2001:db8::1',
    ]) {
      final client = MockClient((_) async => http.Response(value, 200));
      final probe = PublicIpProbe(client: client);
      try {
        expect(await probe.fetch(), isNull, reason: value);
      } finally {
        probe.close();
      }
    }
  });

  test('accepts public IPv4 and IPv6 addresses', () async {
    for (final value in ['8.8.8.8', '2606:4700:4700::1111']) {
      final client = MockClient((_) async => http.Response(value, 200));
      final probe = PublicIpProbe(client: client);
      try {
        expect((await probe.fetch())?.ip, value);
      } finally {
        probe.close();
      }
    }
  });
}
