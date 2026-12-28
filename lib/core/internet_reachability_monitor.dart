import 'dart:async';
import 'dart:io';

/// Lightweight reachability probe for a verified Xray tunnel.
///
/// It checks only tiny public-IP responses. A failed probe is not proof of an
/// outage; callers must require multiple consecutive failed cycles.
class InternetReachabilityMonitor {
  const InternetReachabilityMonitor();

  static const List<String> _endpoints = <String>[
    'https://api.ipify.org/',
    'https://checkip.amazonaws.com/',
  ];

  Future<bool> probe() async {
    final results = await Future.wait<bool>(
      _endpoints.map(_probeEndpoint),
      eagerError: false,
    );
    // One healthy independent endpoint is enough to avoid a false outage.
    return results.any((healthy) => healthy);
  }

  Future<bool> _probeEndpoint(String endpointUrl) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 4)
      ..idleTimeout = const Duration(seconds: 2)
      ..userAgent = 'Click2Ray-Reachability/1.0';
    try {
      final request = await client
          .getUrl(Uri.parse(endpointUrl))
          .timeout(const Duration(seconds: 5));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptHeader, 'text/plain');
      request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      final response = await request.close().timeout(
        const Duration(seconds: 5),
      );
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>().timeout(const Duration(seconds: 2));
        return false;
      }

      final bytes = <int>[];
      await for (final chunk in response.timeout(
        const Duration(seconds: 3),
      )) {
        if (bytes.length + chunk.length > 128) return false;
        bytes.addAll(chunk);
      }
      final responseText = String.fromCharCodes(bytes).trim();
      return InternetAddress.tryParse(responseText) != null;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }
}

/// Pure policy kept separate so the failure threshold can be tested.
class ReachabilityRecoveryPolicy {
  const ReachabilityRecoveryPolicy._();

  static const int requiredConsecutiveFailures = 2;

  static bool shouldRecoverAfterFailures(int consecutiveFailures) =>
      consecutiveFailures >= requiredConsecutiveFailures;
}
