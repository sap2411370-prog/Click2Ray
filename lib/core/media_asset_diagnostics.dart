import 'dart:async';
import 'dart:io';

class MediaAssetProbeResult {
  const MediaAssetProbeResult({required this.name, required this.host,
    required this.httpStatus, required this.contentType, required this.bytesReceived,
    required this.elapsed, required this.error});
  final String name, host, contentType;
  final int? httpStatus;
  final int bytesReceived;
  final Duration elapsed;
  final String? error;
  bool get passed => httpStatus != null && httpStatus! >= 200 && httpStatus! < 300 &&
      contentType.toLowerCase().startsWith('image/') && bytesReceived > 0 && error == null;
  String get statusLabel => passed ? 'دریافت تصویر موفق · $bytesReceived بایت' : 'دریافت تصویر ناموفق';
  static bool validatesResponse({required int statusCode, required String contentType,
    required int bytesReceived}) => statusCode >= 200 && statusCode < 300 &&
      contentType.toLowerCase().startsWith('image/') && bytesReceived > 0;
}

/// Retrieves small public image assets through the Android app's system route.
/// The result is not attributable to the selected VPN server unless the app
/// is explicitly routed through a local tunnel proxy. It does not test login,
/// feed loading, or video playback inside the apps.
class MediaAssetDiagnostics {
  static const assets = <({String name, String url})>[
    (name: 'Instagram · تصویر ثابت', url: 'https://static.cdninstagram.com/rsrc.php/yr/r/rzWiSjZRxk5.webp'),
    (name: 'Telegram · لوگوی عمومی', url: 'https://telegram.org/img/t_logo.png'),
  ];
  static Future<List<MediaAssetProbeResult>> run({void Function(String message)? onProgress}) async {
    final results = <MediaAssetProbeResult>[];
    for (final asset in assets) {
      onProgress?.call('دریافت آزمایشی ${asset.name}…');
      final uri = Uri.parse(asset.url);
      final watch = Stopwatch()..start();
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
      int? status; var type = ''; var bytes = 0; String? error;
      try {
        final request = await client.getUrl(uri).timeout(const Duration(seconds: 7));
        request.headers.set(HttpHeaders.userAgentHeader, 'Click2Ray-Media-Diagnostic/1.0');
        request.headers.set(HttpHeaders.acceptHeader, 'image/avif,image/webp,image/png,image/*');
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-65535');
        final response = await request.close().timeout(const Duration(seconds: 7));
        status = response.statusCode;
        type = response.headers.contentType?.mimeType ?? '';
        if (response.contentLength > 65536) {
          error = 'پاسخ تصویر از سقف ۶۴ کیلوبایت بزرگ‌تر است';
          await response.listen((_) {}).cancel();
        } else {
          await for (final chunk in response.timeout(const Duration(seconds: 7))) {
            bytes += chunk.length;
            if (bytes > 65536) {
              bytes = 0;
              error = 'حجم تصویر از سقف ۶۴ کیلوبایت بیشتر شد';
              break;
            }
          }
        }
        if (!MediaAssetProbeResult.validatesResponse(statusCode: status,
            contentType: type, bytesReceived: bytes)) error ??= 'پاسخ، تصویر معتبر و غیرخالی نبود';
      } on TimeoutException { error = 'مهلت دریافت تصویر تمام شد';
      } on SocketException { error = 'اتصال شبکه یا DNS ناموفق بود';
      } on HandshakeException { error = 'TLS ناموفق بود';
      } catch (e) { error = 'خطای دریافت: ${e.runtimeType}';
      } finally { client.close(force: true); watch.stop(); }
      results.add(MediaAssetProbeResult(name: asset.name, host: uri.host,
        httpStatus: status, contentType: type, bytesReceived: bytes,
        elapsed: watch.elapsed, error: error));
    }
    return results;
  }
}
