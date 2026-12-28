import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:click2ray/core/github_config_hunter.dart';

void main() {
  late InternetConfigHunter hunter;

  setUp(() {
    hunter = InternetConfigHunter();
  });

  tearDown(() {
    hunter.close();
  });

  test('extracts valid links, ignores comments and malformed entries', () {
    const body = '''
# public subscription
vless://11111111-1111-1111-1111-111111111111@example.com:443?security=tls#first
trojan://secret@example.org:443
vless://not-a-uuid@example.com:443
this is not a config
''';
    final configs = hunter.parseSubscriptionContent(body);
    expect(configs, hasLength(2));
    expect(configs.first, contains('vless://'));
    expect(configs.last, contains('trojan://'));
  });

  test('decodes a Base64 subscription containing multiple lines', () {
    const plain = 'vless://11111111-1111-1111-1111-111111111111@example.com:443?security=tls\n'
        'trojan://secret@example.org:443';
    final encoded = base64Encode(utf8.encode(plain));
    final configs = hunter.parseSubscriptionContent(encoded);
    expect(configs, hasLength(2));
    expect(configs.any((value) => value.startsWith('vless://')), isTrue);
    expect(configs.any((value) => value.startsWith('trojan://')), isTrue);
  });

  test('deduplicates links that differ only by display fragment', () {
    const body = 'vless://11111111-1111-1111-1111-111111111111@example.com:443?security=tls#one\n'
        'vless://11111111-1111-1111-1111-111111111111@example.com:443?security=tls#two';
    expect(hunter.parseSubscriptionContent(body), hasLength(1));
  });

  test('respects the requested result limit', () {
    const body = 'trojan://one@example.com:443\n'
        'trojan://two@example.net:443\n'
        'trojan://three@example.org:443';
    expect(hunter.parseSubscriptionContent(body, limit: 2), hasLength(2));
    expect(hunter.parseSubscriptionContent(body, limit: 0), isEmpty);
  });

  test('oversized feed is rejected without blocking healthy quick feeds', () async {
    const validVless =
        'vless://11111111-1111-1111-1111-111111111111@example.com:443?security=tls';
    const validTrojan = 'trojan://secret@example.org:443';
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/sub/vless')) {
        return http.Response('x' * (1024 * 1024 + 1), 200);
      }
      if (request.url.path.endsWith('/sub/vmess')) {
        return http.Response(validVless, 200);
      }
      return http.Response(validTrojan, 200);
    });
    final isolatedHunter = InternetConfigHunter(client: client);
    try {
      final report = await isolatedHunter.discoverQuick();
      expect(report.configs, contains(validVless));
      expect(report.configs, contains(validTrojan));
      expect(report.sourcesSucceeded, 2);
      expect(report.errors, hasLength(1));
      expect(report.errors.single, contains('۱ مگابایت'));
    } finally {
      isolatedHunter.close();
    }
  });

  test('allows ordinary public HTTPS and HTTP hostnames', () {
    expect(hunter.isSafePublicUri(Uri.parse('https://github.com/project/repo')), isTrue);
    expect(hunter.isSafePublicUri(Uri.parse('http://example.org/configs.txt')), isTrue);
    expect(hunter.isSafePublicUri(Uri.parse('https://example.com.')), isTrue);
  });

  test('rejects local hostnames and non-web schemes', () {
    for (final value in [
      'http://localhost/',
      'http://printer.local/',
      'http://router.lan/',
      'http://service.internal/',
      'http://machine.home.arpa/',
      'ftp://example.com/config',
      'file:///etc/passwd',
    ]) {
      expect(hunter.isSafePublicUri(Uri.parse(value)), isFalse, reason: value);
    }
  });

  test('rejects private, loopback, link-local and reserved IPv4 targets', () {
    for (final host in [
      '0.0.0.1',
      '10.0.0.1',
      '127.0.0.1',
      '169.254.1.1',
      '172.16.0.1',
      '172.31.255.254',
      '192.168.1.1',
      '100.64.0.1',
      '198.51.100.10',
      '203.0.113.10',
    ]) {
      expect(hunter.isSafePublicUri(Uri.parse('https://$host/')), isFalse, reason: host);
    }
  });

  test('allows public IPv4 and rejects IPv4-mapped private IPv6', () {
    expect(hunter.isSafePublicUri(Uri.parse('https://8.8.8.8/')), isTrue);
    expect(hunter.isSafePublicUri(Uri.parse('https://[::ffff:192.168.1.1]/')), isFalse);
  });
}
