import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/core/xray_proxy_chain.dart';

String profile(String tag) => jsonEncode({
  'outbounds': [
    {
      'tag': tag,
      'protocol': 'vless',
      'settings': {'vnext': [{'address': '$tag.example', 'port': 443}]},
      'streamSettings': {'network': 'tcp'},
    },
    {'tag': 'direct', 'protocol': 'freedom'},
    {'tag': 'blocked', 'protocol': 'blackhole'},
  ],
  'routing': {
    'rules': [
      {'type': 'field', 'outboundTag': tag, 'domain': ['example.com']},
    ],
  },
});

void main() {
  group('XrayProxyChainBuilder', () {
    test('keeps a single profile unchanged', () {
      final source = profile('single');
      expect(XrayProxyChainBuilder.compose([source]), source);
    });

    test('routes exit through entry and keeps direct auxiliary outbound', () {
      final result = jsonDecode(
        XrayProxyChainBuilder.compose([profile('entry'), profile('exit')]),
      ) as Map<String, dynamic>;
      final outbounds = (result['outbounds'] as List)
          .cast<Map<String, dynamic>>();

      expect(outbounds.first['tag'], 'click2ray-chain-1');
      expect(outbounds.first['streamSettings']['sockopt']['dialerProxy'], 'entry');
      expect(outbounds[1]['tag'], 'entry');
      expect(outbounds[1]['streamSettings']['sockopt'], isNot(contains('dialerProxy')));
      expect(outbounds.any((item) => item['tag'] == 'direct'), isTrue);
      expect(
        (result['routing']['rules'] as List).first['outboundTag'],
        'click2ray-chain-1',
      );
    });

    test('rejects empty chains', () {
      expect(
        () => XrayProxyChainBuilder.compose([]),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects a profile without a proxy outbound', () {
      final source = jsonEncode({
        'outbounds': [
          {'tag': 'direct', 'protocol': 'freedom'},
        ],
      });
      expect(
        () => XrayProxyChainBuilder.compose([source, profile('exit')]),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
