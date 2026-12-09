import 'dart:async';
import 'dart:io';

class EndpointProbeResult {
  const EndpointProbeResult({
    required this.name,
    required this.url,
    required this.dns,
    required this.tlsHttp,
    required this.detail,
    required this.elapsed,
  });

  final String name;
  final String url;
  final String dns;
  final String tlsHttp;
  final String detail;
  final Duration elapsed;

  String toReportLine() =>
      '$name | DNS: $dns | HTTPS: $tlsHttp | ${elapsed.inMilliseconds} ms | $detail';
}

/// Tests DNS resolution and HTTPS/TLS reachability separately without bypassing
/// certificate validation or changing the device network configuration.
class NetworkEndpointDiagnostics {
  static const endpoints = <({String name, Uri uri})>[
    (name: 'GitHub API', uri: 'https://api.github.com/rate_limit'),
    (name: 'GitHub Raw', uri: 'https://raw.githubusercontent.com/'),
    (name: 'GitHub Web', uri: 'https://github.com/'),
    (name: 'VlessForu feed', uri: 'https://sub.vlessfo.ru/vlessforu/working_configs.txt'),
    (name: 'Radikal feed', uri: 'https://raw.githubusercontent.com/0xRadikal/Free-v2ray-Configs/main/top100.txt'),
    (name: 'Matin feed', uri: 'https://raw.githubusercontent.com/MatinGhanbari/v2ray-configs/main/subscriptions/v2ray/super-sub.txt'),
  ].map((item) => (name: item.name, uri: Uri.parse(item.uri))).toList(growable: false);

  static Future<List<EndpointProbeResult>> run({
    void Function(String message)? onProgress,
  }) async {
    final results = <EndpointProbeResult>[];
    for (final endpoint in endpoints) {
      onProgress?.call('بررسی ${endpoint.name}…');
      final watch = Stopwatch()..start();
      var dns = 'نامشخص';
      var tlsHttp = 'آزمایش‌نشده';
      var detail = '';
      try {
        final addresses = await InternetAddress.lookup(endpoint.uri.host)
            .timeout(const Duration(seconds: 8));
        if (addresses.isEmpty) {
          dns = 'ناموفق: بدون IP';
        } else {
          dns = 'موفق: ${addresses.map((item) => item.type == InternetAddressType.IPv6 ? 'IPv6' : 'IPv4').toSet().join('/')}';
        }
      } on TimeoutException {
        dns = 'Timeout';
      } on SocketException catch (error) {
        dns = 'ناموفق: ${error.osError?.errorCode ?? error.runtimeType}';
        detail = error.message;
      } catch (error) {
        dns = 'خطا: ${error.runtimeType}';
      }

      final client = HttpClient()..connectionTimeout = const Duration(seconds: 9);
      try {
        final request = await client.getUrl(endpoint.uri)
            .timeout(const Duration(seconds: 10));
        request.headers.set(HttpHeaders.userAgentHeader, 'Click2Ray-Network-Diagnostic/1.0');
        request.headers.set(HttpHeaders.acceptHeader, '*/*');
        final response = await request.close().timeout(const Duration(seconds: 10));
        tlsHttp = 'TLS OK · HTTP ${response.statusCode}';
        await response.drain<void>().timeout(const Duration(seconds: 4));
      } on HandshakeException catch (error) {
        tlsHttp = 'TLS ناموفق';
        detail = error.runtimeType.toString();
      } on SocketException catch (error) {
        tlsHttp = 'اتصال ناموفق';
        detail = error.osError?.errorCode.toString() ?? error.runtimeType.toString();
      } on TimeoutException {
        tlsHttp = 'Timeout';
      } on HttpException catch (error) {
        tlsHttp = 'HTTP error';
        detail = error.message;
      } catch (error) {
        tlsHttp = 'خطا: ${error.runtimeType}';
      } finally {
        client.close(force: true);
      }
      watch.stop();
      results.add(EndpointProbeResult(
        name: endpoint.name,
        url: endpoint.uri.host,
        dns: dns,
        tlsHttp: tlsHttp,
        detail: detail,
        elapsed: watch.elapsed,
      ));
    }
    return results;
  }
}
