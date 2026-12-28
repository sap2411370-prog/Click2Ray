import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/config_text.dart';

void main() {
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
