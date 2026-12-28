import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

class PublicIpObservation {
  const PublicIpObservation({required this.provider, required this.ip});

  final String provider;
  final String ip;
}

class PublicIpProbe {
  PublicIpProbe({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static final _providers = <({String id, Uri uri, bool json})>[
    (id: 'ipify', uri: Uri.parse('https://api.ipify.org?format=json'), json: true),
    (id: 'aws-checkip', uri: Uri.parse('https://checkip.amazonaws.com/'), json: false),
    (id: 'ifconfig-me', uri: Uri.parse('https://ifconfig.me/ip'), json: false),
  ];

  Future<PublicIpObservation?> fetch({String? preferredProvider}) async {
    final providers = preferredProvider == null
        ? _providers
        : _providers.where((provider) => provider.id == preferredProvider);
    for (final provider in providers) {
      try {
        final response = await _client.get(
          provider.uri,
          headers: const {'Cache-Control': 'no-cache', 'Pragma': 'no-cache'},
        ).timeout(const Duration(seconds: 4));
        if (response.statusCode != 200) continue;
        final body = response.body.trim();
        final decoded = provider.json ? jsonDecode(body) : body;
        final value = decoded is Map ? decoded['ip'] : decoded;
        if (value is! String || !_isPublicIp(value.trim())) continue;
        return PublicIpObservation(provider: provider.id, ip: value.trim());
      } catch (_) {
        // A failed public endpoint must not prevent trying the next one.
      }
    }
    return null;
  }

  static bool _isPublicIp(String value) {
    final address = InternetAddress.tryParse(value);
    if (address == null || address.isLoopback || address.isLinkLocal) return false;
    final bytes = address.rawAddress;
    if (address.type == InternetAddressType.IPv4) {
      final a = bytes[0], b = bytes[1];
      if (a == 0 || a == 10 || a == 127 || a >= 224) return false;
      if (a == 100 && b >= 64 && b <= 127) return false;
      if (a == 169 && b == 254) return false;
      if (a == 172 && b >= 16 && b <= 31) return false;
      if (a == 192 && b == 168) return false;
      if (a == 192 && b == 0) return false;
      if (a == 192 && b == 2) return false;
      if (a == 198 && (b == 18 || b == 19 || b == 51)) return false;
      if (a == 203 && b == 0) return false;
      return true;
    }
    if (address.type == InternetAddressType.IPv6) {
      // Public IPv6 unicast currently belongs to 2000::/3. Reject special,
      // local, multicast, mapped and documentation-only ranges.
      if (bytes[0] < 0x20 || bytes[0] > 0x3f) return false;
      if (bytes[0] == 0x20 && bytes[1] == 0x01 &&
          bytes[2] == 0x0d && bytes[3] == 0xb8) return false;
      if (bytes.take(10).every((byte) => byte == 0) &&
          bytes[10] == 0xff && bytes[11] == 0xff) return false;
      return true;
    }
    return false;
  }

  void close() => _client.close();
}
