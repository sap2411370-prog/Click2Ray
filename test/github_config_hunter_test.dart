import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/core/github_config_hunter.dart';

void main() {
  late InternetConfigHunter hunter;

  setUp(() {
    hunter = InternetConfigHunter();
  });

  tearDown(() {
    hunter.close();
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
