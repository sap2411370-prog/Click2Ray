import 'dart:async';
import 'dart:io';

class InstagramProbeResult {
  const InstagramProbeResult({required this.name, required this.host, required this.statusCode, required this.contentType, required this.bytesReceived, required this.elapsed, required this.error});
  final String name, host, contentType;
  final int? statusCode;
  final int bytesReceived;
  final Duration elapsed;
  final String? error;
  bool get passed => statusCode != null && statusCode! >= 200 && statusCode! < 300 && bytesReceived > 0 && error == null && (name == 'Instagram web' || contentType.toLowerCase().startsWith('image/'));
}

class InstagramCompatibilityScore {
  const InstagramCompatibilityScore({required this.score, required this.passed, required this.total, required this.medianLatencyMs});
  final double score;
  final int passed, total;
  final int? medianLatencyMs;
  factory InstagramCompatibilityScore.from(List<InstagramProbeResult> results) {
    if (results.isEmpty) return const InstagramCompatibilityScore(score: 0, passed: 0, total: 0, medianLatencyMs: null);
    final successful = results.where((item) => item.passed).toList()..sort((a,b) => a.elapsed.compareTo(b.elapsed));
    final median = successful.isEmpty ? null : successful[successful.length ~/ 2].elapsed.inMilliseconds;
    final reachability = successful.length / results.length * 75.0;
    final latencyScore = median == null ? 0.0 : median <= 500 ? 25.0 : median <= 1200 ? 20.0 : median <= 2500 ? 14.0 : median <= 5000 ? 7.0 : 0.0;
    return InstagramCompatibilityScore(score: (reachability + latencyScore).clamp(0.0,100.0).toDouble(), passed: successful.length, total: results.length, medianLatencyMs: median);
  }
}

/// Small public probes only; not a test of login, feed, stories, Reels or app telemetry.
class InstagramDiagnostics {
  static const _maxBytes = 32 * 1024;
  static const targets = <({String name, String url, String accept})>[
    (name: 'Instagram web', url: 'https://www.instagram.com/robots.txt', accept: 'text/plain,*/*'),
    (name: 'Instagram static image', url: 'https://static.cdninstagram.com/rsrc.php/yr/r/rzWiSjZRxk5.webp', accept: 'image/webp,image/*,*/*'),
  ];
  static Future<List<InstagramProbeResult>> run({void Function(String message)? onProgress}) async {
    final results = <InstagramProbeResult>[];
    for (final target in targets) {
      onProgress?.call('بررسی مسیر ' + target.name + '…');
      final uri = Uri.parse(target.url);
      final watch = Stopwatch()..start();
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 5)..maxConnectionsPerHost = 1;
      int? status; var contentType = ''; var bytes = 0; String? error;
      try {
        final request = await client.getUrl(uri).timeout(const Duration(seconds: 6));
        request.followRedirects = false;
        request.headers..set(HttpHeaders.userAgentHeader, 'Click2Ray-Diagnostic/1.0')..set(HttpHeaders.acceptHeader, target.accept)..set(HttpHeaders.rangeHeader, 'bytes=0-' + (_maxBytes - 1).toString())..set(HttpHeaders.cacheControlHeader, 'no-cache');
        final response = await request.close().timeout(const Duration(seconds: 6));
        final responseStatus = response.statusCode;
        status = responseStatus;
        contentType = response.headers.contentType?.mimeType ?? '';
        await for (final chunk in response.timeout(const Duration(seconds: 5))) {
          final remaining = _maxBytes - bytes;
          if (chunk.length > remaining) { bytes += remaining; break; }
          bytes += chunk.length;
          if (bytes >= _maxBytes) break;
        }
        if (responseStatus < 200 || responseStatus >= 300) { error = 'HTTP ' + responseStatus.toString(); }
        else if (bytes == 0) { error = 'پاسخ خالی بود'; }
        else if (target.name != 'Instagram web' && !contentType.toLowerCase().startsWith('image/')) { error = 'نوع محتوای تصویر معتبر نبود'; }
      } on TimeoutException { error = 'مهلت اتصال یا دریافت تمام شد'; }
      on SocketException { error = 'اتصال شبکه یا DNS ناموفق بود'; }
      on HandshakeException { error = 'برقراری TLS ناموفق بود'; }
      catch (exception) { error = 'خطای دریافت: ' + exception.runtimeType.toString(); }
      finally { client.close(force: true); watch.stop(); }
      results.add(InstagramProbeResult(name: target.name, host: uri.host, statusCode: status, contentType: contentType, bytesReceived: bytes, elapsed: watch.elapsed, error: error));
    }
    return results;
  }
}
