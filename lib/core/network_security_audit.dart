import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Runs public-IP and authoritative DNS observations from the app process.
/// The Android VPN service must include this package in the Xray tunnel.
class NetworkSecurityAudit {
  static const _base = 'https://dnsleak.dev';

  static Future<Map<String, dynamic>> run() async {
    final client = http.Client();
    final result = <String, dynamic>{};
    // These HTTPS probes distinguish a general VPN/DNS failure from
    // Telegram-specific endpoint reachability. Any HTTP response (including
    // 401/404) proves TCP+TLS reached the endpoint; it does not prove login.
    result['telegram'] = await _probeHttps(client, <Uri>[
      Uri.parse('https://api.telegram.org/'),
      Uri.parse('https://telegram.org/'),
    ]);

    try {
      result['ipv4'] = await _readPublicIp(
        client, Uri.parse('https://api4.ipify.org'), InternetAddressType.IPv4);
    } catch (error) {
      result['ipv4'] = 'نامشخص: ${_shortError(error)}';
    }
    try {
      result['ipv6'] = await _readPublicIp(
        client, Uri.parse('https://api6.ipify.org'), InternetAddressType.IPv6);
    } catch (error) {
      result['ipv6'] = 'در دسترس نیست: ${_shortError(error)}';
    }

    try {
      final created = await client.get(
        Uri.parse('$_base/api/new'),
        headers: const {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 10));
      if (created.statusCode != 200) {
        throw HttpException('DNS test HTTP ${created.statusCode}');
      }
      final payload = jsonDecode(created.body);
      if (payload is! Map<String, dynamic> ||
          payload['testId'] is! String ||
          payload['hostnames'] is! List) {
        throw const FormatException('پاسخ سرویس آزمون DNS معتبر نیست');
      }

      final testId = payload['testId'] as String;
      final hostnames = (payload['hostnames'] as List)
          .whereType<String>()
          .where((host) => host.isNotEmpty && host.endsWith('.t.dnsleak.dev'))
          .take(12)
          .toList();
      if (hostnames.isEmpty) {
        throw const FormatException('نام آزمایشی DNS دریافت نشد');
      }
      result['dnsRequested'] = hostnames.length;

      // Each hostname is single-use. Resolve both A and AAAA-only names via
      // Android's resolver while the app UID is inside the VPN TUN.
      await Future.wait(hostnames.map((host) async {
        final firstLabel = host.split('.').first;
        final type = RegExp(r'-q[0-9]+$').hasMatch(firstLabel)
            ? InternetAddressType.IPv6
            : InternetAddressType.IPv4;
        try {
          await InternetAddress.lookup(host, type: type)
              .timeout(const Duration(seconds: 7));
        } catch (_) {
          // The unique lookup is the test payload; an answer is not required.
        }
      }));

      await Future<void>.delayed(const Duration(milliseconds: 1200));
      Map<String, dynamic>? report;
      for (var attempt = 0; attempt < 2; attempt++) {
        final response = await client.get(
          Uri.parse('$_base/api/result/$testId'),
          headers: const {'Accept': 'application/json'},
        ).timeout(const Duration(seconds: 8));
        if (response.statusCode == 503 && attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 1500));
          continue;
        }
        if (response.statusCode != 200) {
          throw HttpException('دریافت نتیجه DNS ناموفق بود · HTTP ${response.statusCode}');
        }
        final decoded = jsonDecode(response.body);
        if (decoded is! Map<String, dynamic>) {
          throw const FormatException('ساختار نتیجه DNS معتبر نیست');
        }
        report = decoded;
        final observed = decoded['lookups'];
        if (observed is num && observed < hostnames.length && attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 1500));
          continue;
        }
        break;
      }
      if (report == null) {
        throw const FormatException('نتیجه آزمون DNS دریافت نشد');
      }
      result['dns'] = report;
    } catch (error) {
      result['dnsError'] = _shortError(error);
    } finally {
      client.close();
    }
    return result;
  }

  static Future<String> _probeHttps(http.Client client, List<Uri> endpoints) async {
    final failures = <String>[];
    for (final uri in endpoints) {
      try {
        final response = await client.get(uri, headers: const {
          'Accept': 'text/html,application/json',
        }).timeout(const Duration(seconds: 7));
        return 'دسترسی HTTPS برقرار · ${uri.host} · HTTP ${response.statusCode}';
      } catch (error) {
        failures.add('${uri.host}: ${_shortError(error)}');
      }
    }
    return 'دسترسی به endpointهای تلگرام ناموفق · ${failures.join('؛ ')}';
  }

  static Future<String> _readPublicIp(
    http.Client client,
    Uri uri,
    InternetAddressType expectedType,
  ) async {
    final response = await client.get(
      uri,
      headers: const {'Accept': 'text/plain'},
    ).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      throw HttpException('HTTP ${response.statusCode}');
    }
    final value = response.body.trim();
    final address = InternetAddress.tryParse(value);
    if (address == null || address.type != expectedType) {
      throw const FormatException('IP معتبر دریافت نشد');
    }
    return value;
  }

  static String _shortError(Object error) {
    if (error is SocketException) return 'مسیر شبکه یا DNS پاسخ نداد';
    if (error is TimeoutException) return 'مهلت پاسخ تمام شد';
    if (error is FormatException) return error.message;
    if (error is HttpException) return error.message;
    return 'ارتباط با سرویس آزمون برقرار نشد';
  }
}
