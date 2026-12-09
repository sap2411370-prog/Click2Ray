import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/core/config_forge.dart';

void main() {
  const forge = ClickConfigForge();
  const seed = 'vless://11111111-1111-1111-1111-111111111111@example.com:443'
      '?encryption=none&security=reality&sni=example.com&pbk=public-key'
      '&sid=abcd&type=tcp&fp=chrome#iran-node';

  test('creates TLS fingerprint variants without changing server credentials', () {
    final result = forge.forge([seed], sourceByConfig: {seed: 'feed-A'});
    expect(result.candidates.length, 3);
    expect(result.generatedVariants, 2);
    expect(result.candidates.first.config, seed);

    for (final candidate in result.candidates.skip(1)) {
      final uri = Uri.parse(candidate.config);
      expect(uri.host, 'example.com');
      expect(uri.port, 443);
      expect(uri.userInfo, '11111111-1111-1111-1111-111111111111');
      expect(uri.queryParameters['security'], 'reality');
      expect(uri.queryParameters['sni'], 'example.com');
      expect(uri.queryParameters['pbk'], 'public-key');
      expect(uri.queryParameters['sid'], 'abcd');
      expect(candidate.source, 'feed-A');
      expect(candidate.generated, isTrue);
    }
  });

  test('does not invent variants for non-TLS or unsupported protocols', () {
    const plain = 'vless://11111111-1111-1111-1111-111111111111@example.com:80'
        '?encryption=none&security=none&type=tcp';
    final result = forge.forge([plain]);
    expect(result.candidates.length, 1);
    expect(result.generatedVariants, 0);
  });

  test('deduplicates inputs and respects the candidate limit', () {
    final result = forge.forge([seed, seed], maxCandidates: 2);
    expect(result.candidates.length, 2);
    expect(result.generatedVariants, 1);
  });

  test('preserves repeated transport parameters when changing fingerprint', () {
    const repeated = 'vless://11111111-1111-1111-1111-111111111111@example.com:443'
        '?encryption=none&security=tls&sni=example.com&alpn=h2&alpn=http%2F1.1&type=ws&fp=chrome';
    final result = forge.forge([repeated]);
    final generated = result.candidates.where((item) => item.generated).first;
    final uri = Uri.parse(generated.config);
    expect(uri.queryParametersAll['alpn'], ['h2', 'http/1.1']);
    expect(uri.queryParameters['fp'], isNot('chrome'));
  });

  test('rejects malformed or incomplete endpoints', () {
    final result = forge.forge(['not-a-config', 'vless://uuid@']);
    expect(result.candidates, isEmpty);
    expect(result.rejectedInputs, 2);
  });
}
