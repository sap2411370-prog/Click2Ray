import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/config_text.dart';
import 'package:click2ray/network_config.dart';

void main() {
  networkConfigTests();
  group('ConfigText', () {
    test('extracts supported links and removes duplicates', () {
      final links = ConfigText.extractLinks(
        'vless://one\ninvalid://x\nvmess://two\nvless://one\n',
      );
      expect(links, ['vless://one', 'vmess://two']);
    });

    test('matches supported schemes without case sensitivity', () {
      expect(ConfigText.hasSupportedScheme('VLESS://example'), isTrue);
      expect(ConfigText.hasSupportedScheme('socks://127.0.0.1:1080'), isTrue);
      expect(ConfigText.hasSupportedScheme('hysteria://example'), isTrue);
      expect(ConfigText.hasSupportedScheme('tuic://example'), isFalse);
      expect(ConfigText.hasSupportedScheme('https://example'), isFalse);
    });

    test('decodes a base64 subscription', () {
      const source = 'vless://one\nvmess://two';
      final encoded = base64.encode(utf8.encode(source));
      expect(ConfigText.decodeSubscription(encoded), source);
    });

    test('decodes URL-safe base64 and strips a UTF-8 BOM', () {
      const source = '\uFEFFvless://one';
      final encoded = base64Url.encode(utf8.encode(source)).replaceAll('=', '');
      expect(ConfigText.decodeSubscription(encoded), 'vless://one');
    });

    test('extracts links when the source contains a UTF-8 BOM', () {
      expect(ConfigText.extractLinks('\uFEFFvless://one'), ['vless://one']);
    });

    test('rejects malformed base64 subscriptions', () {
      expect(() => ConfigText.decodeSubscription('not-a-valid-base64!'), throwsFormatException);
    });

    test('accepts plain-text subscription', () {
      const source = 'vless://one\nvmess://two';
      expect(ConfigText.decodeSubscription(source), source);
    });

    test('rejects empty and oversized subscriptions', () {
      expect(() => ConfigText.decodeSubscription('  '), throwsFormatException);
      final oversized = List.filled(2 * 1024 * 1024 + 1, 'x').join();
      expect(() => ConfigText.decodeSubscription(oversized), throwsFormatException);
    });
  });
}


void networkConfigTests() {
  group('NetworkConfig', () {
    test('overrides DNS while preserving unrelated Xray configuration', () {
      const source = '{"log":{"loglevel":"warning"},"dns":{"queryStrategy":"UseIP","servers":["9.9.9.9"]},"outbounds":[{"protocol":"freedom"}]}';
      final decoded = jsonDecode(NetworkConfig.withDns(source, '1.1.1.1'))
          as Map<String, dynamic>;
      expect(decoded['log'], {'loglevel': 'warning'});
      expect(decoded['dns'], {
        'queryStrategy': 'UseIP',
        'servers': ['1.1.1.1'],
      });
      expect(decoded['outbounds'], [{'protocol': 'freedom'}]);
    });

    test('rejects invalid custom DNS addresses', () {
      expect(() => NetworkConfig.withDns('{}', '256.1.1.1'),
          throwsFormatException);
      expect(() => NetworkConfig.withDns('{}', '1.1.1'),
          throwsFormatException);
      expect(() => NetworkConfig.withDns('{}', '001.1.1.1'),
          throwsFormatException);
    });

    test('accepts IPv6 DNS and enables dual-stack DNS resolution', () {
      const source = '{"dns":{"queryStrategy":"UseIPv4","servers":["1.1.1.1"],"disableFallback":true},"outbounds":[]}';
      final decoded = jsonDecode(NetworkConfig.withDnsServers(
        source,
        ['2606:4700:4700::1111', '1.1.1.1'],
      )) as Map<String, dynamic>;
      expect(decoded['dns']['servers'],
          ['2606:4700:4700::1111', '1.1.1.1']);
      expect(decoded['dns']['queryStrategy'], 'UseIP');
      expect(decoded['dns']['disableFallback'], isTrue);
      expect(decoded['outbounds'], isEmpty);
    });

    test('rejects malformed, scoped, and bracketed custom IPv6 DNS', () {
      for (final address in [
        '2001:db8:::1',
        'fe80::1%wlan0',
        '[2606:4700:4700::1111]',
        '1.1.1.999',
      ]) {
        expect(() => NetworkConfig.withDns('{}', address),
            throwsFormatException, reason: address);
      }
    });

    test('routes public IPv4 but leaves private LAN ranges outside VPN', () {
      expect(NetworkConfig.isCoveredByVpnRoutes('1.1.1.1'), isTrue);
      expect(NetworkConfig.isCoveredByVpnRoutes('8.8.8.8'), isTrue);
      expect(NetworkConfig.isCoveredByVpnRoutes('10.0.0.1'), isFalse);
      expect(NetworkConfig.isCoveredByVpnRoutes('172.16.0.1'), isFalse);
      expect(NetworkConfig.isCoveredByVpnRoutes('192.168.1.1'), isFalse);
      expect(NetworkConfig.isCoveredByVpnRoutes('169.254.1.1'), isFalse);
      expect(NetworkConfig.isCoveredByVpnRoutes('127.0.0.1'), isFalse);
    });

    test('rejects malformed IPv4 addresses for route checks', () {
      expect(() => NetworkConfig.isCoveredByVpnRoutes('192.168.1.999'),
          throwsFormatException);
    });

    test('routes global IPv6 through VPN and preserves local IPv6 ranges', () {
      expect(NetworkConfig.isCoveredByVpnRoutes('2001:4860:4860::8888'), isTrue);
      expect(NetworkConfig.isCoveredByVpnRoutes('2606:4700:4700::1111'), isTrue);
      expect(NetworkConfig.isCoveredByVpnRoutes('2001:20::1'), isTrue);
      expect(NetworkConfig.isCoveredByVpnRoutes('fc00::1'), isFalse);
      expect(NetworkConfig.isCoveredByVpnRoutes('fe80::1'), isFalse);
      expect(NetworkConfig.isCoveredByVpnRoutes('::1'), isFalse);
      expect(NetworkConfig.isCoveredByVpnRoutes('ff02::1'), isFalse);
    });

    test('allows public subscription hosts and rejects private or special IPs', () {
      expect(NetworkConfig.isPublicInternetAddress('1.1.1.1'), isTrue);
      expect(NetworkConfig.isPublicInternetAddress('192.31.196.1'), isTrue);
      expect(NetworkConfig.isPublicInternetAddress('192.52.193.1'), isTrue);
      expect(NetworkConfig.isPublicInternetAddress('192.175.48.1'), isTrue);
      expect(NetworkConfig.isPublicInternetAddress('2001:4860:4860::8888'), isTrue);
      expect(NetworkConfig.isPublicInternetAddress('2001:1::1'), isTrue);
      expect(NetworkConfig.isPublicInternetAddress('2001:1::2'), isTrue);
      expect(NetworkConfig.isPublicInternetAddress('2001:1::3'), isTrue);
      expect(NetworkConfig.isPublicInternetAddress('2001:3::1'), isTrue);
      expect(NetworkConfig.isPublicInternetAddress('2001:4:112::1'), isTrue);
      expect(NetworkConfig.isPublicInternetAddress('2001:20::1'), isTrue);
      expect(NetworkConfig.isPublicInternetAddress('2001:30::1'), isTrue);
      expect(NetworkConfig.isPublicInternetAddress('2606:4700:4700::1111'), isTrue);
      expect(NetworkConfig.isPublicInternetAddress('2001:4860:4860::8888'), isTrue);
      expect(NetworkConfig.isPublicInternetAddress('2001:4860:4860::8844'), isTrue);
      expect(NetworkConfig.isValidIpAddress('2606:4700:4700::1111'), isTrue);
      expect(NetworkConfig.isValidIpAddress('fe80::1%wlan0'), isFalse);
      for (final address in [
        '10.0.0.1',
        '100.64.0.1',
        '127.0.0.1',
        '169.254.1.1',
        '172.16.0.1',
        '192.168.1.1',
        '192.0.2.1',
        '198.18.0.1',
        '203.0.113.1',
        '224.0.0.1',
        '::',
        '::1',
        'fe80::1',
        'fc00::1',
        '2001:0000::1',
        '2001:0100::1',
        '2001:0002::1',
        '2001:db8::1',
        '2002::1',
        '3fff::1',
        '::192.0.2.1',
        '::ffff:192.168.1.1',
      ]) {
        expect(NetworkConfig.isPublicInternetAddress(address), isFalse,
            reason: address);
      }
    });
  });
}

