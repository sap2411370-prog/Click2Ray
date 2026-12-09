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

  bool get dnsSucceeded => dns.startsWith('موفق');
  bool get httpsSucceeded => tlsHttp.startsWith('TLS OK');

  String get diagnosis {
    if (!dnsSucceeded && httpsSucceeded) return 'ناسازگاری در نتیجه DNS؛ HTTPS با وجود خطای DNS برقرار شده است';
    if (!dnsSucceeded && !httpsSucceeded) return 'DNS و اتصال HTTPS هر دو ناموفق‌اند';
    if (dnsSucceeded && !httpsSucceeded) return 'DNS پاسخ می‌دهد، اما اتصال TLS/HTTPS برقرار نشده است';
    return 'DNS و TLS برقرارند؛ کد HTTP به‌تنهایی نشانه مسدود بودن نیست';
  }

  String toReportLine() =>
      '$name | DNS: $dns | HTTPS: $tlsHttp | ${elapsed.inMilliseconds} ms | $diagnosis | $detail';
}

class NetworkDiagnosticSummary {
  const NetworkDiagnosticSummary(this.title, this.detail);

  final String title;
  final String detail;

  static NetworkDiagnosticSummary from(List<EndpointProbeResult> results) {
    if (results.isEmpty) {
      return const NetworkDiagnosticSummary('آزمونی انجام نشده', 'برای تشخیص، آزمون مقصدها را اجرا کنید.');
    }
    final dnsOk = results.where((item) => item.dnsSucceeded).length;
    final httpsOk = results.where((item) => item.httpsSucceeded).length;
    if (httpsOk == results.length) {
      return const NetworkDiagnosticSummary(
        'دسترسی HTTPS به همه مقصدهای آزمون برقرار است',
        'اگر دریافت اشتراک همچنان ناموفق است، احتمالاً مشکل به منبع خاص، پاسخ سرور یا محدودیت همان مقصد مربوط است؛ نه قطعی کامل اینترنت.',
      );
    }
    if (httpsOk > 0) {
      return NetworkDiagnosticSummary(
        'اختلال مقصدی یا محدودیت دسترسی مشاهده شد',
        '$httpsOk از ${results.length} مقصد HTTPS موفق داشتند. مقصدهای ناموفق را جداگانه بررسی کنید؛ این نتیجه به‌تنهایی علت فیلترینگ را اثبات نمی‌کند.',
      );
    }
    if (dnsOk == 0) {
      return const NetworkDiagnosticSummary(
        'اختلال گسترده DNS و HTTPS',
        'هیچ‌یک از مقصدها DNS و HTTPS موفق نداشتند. اتصال پایه، DNS دستگاه، شبکه Wi‑Fi/دیتا و محدودیت‌های شبکه را بررسی کنید.',
      );
    }
    return NetworkDiagnosticSummary(
      'DNS برقرار است اما HTTPS به مقصدها نمی‌رسد',
      '$dnsOk از ${results.length} مقصد DNS موفق داشتند ولی هیچ اتصال HTTPS موفق نبود؛ احتمال اختلال مسیر، TLS یا محدودیت دسترسی وجود دارد.',
    );
  }
}

/// Tests DNS resolution and HTTPS/TLS reachability separately without bypassing
/// certificate validation or changing the device network configuration.
class NetworkEndpointDiagnostics {
  static const endpoints = <({String name, String url})>[
    (name: 'GitHub API', url: 'https://api.github.com/rate_limit'),
    (name: 'GitHub Raw', url: 'https://raw.githubusercontent.com/'),
    (name: 'GitHub Web', url: 'https://github.com/'),
    (name: 'VlessForu feed', url: 'https://sub.vlessfo.ru/vlessforu/working_configs.txt'),
    (name: 'Radikal feed', url: 'https://raw.githubusercontent.com/0xRadikal/Free-v2ray-Configs/main/top100.txt'),
    (name: 'Matin feed', url: 'https://raw.githubusercontent.com/MatinGhanbari/v2ray-configs/main/subscriptions/v2ray/super-sub.txt'),
  ];

  // These probes are diagnostic indicators for service reachability, not
  // automated tests of the Telegram or Instagram applications themselves.
  static const serviceEndpoints = <({String name, String url})>[
    (name: 'Instagram · Web', url: 'https://www.instagram.com/'),
    (name: 'Instagram · API', url: 'https://i.instagram.com/api/v1/'),
    (name: 'Instagram · Media CDN', url: 'https://scontent.cdninstagram.com/'),
    (name: 'Instagram · Static CDN', url: 'https://static.cdninstagram.com/'),
    (name: 'Telegram · Web', url: 'https://telegram.org/'),
    (name: 'Telegram · API', url: 'https://api.telegram.org/'),
    (name: 'Telegram · Web endpoint', url: 'https://t.me/'),
  ];

  static Future<List<EndpointProbeResult>> run({
    void Function(String message)? onProgress,
    List<({String name, String url})>? targets,
  }) async {
    final results = <EndpointProbeResult>[];
    for (final endpoint in targets ?? endpoints) {
      onProgress?.call('بررسی ${endpoint.name}…');
      final watch = Stopwatch()..start();
      var dns = 'نامشخص';
      var tlsHttp = 'آزمایش‌نشده';
      var detail = '';
      try {
        final addresses = await InternetAddress.lookup(Uri.parse(endpoint.url).host)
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
        final request = await client.getUrl(Uri.parse(endpoint.url))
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
        url: Uri.parse(endpoint.url).host,
        dns: dns,
        tlsHttp: tlsHttp,
        detail: detail,
        elapsed: watch.elapsed,
      ));
    }
    return results;
  }
}
