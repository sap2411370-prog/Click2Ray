import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/core/xray_aether_router.dart';

String config({
  Map<String, dynamic>? streamSettings,
  bool legacyProxySettings = false,
}) => jsonEncode({
  'outbounds': [
    {
      'tag': 'proxy',
      'protocol': 'vless',
      'settings': {'vnext': [{'address': 'server.example', 'port': 443}]},
      if (legacyProxySettings) 'proxySettings': {'tag': 'old-hop'},
      if (streamSettings != null) 'streamSettings': streamSettings,
    },
    {'tag': 'direct', 'protocol': 'freedom'},
  ],
});

void main() {
  group('XrayAetherRouter', () {
    test('adds loopback SOCKS outbound and links proxy dialer', () {
      final result = jsonDecode(XrayAetherRouter.attach(config()))
          as Map<String, dynamic>;
      final outbounds = (result['outbounds'] as List)
          .cast<Map<String, dynamic>>();
      final proxy = outbounds.firstWhere((item) => item['tag'] == 'proxy');
      final aether = outbounds.firstWhere(
        (item) => item['tag'] == 'click2ray-aether',
      );

      expect(result['_click2ray_aether'], isTrue);
      expect(
        proxy['streamSettings']['sockopt']['dialerProxy'],
        'click2ray-aether',
      );
      expect(aether['protocol'], 'socks');
      expect(aether['settings']['servers'][0]['address'], '127.0.0.1');
      expect(aether['settings']['servers'][0]['port'], 1819);
    });

    test('uses requested SOCKS port', () {
      final result = jsonDecode(
        XrayAetherRouter.attach(config(), socksPort: 1900),
      ) as Map<String, dynamic>;
      final aether = (result['outbounds'] as List)
          .cast<Map<String, dynamic>>()
          .firstWhere((item) => item['tag'] == 'click2ray-aether');
      expect(aether['settings']['servers'][0]['port'], 1900);
    });

    test('rejects legacy proxySettings', () {
      expect(
        () => XrayAetherRouter.attach(
          config(legacyProxySettings: true),
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects a pre-existing dialerProxy', () {
      expect(
        () => XrayAetherRouter.attach(config(
          streamSettings: {
            'sockopt': {'dialerProxy': 'another-hop'},
          },
        )),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects a profile without a proxy outbound', () {
      expect(
        () => XrayAetherRouter.attach(jsonEncode({
          'outbounds': [{'tag': 'direct', 'protocol': 'freedom'}],
        })),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
