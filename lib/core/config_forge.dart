/// Builds bounded, testable VLESS client profiles from real public configs.
///
/// It never invents endpoints, UUIDs, Reality keys, ports, SNI values, or
/// transport paths. The only generated variants change the TLS client
/// fingerprint while preserving the original server and authentication data.
class ConfigForgeCandidate {
  const ConfigForgeCandidate({
    required this.config,
    required this.sourceConfig,
    required this.source,
    required this.strategy,
    required this.generated,
  });

  final String config;
  final String sourceConfig;
  final String source;
  final String strategy;
  final bool generated;
}

class ConfigForgeResult {
  const ConfigForgeResult({
    required this.candidates,
    required this.generatedVariants,
    required this.rejectedInputs,
  });

  final List<ConfigForgeCandidate> candidates;
  final int generatedVariants;
  final int rejectedInputs;
}

class ClickConfigForge {
  const ClickConfigForge();

  static const _fingerprints = <String>['chrome', 'firefox', 'safari'];

  ConfigForgeResult forge(
    Iterable<String> rawConfigs, {
    Map<String, String> sourceByConfig = const <String, String>{},
    int maxCandidates = 72,
  }) {
    final output = <ConfigForgeCandidate>[];
    final seen = <String>{};
    var generated = 0;
    var rejected = 0;
    final limit = maxCandidates.clamp(1, 500);

    for (final raw in rawConfigs) {
      if (output.length >= limit) break;
      final config = raw.trim();
      final uri = Uri.tryParse(config);
      if (uri == null ||
          uri.host.isEmpty ||
          uri.port < 1 ||
          uri.userInfo.isEmpty ||
          !const {'vless', 'vmess', 'trojan', 'ss', 'hy2', 'hysteria2', 'tuic'}
              .contains(uri.scheme.toLowerCase())) {
        rejected++;
        continue;
      }

      final source = sourceByConfig[config] ?? 'منبع نامشخص';
      if (seen.add(config)) {
        output.add(ConfigForgeCandidate(
          config: config,
          sourceConfig: config,
          source: source,
          strategy: 'نسخه اصلی',
          generated: false,
        ));
      }

      // TLS fingerprint variants are client-side handshake profiles. They
      // retain the exact endpoint, credentials, SNI, Reality public key,
      // short ID, flow, and transport parameters from the source URI.
      final isVless = uri.scheme.toLowerCase() == 'vless';
      final security = (uri.queryParameters['security'] ?? '').toLowerCase();
      if (!isVless || (security != 'tls' && security != 'reality')) continue;

      final currentFingerprint = (uri.queryParameters['fp'] ?? '').toLowerCase();
      for (final fingerprint in _fingerprints) {
        if (output.length >= limit) break;
        if (fingerprint == currentFingerprint) continue;
        final params = Map<String, String>.from(uri.queryParameters)
          ..['fp'] = fingerprint;
        final variant = uri.replace(
          queryParameters: params,
          fragment: '${uri.fragment.isEmpty ? 'ClickForge' : uri.fragment} · fp-$fingerprint',
        ).toString();
        if (!seen.add(variant)) continue;
        output.add(ConfigForgeCandidate(
          config: variant,
          sourceConfig: config,
          source: source,
          strategy: 'اثر انگشت TLS: $fingerprint',
          generated: true,
        ));
        generated++;
      }
    }

    return ConfigForgeResult(
      candidates: output,
      generatedVariants: generated,
      rejectedInputs: rejected,
    );
  }
}
