import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/core/xray_aether_router.dart';
import 'package:click2ray/core/xray_proxy_chain.dart';

void main() {
  group('XrayAetherRouter', () {
    test('routes a single proxy through the Aether SOCKS5 listener', () {
      final result = jsonDecode(XrayAetherRouter.attach(jsonEncode({
        'outbounds': [
          {'tag': 'proxy', 'protocol': 'vless', 'settings': {}},
          {'tag': 'direct', 'protocol': 'freedom'},
        ],
      }))) as Map<String, dynamic>;
      final outbounds = (result['outbounds'] as List).cast<Map>();
      expect(outbounds[0]['streamSettings']['sockopt']['dialerProxy'], 'click2ray-aether');
      expect(outbounds[1]['protocol'], 'freedom');
      expect(outbounds.last['protocol'], 'socks');
      expect(outbounds.last['settings']['servers'][0]['address'], '127.0.0.1');
      expect(outbounds.last['settings']['servers'][0]['port'], 1819);
    });

    test('preserves the Xray chain and adds Aether as its outer transport relay', () {
      final first = jsonEncode({
        'outbounds': [
          {'tag': 'entry', 'protocol': 'vless', 'settings': {}},
          {'tag': 'direct', 'protocol': 'freedom'},
        ],
      });
      final second = jsonEncode({
        'outbounds': [
          {'tag': 'exit', 'protocol': 'trojan', 'settings': {}},
          {'tag': 'direct', 'protocol': 'freedom'},
        ],
      });
      final composed = XrayProxyChainBuilder.compose([first, second]);
      final result = jsonDecode(XrayAetherRouter.attach(composed)) as Map<String, dynamic>;
      final outbounds = (result['outbounds'] as List).cast<Map>();
      expect(outbounds[0]['streamSettings']['sockopt']['dialerProxy'], 'entry');
      expect(outbounds[1]['streamSettings']['sockopt']['dialerProxy'], 'click2ray-aether');
      expect(outbounds.last['tag'], 'click2ray-aether');
    });

    test('rejects configs without a proxy outbound', () {
      expect(
        () => XrayAetherRouter.attach(jsonEncode({
          'outbounds': [{'tag': 'direct', 'protocol': 'freedom'}],
        })),
        throwsFormatException,
      );
    });
  });
}
