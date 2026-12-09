import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// A public relay entry from the official VPN Gate CSV API.
///
/// VPN Gate's iPhone API currently exposes OpenVPN profile data. The presence
/// of an OpenVPN profile is not evidence that the same relay supports
/// SoftEther, L2TP/IPsec, or MS-SSTP.
class VpnGateServer {
  const VpnGateServer({
    required this.hostName,
    required this.ip,
    required this.score,
    required this.pingMs,
    required this.speedBytesPerSecond,
    required this.country,
    required this.countryCode,
    required this.sessions,
    required this.uptimeSeconds,
    required this.totalUsers,
    required this.totalTrafficBytes,
    required this.logPolicy,
    required this.operator,
    required this.message,
    required this.openVpnConfig,
  });

  final String hostName;
  final String ip;
  final int score;
  final int pingMs;
  final int speedBytesPerSecond;
  final String country;
  final String countryCode;
  final int sessions;
  final int uptimeSeconds;
  final int totalUsers;
  final int totalTrafficBytes;
  final String logPolicy;
  final String operator;
  final String message;
  final String openVpnConfig;

  bool get supportsOpenVpn => openVpnConfig.trim().isNotEmpty;
  String get id => '$hostName|$ip';

  double get speedMbps => speedBytesPerSecond * 8 / 1000000;

  String get displayName => country.isEmpty ? hostName : '$country · $hostName';

  String get connectionConfig {
    final lines = openVpnConfig.split('\n');
    return lines.map((line) {
      final trimmed = line.trim();
      if (!trimmed.toLowerCase().startsWith('remote ')) return line;
      final parts = trimmed.split(RegExp(r'\s+'));
      if (parts.length < 3) return line;
      return 'remote ' + ip + ' ' + parts.skip(2).join(' ');
    }).join('\n');
  }
}

class VpnGateCatalogReport {
  const VpnGateCatalogReport({
    required this.servers,
    required this.fetchedAt,
    this.errors = const [],
  });

  final List<VpnGateServer> servers;
  final DateTime fetchedAt;
  final List<String> errors;
}

/// Fetches the public relay list from VPN Gate over HTTPS with a strict
/// response-size limit. This catalog is separate from Xray subscription nodes.
class VpnGateCatalog {
  VpnGateCatalog({http.Client? client}) : _client = client ?? http.Client();

  static final Uri endpoint = Uri.parse('https://www.vpngate.net/api/iphone/');
  static const int maxResponseBytes = 4 * 1024 * 1024;
  final http.Client _client;

  Future<VpnGateCatalogReport> fetch() async {
    if (endpoint.scheme != 'https' || endpoint.host != 'www.vpngate.net') {
      throw StateError('VPN Gate endpoint is not trusted');
    }
    final request = http.Request('GET', endpoint)
      ..headers.addAll(const {
        'User-Agent': 'Click2Ray-VPNGate/1.0',
        'Accept': 'text/plain',
        'Cache-Control': 'no-cache',
      });
    final response = await _client.send(request).timeout(
      const Duration(seconds: 12),
    );
    if (response.statusCode != 200) {
      throw HttpException('VPN Gate HTTP ${response.statusCode}');
    }
    final bytes = <int>[];
    await for (final chunk in response.stream.timeout(
      const Duration(seconds: 12),
    )) {
      if (bytes.length + chunk.length > maxResponseBytes) {
        throw const FormatException('VPN Gate response exceeded size limit');
      }
      bytes.addAll(chunk);
    }
    final body = utf8.decode(bytes, allowMalformed: false);
    final rows = _parseCsv(body);
    if (rows.length < 3 || rows.first.isEmpty || rows[1].isEmpty) {
      throw const FormatException('VPN Gate CSV header is missing');
    }
    final header = rows[1].map((value) => value.trim()).toList();
    final index = <String, int>{
      for (var i = 0; i < header.length; i++) header[i]: i,
    };
    final required = <String>[
      'HostName', 'IP', 'Score', 'Ping', 'Speed', 'CountryLong',
      'CountryShort', 'NumVpnSessions', 'Uptime', 'TotalUsers',
      'TotalTraffic', 'LogType', 'Operator', 'Message',
      'OpenVPN_ConfigData_Base64',
    ];
    if (required.any((key) => !index.containsKey(key))) {
      throw const FormatException('VPN Gate CSV schema is not recognized');
    }

    String field(List<String> row, String name) {
      final i = index[name]!;
      return i < row.length ? row[i].trim() : '';
    }

    int number(List<String> row, String name) =>
        int.tryParse(field(row, name)) ?? 0;

    final servers = <VpnGateServer>[];
    final seen = <String>{};
    for (final row in rows.skip(2)) {
      if (row.isEmpty) continue;
      final host = field(row, 'HostName');
      final ip = field(row, 'IP');
      if (host.isEmpty || !_isPublicIpv4(ip) || !seen.add('$host|$ip')) continue;
      final config = _decodeProfile(field(row, 'OpenVPN_ConfigData_Base64'));
      servers.add(VpnGateServer(
        hostName: host,
        ip: ip,
        score: number(row, 'Score'),
        pingMs: number(row, 'Ping'),
        speedBytesPerSecond: number(row, 'Speed'),
        country: field(row, 'CountryLong'),
        countryCode: field(row, 'CountryShort'),
        sessions: number(row, 'NumVpnSessions'),
        uptimeSeconds: number(row, 'Uptime'),
        totalUsers: number(row, 'TotalUsers'),
        totalTrafficBytes: number(row, 'TotalTraffic'),
        logPolicy: field(row, 'LogType'),
        operator: field(row, 'Operator'),
        message: field(row, 'Message'),
        openVpnConfig: config,
      ));
    }
    servers.sort((a, b) {
      final aPing = a.pingMs > 0 ? a.pingMs : 1 << 30;
      final bPing = b.pingMs > 0 ? b.pingMs : 1 << 30;
      final pingOrder = aPing.compareTo(bPing);
      return pingOrder != 0 ? pingOrder : b.score.compareTo(a.score);
    });
    return VpnGateCatalogReport(
      servers: servers,
      fetchedAt: DateTime.now(),
    );
  }


  static bool _isPublicIpv4(String value) {
    final address = InternetAddress.tryParse(value);
    if (address == null || address.type != InternetAddressType.IPv4) return false;
    final octets = address.rawAddress;
    final a = octets[0], b = octets[1], c = octets[2];
    if (a == 0 || a == 10 || a == 127 || a >= 224) return false;
    if (a == 100 && b >= 64 && b <= 127) return false;
    if (a == 169 && b == 254) return false;
    if (a == 172 && b >= 16 && b <= 31) return false;
    if (a == 192 && b == 168) return false;
    if (a == 192 && b == 0 && (c == 0 || c == 2)) return false;
    if (a == 192 && b == 88 && c == 99) return false;
    if (a == 198 && (b == 18 || b == 19 || b == 51)) return false;
    if (a == 203 && b == 0 && c == 113) return false;
    return true;
  }

  static String _decodeProfile(String encoded) {
    if (encoded.isEmpty) return '';
    try {
      final normalized = base64.normalize(encoded.replaceAll(RegExp(r'\s+'), ''));
      final decoded = utf8.decode(base64.decode(normalized), allowMalformed: false);
      if (decoded.contains('client') && decoded.contains('remote ')) {
        return decoded;
      }
    } catch (_) {}
    return '';
  }

  /// RFC 4180-compatible CSV reader, including quoted commas and newlines.
  static List<List<String>> _parseCsv(String input) {
    final rows = <List<String>>[];
    var row = <String>[];
    final cell = StringBuffer();
    var quoted = false;
    for (var i = 0; i < input.length; i++) {
      final char = input[i];
      if (quoted) {
        if (char == '"') {
          if (i + 1 < input.length && input[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            quoted = false;
          }
        } else {
          cell.write(char);
        }
      } else if (char == '"' && cell.isEmpty) {
        quoted = true;
      } else if (char == ',') {
        row.add(cell.toString());
        cell.clear();
      } else if (char == '\n' || char == '\r') {
        if (char == '\r' && i + 1 < input.length && input[i + 1] == '\n') {
          i++;
        }
        row.add(cell.toString());
        cell.clear();
        if (row.any((value) => value.isNotEmpty)) rows.add(row);
        row = <String>[];
      } else {
        cell.write(char);
      }
    }
    if (cell.isNotEmpty || row.isNotEmpty) {
      row.add(cell.toString());
      rows.add(row);
    }
    return rows;
  }

  void close() => _client.close();
}
