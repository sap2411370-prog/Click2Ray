import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/core/config_validation.dart';

void main() {
  const validator = ConfigPreflightValidator();

  test('accepts a structurally complete VLESS Reality link', () {
    const link = 'vless://11111111-1111-1111-1111-111111111111@example.com:443'
        '?encryption=none&security=reality&sni=example.com&pbk=public-key'
        '&sid=abcd&type=tcp';
    final result = validator.validate(link);
    expect(result.valid, isTrue);
    expect(result.protocol, 'vless');
    expect(result.host, 'example.com');
    expect(result.port, 443);
    expect(result.requiresTlsHandshake, isTrue);
    expect(result.reason, contains('اتصال هنوز آزمایش نشده'));
  });

  test('rejects VLESS Reality without public key', () {
    const link = 'vless://11111111-1111-1111-1111-111111111111@example.com:443'
        '?encryption=none&security=reality&sni=example.com';
    expect(validator.validate(link).valid, isFalse);
  });

  test('rejects incomplete endpoint and malformed UUID', () {
    expect(validator.validate('vless://uuid@example.com:443').valid, isFalse);
    expect(validator.validate('vless://11111111-1111-1111-1111-111111111111@example.com').valid, isFalse);
  });

  test('accepts complete Trojan and rejects missing credentials', () {
    expect(validator.validate('trojan://secret@example.com:443').valid, isTrue);
    expect(validator.validate('trojan://@example.com:443').valid, isFalse);
  });

  test('does not confuse structural validity with a live connection', () {
    final result = validator.validate(
      'vless://11111111-1111-1111-1111-111111111111@example.com:443?security=tls',
    );
    expect(result.valid, isTrue);
    expect(result.reason, contains('اتصال هنوز آزمایش نشده'));
  });
}
