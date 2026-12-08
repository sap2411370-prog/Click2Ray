import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Runs probes from the app process. The Android VPN service must include this
/// package in the tunnel for these observations to represent the VPN path.
class NetworkSecurityAudit {
  static const _base = 'https://dnsleak.dev';

  static Future<Map<String, dynamic>> run() async {
    final client = http.Client();
    final result = <String, dynamic>{};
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

      // Each hostname is single-use. Resolve both A and AAAA-only test names
      // through Android's resolver while the app UID is inside the VPN TUN.
      await Future.wait(hostnames.map((host) async {
        final type = RegExp(r'-q[0-9]+\.t\.dnsleak\.dev).hasMatch(host)
            ? InternetAddressType.IPv6
            : InternetAddressType.IPv4;
        try {
          await InternetAddress.lookup(host, type: type)
              .timeout(const Duration(seconds: 7));
        } catch (_) {
          // The unique lookup itself is the test payload; no answer is expected
          // for every family on every network.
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

  static Future<String> _readPublicIp(
    http.Client client,
    Uri uri,
    InternetAddressType expectedType,
  ) async {
    final response = await client.get(uri, headers: const {'Accept': 'text/plain'})
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) throw HttpException('HTTP ${response.statusCode}');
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
).hasMatch(host)
            ? InternetAddressType.IPv6
            : InternetAddressType.IPv4;
        try {
          await InternetAddress.lookup(host, type: type)
              .timeout(const Duration(seconds: 7));
        } catch (_) {
          // The unique lookup itself is the test payload; no answer is expected
          // for every family on every network.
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

  static Future<String> _readPublicIp(
    http.Client client,
    Uri uri,
    InternetAddressType expectedType,
  ) async {
    final response = await client.get(uri, headers: const {'Accept': 'text/plain'})
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) throw HttpException('HTTP ${response.statusCode}');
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
