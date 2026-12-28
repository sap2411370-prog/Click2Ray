import 'dart:convert';
import 'dart:io';

/// Pure helpers for Xray runtime configuration and dual-stack VPN routes.
class NetworkConfig {
  NetworkConfig._();

  /// Included routes used when local-network bypass is enabled.
  /// IPv4 public ranges are retained; IPv6 global-unicast space is included
  /// without capturing ULA, link-local, loopback, or multicast destinations.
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
    '2000::/3',
  ];

  static bool isValidIpv4(String value) {
    final parts = value.split('.');
    if (parts.length != 4) return false;
    for (final part in parts) {
      if (part.isEmpty || part.length > 3 ||
          (part.length > 1 && part.startsWith('0')) ||
          !part.codeUnits.every((unit) => unit >= 48 && unit <= 57)) {
        return false;
      }
      final octet = int.tryParse(part);
      if (octet == null || octet < 0 || octet > 255) return false;
    }
    return true;
  }

  /// Accepts a literal IPv4 or IPv6 address, but not a scoped or bracketed URI host.
  static bool isValidIpAddress(String value) {
    final input = value.trim();
    if (input.isEmpty || input.contains('%') ||
        input.startsWith('[') || input.endsWith(']')) return false;
    final address = InternetAddress.tryParse(input);
    if (address == null) return false;
    if (address.type == InternetAddressType.IPv4) {
      return isValidIpv4(input);
    }
    return address.type == InternetAddressType.IPv6 &&
        address.rawAddress.length == 16;
  }

  /// Rejects local, private, reserved, and non-routable subscription hosts.
  static bool isPublicInternetAddress(String value) {
    if (!isValidIpAddress(value)) return false;
    final address = InternetAddress.tryParse(value)!;
    if (address.isLoopback || address.isLinkLocal || address.isMulticast) {
      return false;
    }
    final bytes = address.rawAddress;
    if (address.type == InternetAddressType.IPv4) {
      return _isPublicIpv4(bytes);
    }
    if (bytes.length != 16 || bytes.every((byte) => byte == 0)) return false;

    // IPv4-mapped IPv6 addresses inherit the embedded IPv4 classification.
    if (bytes.take(10).every((byte) => byte == 0) &&
        bytes[10] == 255 && bytes[11] == 255) {
      return _isPublicIpv4(bytes.sublist(12));
    }
    // IPv4-compatible and other ::/96 special forms are not destinations.
    if (bytes.take(12).every((byte) => byte == 0)) return false;

    // Only IPv6 global-unicast space (2000::/3) is accepted.
    if ((bytes[0] & 0xe0) != 0x20) return false;

    // 2001::/23 is special-purpose. Permit only IANA allocations marked
    // globally reachable by the current special-purpose address registry.
    if (bytes[0] == 0x20 && bytes[1] == 0x01 &&
        bytes[2] <= 0x01) {
      final globallyReachable2001 =
          (bytes[2] == 0 && bytes[3] == 1 &&
              bytes.sublist(4, 15).every((byte) => byte == 0) &&
              bytes[15] >= 1 && bytes[15] <= 3) ||
          (bytes[2] == 0 && bytes[3] == 3) ||
          (bytes[2] == 0 && bytes[3] == 4 &&
              bytes[4] == 1 && bytes[5] == 0x12) ||
          (bytes[2] == 0 && (bytes[3] & 0xf0) == 0x20) ||
          (bytes[2] == 0 && (bytes[3] & 0xf0) == 0x30);
      if (!globallyReachable2001) return false;
    }
    // Documentation and transition prefixes are not public destinations.
    if (bytes[0] == 0x20 && bytes[1] == 0x01 &&
        bytes[2] == 0x0d && bytes[3] == 0xb8) return false;
    if (bytes[0] == 0x20 && bytes[1] == 0x02) return false;
    if (bytes[0] == 0x3f && bytes[1] == 0xff &&
        (bytes[2] & 0xf0) == 0x00) return false;
    return true;
  }

  static bool _isPublicIpv4(List<int> b) {
    if (b.length != 4) return false;
    final a = b[0], second = b[1], third = b[2];
    if (a == 0 || a == 10 || a == 127 || a >= 224) return false;
    if (a == 100 && second >= 64 && second <= 127) return false;
    if (a == 169 && second == 254) return false;
    if (a == 172 && second >= 16 && second <= 31) return false;
    if (a == 192 && (second == 168 || second == 0 ||
        (second == 88 && third == 99))) return false;
    if (a == 198 && (second == 18 || second == 19 ||
        (second == 51 && third == 100))) return false;
    if (a == 203 && second == 0 && third == 113) return false;
    return true;
  }

  /// Applies one or more IPv4/IPv6 DNS resolvers and enables A + AAAA lookups.
  static String withDns(String source, String address) =>
      withDnsServers(source, <String>[address]);

  static String withDnsServers(String source, List<String> addresses) {
    final servers = addresses.map((address) => address.trim()).toSet().toList();
    if (servers.isEmpty || servers.any((address) => !isValidIpAddress(address))) {
      throw const FormatException('آدرس DNS باید IPv4 یا IPv6 معتبر باشد');
    }
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('ساختار پیکربندی Xray معتبر نیست');
    }
    final existingDns = decoded['dns'];
    final dns = existingDns is Map
        ? Map<String, dynamic>.from(existingDns)
        : <String, dynamic>{};
    dns['servers'] = servers;
    dns['queryStrategy'] = 'UseIP';
    decoded['dns'] = dns;
    return jsonEncode(decoded);
  }

  /// True when an IPv4 or IPv6 address is covered by the included VPN routes.
  static bool isCoveredByVpnRoutes(String address) {
    if (!isValidIpAddress(address)) {
      throw const FormatException('آدرس IP معتبر نیست');
    }
    final parsed = InternetAddress.tryParse(address)!;
    for (final subnet in bypassLanSubnets) {
      final parts = subnet.split('/');
      final network = InternetAddress.tryParse(parts[0]);
      if (network == null || network.type != parsed.type) continue;
      final prefix = int.parse(parts[1]);
      if (parsed.type == InternetAddressType.IPv4) {
        final value = _ipv4ToInt(address);
        final networkValue = _ipv4ToInt(parts[0]);
        final mask = prefix == 0 ? 0 :
            (0xffffffff << (32 - prefix)) & 0xffffffff;
        if ((value & mask) == (networkValue & mask)) return true;
      } else if (_isInIpv6Subnet(parsed.rawAddress, network.rawAddress, prefix)) {
        return true;
      }
    }
    return false;
  }

  static bool _isInIpv6Subnet(List<int> address, List<int> network, int prefix) {
    if (address.length != 16 || network.length != 16 ||
        prefix < 0 || prefix > 128) return false;
    final fullBytes = prefix ~/ 8;
    final remainingBits = prefix % 8;
    for (var i = 0; i < fullBytes; i++) {
      if (address[i] != network[i]) return false;
    }
    if (remainingBits == 0) return true;
    final mask = (0xff << (8 - remainingBits)) & 0xff;
    return (address[fullBytes] & mask) == (network[fullBytes] & mask);
  }

  static int _ipv4ToInt(String address) {
    var result = 0;
    for (final part in address.split('.')) {
      result = (result << 8) | int.parse(part);
    }
    return result;
  }
}
