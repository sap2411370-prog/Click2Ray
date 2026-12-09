import 'dart:convert';

/// Structural preflight only. A passing result does NOT mean the endpoint is
/// reachable, the handshake succeeds, or traffic can pass through a VPN tunnel.
class ConfigPreflightResult {
  const ConfigPreflightResult({
    required this.valid,
    required this.protocol,
    required this.host,
    required this.port,
    required this.reason,
    this.requiresTlsHandshake = false,
  });

  final bool valid;
  final String protocol;
  final String host;
  final int port;
  final String reason;
  final bool requiresTlsHandshake;
}

class ConfigPreflightValidator {
  const ConfigPreflightValidator();

  static const supportedProtocols = <String>{
    'vless', 'vmess', 'trojan', 'ss', 'hy2', 'hysteria2', 'tuic',
  };

  ConfigPreflightResult validate(String raw) {
    final value = raw.trim();
    final uri = Uri.tryParse(value);
    if (uri == null || uri.scheme.isEmpty) {
      return _invalid('unknown', 'ساختار لینک قابل‌خواندن نیست');
    }
    final protocol = uri.scheme.toLowerCase();
    if (!supportedProtocols.contains(protocol)) {
      return _invalid(protocol, 'پروتکل پشتیبانی نمی‌شود');
    }

    if (protocol == 'vmess') return _validateVmess(value);
    if (protocol == 'ss') return _validateShadowsocks(uri);

    if (uri.host.isEmpty || uri.port < 1 || uri.port > 65535) {
      return _invalid(protocol, 'دامنه یا پورت سرور ناقص است');
    }
    if (uri.userInfo.trim().isEmpty) {
      return _invalid(protocol, 'اطلاعات احراز هویت وجود ندارد');
    }

    if (protocol == 'vless') {
      final id = uri.userInfo.split(':').first;
      if (!_isUuid(id)) return _invalid(protocol, 'شناسه UUID معتبر نیست');
      final security = (uri.queryParameters['security'] ?? 'none').toLowerCase();
      if (security == 'reality') {
        final publicKey = uri.queryParameters['pbk'] ??
            uri.queryParameters['publicKey'];
        if (publicKey == null || publicKey.trim().isEmpty) {
          return _invalid(protocol, 'کلید عمومی Reality وجود ندارد');
        }
      }
      if (!{'none', 'tls', 'reality'}.contains(security)) {
        return _invalid(protocol, 'نوع امنیت TLS/Reality ناشناخته است');
      }
      return ConfigPreflightResult(
        valid: true,
        protocol: protocol,
        host: uri.host,
        port: uri.port,
        reason: 'ساختار VLESS قابل‌قبول است؛ اتصال هنوز آزمایش نشده',
        requiresTlsHandshake: security == 'tls' || security == 'reality',
      );
    }

    if (protocol == 'trojan' && uri.userInfo.isEmpty) {
      return _invalid(protocol, 'رمز عبور Trojan وجود ندارد');
    }
    if ((protocol == 'hy2' || protocol == 'hysteria2') &&
        uri.userInfo.isEmpty) {
      return _invalid(protocol, 'رمز عبور Hysteria2 وجود ندارد');
    }
    return ConfigPreflightResult(
      valid: true,
      protocol: protocol,
      host: uri.host,
      port: uri.port,
      reason: 'ساختار لینک قابل‌قبول است؛ اتصال هنوز آزمایش نشده',
      requiresTlsHandshake: true,
    );
  }

  ConfigPreflightResult _validateVmess(String raw) {
    final encoded = raw.substring(raw.indexOf('://') + 3).split('#').first.trim();
    try {
      final decoded = utf8.decode(base64.decode(base64.normalize(encoded)));
      final data = jsonDecode(decoded);
      if (data is! Map) return _invalid('vmess', 'داده VMess معتبر نیست');
      final host = (data['add'] ?? '').toString().trim();
      final port = int.tryParse((data['port'] ?? '').toString()) ?? 0;
      final id = (data['id'] ?? '').toString().trim();
      if (host.isEmpty || port < 1 || port > 65535 || id.isEmpty) {
        return _invalid('vmess', 'آدرس، پورت یا شناسه VMess ناقص است');
      }
      return ConfigPreflightResult(
        valid: true,
        protocol: 'vmess',
        host: host,
        port: port,
        reason: 'ساختار VMess قابل‌قبول است؛ اتصال هنوز آزمایش نشده',
        requiresTlsHandshake: (data['tls'] ?? '').toString().isNotEmpty,
      );
    } catch (_) {
      return _invalid('vmess', 'داده Base64/JSON کانفیگ VMess قابل‌خواندن نیست');
    }
  }

  ConfigPreflightResult _validateShadowsocks(Uri uri) {
    if (uri.host.isNotEmpty && uri.port > 0 && uri.userInfo.isNotEmpty) {
      return ConfigPreflightResult(
        valid: true, protocol: 'ss', host: uri.host, port: uri.port,
        reason: 'ساختار Shadowsocks قابل‌قبول است؛ اتصال هنوز آزمایش نشده',
      );
    }
    // Legacy SIP008-style links may encode method:password@host:port in base64.
    final payload = uri.host.isNotEmpty ? uri.host : uri.path;
    try {
      final decoded = utf8.decode(base64.decode(base64.normalize(payload)));
      final nested = Uri.parse('ss://$decoded');
      if (nested.host.isNotEmpty && nested.port > 0 &&
          nested.userInfo.isNotEmpty) {
        return ConfigPreflightResult(
          valid: true, protocol: 'ss', host: nested.host, port: nested.port,
          reason: 'ساختار Shadowsocks قابل‌قبول است؛ اتصال هنوز آزمایش نشده',
        );
      }
    } catch (_) {}
    return _invalid('ss', 'اطلاعات سرور یا احراز هویت Shadowsocks ناقص است');
  }

  bool _isUuid(String value) => RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  ).hasMatch(value);

  ConfigPreflightResult _invalid(String protocol, String reason) =>
      ConfigPreflightResult(
        valid: false, protocol: protocol, host: '', port: 0, reason: reason,
      );
}
