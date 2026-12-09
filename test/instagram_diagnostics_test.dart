import 'package:flutter_test/flutter_test.dart';
import 'package:click2ray/core/instagram_diagnostics.dart';

void main() {
  test('scores reachable endpoints and latency', () {
    final results = [
      InstagramProbeResult(name: 'Instagram web', host: 'www.instagram.com', statusCode: 200, contentType: 'text/plain', bytesReceived: 1200, elapsed: const Duration(milliseconds: 400), error: null),
      InstagramProbeResult(name: 'Instagram static image', host: 'static.cdninstagram.com', statusCode: 200, contentType: 'image/webp', bytesReceived: 8000, elapsed: const Duration(milliseconds: 800), error: null),
    ];
    final score = InstagramCompatibilityScore.from(results);
    expect(score.passed, 2); expect(score.total, 2); expect(score.score, 95); expect(score.medianLatencyMs, 800);
  });
  test('failed and empty responses do not count as compatible', () {
    final results = [
      InstagramProbeResult(name: 'Instagram web', host: 'www.instagram.com', statusCode: 403, contentType: 'text/html', bytesReceived: 500, elapsed: const Duration(milliseconds: 300), error: 'HTTP 403'),
      InstagramProbeResult(name: 'Instagram static image', host: 'static.cdninstagram.com', statusCode: 200, contentType: 'image/webp', bytesReceived: 0, elapsed: const Duration(milliseconds: 900), error: 'empty'),
    ];
    final score = InstagramCompatibilityScore.from(results);
    expect(score.passed, 0); expect(score.score, 0); expect(score.medianLatencyMs, isNull);
  });
}
