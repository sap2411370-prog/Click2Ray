import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Network observations made by the app while a VPN session is active.
///
/// These checks deliberately do not claim to prove absence of DNS leaks:
/// resolver identity requires a controlled authoritative DNS test endpoint.
class NetworkSecurityAudit {
  static Future<Map<String, String>> run() async {
    final results = <String, String>{};
    final client = http.Client();
    try {
      results['ipv4'] = await _readAddress(
        client,
        Uri.parse('https://api4.ipify.org'),
        InternetAddressType.IPv4,
      );
    } catch (error) {
      results['ipv4'] = 'ناموفق: ${_shortError(error)}';
    }
    try {
      results['ipv6'] = await _readAddress(
        client,
        Uri.parse('https://api6.ipify.org'),
        InternetAddressType.IPv6,
      );
    } catch (error) {
      results['ipv6'] = 'در دسترس نیست: ${_shortError(error)}';
    }
    try {
      final addresses = await InternetAddress.lookup('dns.google')
          .timeout(const Duration(seconds: 6));
      results['dns'] = addresses.isEmpty
          ? 'ناموفق: پاسخی از DNS دریافت نشد'
          : 'حل نام دامنه موفق · ${addresses.length} پاسخ';
    } catch (error) {
      results['dns'] = 'ناموفق: ${_shortError(error)}';
    } finally {
      client.close();
    }
    results['dnsLeak'] =
        'قابل تأیید نیست؛ برای شناسایی Resolver به آزمون DNS اختصاصی نیاز است';
    return results;
  }

  static Future<String> _readAddress(
    http.Client client,
    Uri uri,
    InternetAddressType expectedType,
  ) async {
    final response = await client
        .get(uri, headers: const {'Accept': 'text/plain'})
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      throw HttpException('HTTP ${response.statusCode}');
    }
    final value = response.body.trim();
    final address = InternetAddress.tryParse(value);
    if (address == null || address.type != expectedType) {
      throw const FormatException('پاسخ IP معتبر از نوع مورد انتظار نبود');
    }
    return value;
  }

  static String _shortError(Object error) {
    if (error is SocketException) return 'شبکه یا مسیر مسدود است';
    if (error is TimeoutException) return 'مهلت پاسخ تمام شد';
    if (error is FormatException) return error.message;
    if (error is HttpException) return error.message;
    return 'ارتباط برقرار نشد';
  }
}
