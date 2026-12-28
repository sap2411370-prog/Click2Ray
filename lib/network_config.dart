import 'dart:convert';
import 'dart:io';

/// Pure helpers for the Xray runtime configuration and Android VPN routes.
class NetworkConfig {
  NetworkConfig._();

  /// The plugin interprets these as included VPN routes. Private IPv4 ranges
  /// are intentionally omitted so local devices remain reachable directly.
  static const List<String> bypassLanSubnets = <String>[
    '0.0.0.0/5', '8.0.0.0/7', '11.0.0.0/8', '12.0.0.0/6',
    '16.0.0.0/4', '32.0.0.0/3',
    '64.0.0.0/3', '96.0.0.0/4', '112.0.0.0/5', '120.0.0.0/6',
    '124.0.0.0/7', '126.0.0.0/8',
    '128.0.0.0/3', '160.0.0.0/5',
    '168.0.0.0/8', '169.0.0.0/9', '169.128.0.0/10',
    '169.192.0.0/11', '169.224.0.0/12', '169.240.0.0/13',
    '169.248.0.0/14', '169.252.0.0/15', '169.255.0.0/16',
    '170.0.0.0/7', '172.0.0.0/12', '172.32.0.0/11',
    '172.64.0.0/10', '172.128.0.0/9', '173.0.0.0/8', '174.0.0.0/7',
    '176.0.0.0/4', '192.0.0.0/9', '192.128.0.0/11', '192.160.0.0/13',
    '192.169.0.0/16', '192.170.0.0/15', '192.172.0.0/14', '192.176.0.0/12',
    '192.192.0.0/10', '193.0.0.0/8', '194.0.0.0/7', '196.0.0.0/6',
    '200.0.0.0/5', '208.0.0.0/4', '240.0.0.0/4',
  ];

  static bool isValidIpv4(String value) {
    final parts = value.split('.');
    if (parts.length != 4) return false;
    for (final part in parts) {
      if (part.isEmpty || !RegExp(r'^\d{1,3}
  /// Applies the selected DNS resolver without discarding other Xray settings.
  static String withDns(String source, String address) {
    if (!isValidIpv4(address)) {
      throw const FormatException('آدرس DNS باید IPv4 معتبر باشد');
    }
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('ساختار پیکربندی Xray معتبر نیست');
    }
    final existingDns = decoded['dns'];
    final dns = existingDns is Map
        ? Map<String, dynamic>.from(existingDns)
        : <String, dynamic>{};
    dns['servers'] = <String>[address];
    decoded['dns'] = dns;
    return jsonEncode(decoded);
  }

  /// True when an IPv4 address is covered by one of the VPN's included routes.
  static bool isCoveredByVpnRoutes(String address) {
    if (!isValidIpv4(address)) {
      throw const FormatException('آدرس IPv4 معتبر نیست');
    }
    final value = _ipv4ToInt(address);
    for (final subnet in bypassLanSubnets) {
      final parts = subnet.split('/');
      final network = _ipv4ToInt(parts[0]);
      final prefix = int.parse(parts[1]);
      final mask = prefix == 0 ? 0 : (0xffffffff << (32 - prefix)) & 0xffffffff;
      if ((value & mask) == (network & mask)) return true;
    }
    return false;
  }

  static int _ipv4ToInt(String address) {
    var result = 0;
    for (final part in address.split('.')) {
      result = (result << 8) | int.parse(part);
    }
    return result;
  }
}
).hasMatch(part)) return false;
      final octet = int.tryParse(part);
      if (octet == null || octet < 0 || octet > 255) return false;
    }
    return true;
  }

  /// Rejects addresses that must never be used as remote subscription hosts.
  /// This is a defense against QR links targeting local devices or private
  /// network services; public DNS names are checked after resolution as well.
  static bool isPublicInternetAddress(String value) {
    final address = InternetAddress.tryParse(value);
    if (address == null || address.isLoopback || address.isLinkLocal ||
        address.isMulticast) return false;
    final bytes = address.rawAddress;
    if (address.type == InternetAddressType.IPv4) {
      return _isPublicIpv4(bytes);
    }
    if (bytes.length != 16) return false;
    if (bytes.every((byte) => byte == 0)) return false;
    // IPv4-mapped IPv6 addresses must be checked using their embedded IPv4.
    if (bytes.take(10).every((byte) => byte == 0) &&
        bytes[10] == 255 && bytes[11] == 255) {
      return _isPublicIpv4(bytes.sublist(12));
    }
    // Unique-local IPv6 (fc00::/7) is not globally routable.
    if ((bytes[0] & 0xfe) == 0xfc) return false;
    return true;
  }

  static bool _isPublicIpv4(List<int> b) {
    if (b.length != 4) return false;
    final a = b[0], second = b[1], third = b[2];
    if (a == 0 || a == 10 || a == 127 || a >= 224) return false;
    if (a == 100 && second >= 64 && second <= 127) return false;
    if (a == 169 && second == 254) return false;
    if (a == 172 && second >= 16 && second <= 31) return false;
    if (a == 192 && (second == 168 || second == 0 || (second == 88 && third == 99))) return false;
    if (a == 192 && second == 0 && third == 2) return false;
    if (a == 198 && (second == 18 || second == 19 || (second == 51 && third == 100))) return false;
    if (a == 203 && second == 0 && third == 113) return false;
    return true;
  }

  /// Applies the selected DNS resolver without discarding other Xray settings.
  static String withDns(String source, String address) {
    if (!isValidIpv4(address)) {
      throw const FormatException('آدرس DNS باید IPv4 معتبر باشد');
    }
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('ساختار پیکربندی Xray معتبر نیست');
    }
    final existingDns = decoded['dns'];
    final dns = existingDns is Map
        ? Map<String, dynamic>.from(existingDns)
        : <String, dynamic>{};
    dns['servers'] = <String>[address];
    decoded['dns'] = dns;
    return jsonEncode(decoded);
  }

  /// True when an IPv4 address is covered by one of the VPN's included routes.
  static bool isCoveredByVpnRoutes(String address) {
    if (!isValidIpv4(address)) {
      throw const FormatException('آدرس IPv4 معتبر نیست');
    }
    final value = _ipv4ToInt(address);
    for (final subnet in bypassLanSubnets) {
      final parts = subnet.split('/');
      final network = _ipv4ToInt(parts[0]);
      final prefix = int.parse(parts[1]);
      final mask = prefix == 0 ? 0 : (0xffffffff << (32 - prefix)) & 0xffffffff;
      if ((value & mask) == (network & mask)) return true;
    }
    return false;
  }

  static int _ipv4ToInt(String address) {
    var result = 0;
    for (final part in address.split('.')) {
      result = (result << 8) | int.parse(part);
    }
    return result;
  }
}
