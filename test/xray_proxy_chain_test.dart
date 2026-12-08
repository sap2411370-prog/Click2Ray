import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/core/xray_proxy_chain.dart';

void main() {
  Map<String, dynamic> config(String protocol, String tag) => {
    'inbounds': [{'tag': 'tun-in'}],
    'outbounds': [
      {'protocol': protocol, 'tag': tag, 'settings': {}},
      {'protocol': 'freedom', 'tag': 'direct'},
      {'protocol': 'blackhole', 'tag': 'block'},
    ],
    'routing': {'rules': [{'type': 'field', 'outboundTag': tag}]},
  };

  test('builds a two-hop chain in traffic order', () {
    final result = jsonDecode(XrayProxyChainBuilder.compose([
      jsonEncode(config('vless', 'proxy')),
      jsonEncode(config('vmess', 'proxy')),
    ])) as Map<String, dynamic>;
    final outbounds = result['outbounds'] as List;
    expect(outbounds[0]['tag'], 'click2ray-chain-1');
    expect(outbounds[0]['streamSettings']['sockopt']['dialerProxy'], 'proxy');
    expect(outbounds[1]['tag'], 'proxy');
    expect(!(outbounds[1]['streamSettings'] is Map && (outbounds[1]['streamSettings'] as Map).containsKey('sockopt') && ((outbounds[1]['streamSettings'] as Map)['sockopt'] as Map).containsKey('dialerProxy')), isFalse);
    expect(outbounds.any((item) => item['tag'] == 'direct'), isTrue);
    expect(outbounds.any((item) => item['tag'] == 'block'), isTrue);
    expect(result['routing']['rules'][0]['outboundTag'], 'click2ray-chain-1');
  });

  test('rejects a chain member without a proxy outbound', () {
    expect(
      () => XrayProxyChainBuilder.compose([
        jsonEncode(config('freedom', 'direct')),
        jsonEncode(config('vless', 'proxy')),
      ]),
      throwsFormatException,
    );
  });

  test('single member leaves source config unchanged', () {
    final raw = jsonEncode(config('vless', 'proxy'));
    expect(XrayProxyChainBuilder.compose([raw]), raw);
  });
}
