import 'dart:convert';

/// Safe text decoding and extraction for supported V2Ray share links.
class ConfigText {
  static const int maxSubscriptionBytes = 2 * 1024 * 1024;

  static final RegExp _scheme = RegExp(
    r'^(vless|vmess|trojan|ss|socks|hy|hy2|hysteria|hysteria2)://',
    caseSensitive: false,
  );

  static bool hasSupportedScheme(String value) =>
      _scheme.hasMatch(value.replaceFirst('\uFEFF', '').trim());

  /// Accepts plain text or a Base64-encoded subscription body.
  /// Throws [FormatException] for oversized or unrecognized content.
  static String decodeSubscription(String body) {
    if (utf8.encode(body).length > maxSubscriptionBytes) {
      throw const FormatException('حجم اشتراک بیشتر از ۲ مگابایت است');
    }
    final value = body.replaceFirst('\uFEFF', '').trim();
    if (value.isEmpty) {
      throw const FormatException('اشتراک خالی است');
    }
    if (value.contains('://')) return value;
    try {
      final compact = value.replaceAll(RegExp(r'\s+'), '')
          .replaceAll('-', '+').replaceAll('_', '/');
      final decoded = utf8.decode(
        base64.decode(base64.normalize(compact)),
        allowMalformed: true,
      );
      if (!decoded.contains('://')) {
        throw const FormatException('قالب اشتراک قابل‌شناسایی نیست');
      }
      return decoded;
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('قالب اشتراک قابل‌شناسایی نیست');
    }
  }

  static List<String> extractLinks(String text) {
    final result = <String>{};
    for (final line in text.split(RegExp(r'\r?\n'))) {
      final value = line.replaceFirst('\uFEFF', '').trim();
      if (hasSupportedScheme(value)) result.add(value);
    }
    return result.toList(growable: false);
  }
}
