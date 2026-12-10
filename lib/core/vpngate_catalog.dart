import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:crypto/crypto.dart';

import 'vpngate_html_protocols.dart';

/// A public relay entry from VPN Gate's official CSV API and server table.
///
/// The CSV supplies the OpenVPN profile; additional protocol ports and
/// capability flags are supplemented from the official live HTML server table.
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
    this.openVpnTcpPort = 0,
    this.openVpnUdpPort = 0,
    this.softEtherTcpPort = 0,
    this.softEtherUdpAdvertised = false,
    this.l2tpSupported = false,
    this.sstpSupported = false,
    this.sstpPort = 0,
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
  final int openVpnTcpPort;
  final int openVpnUdpPort;
  final int softEtherTcpPort;
  final bool softEtherUdpAdvertised;
  final bool l2tpSupported;
  final bool sstpSupported;
  final int sstpPort;

  bool get supportsOpenVpn => openVpnConfig.trim().isNotEmpty;
  bool get supportsSoftEther => softEtherTcpPort > 0;
  bool get supportsSstp => sstpSupported;
  bool get supportsL2tp => l2tpSupported;
  String get id => '$hostName|$ip';

  Map<String, Object?> toJson() => {
    'hostName': hostName,
    'ip': ip,
    'score': score,
    'pingMs': pingMs,
    'speedBytesPerSecond': speedBytesPerSecond,
    'country': country,
    'countryCode': countryCode,
    'sessions': sessions,
    'uptimeSeconds': uptimeSeconds,
    'totalUsers': totalUsers,
    'totalTrafficBytes': totalTrafficBytes,
    'logPolicy': logPolicy,
    'operator': operator,
    'message': message,
    'openVpnConfig': openVpnConfig,
    'openVpnTcpPort': openVpnTcpPort,
    'openVpnUdpPort': openVpnUdpPort,
    'softEtherTcpPort': softEtherTcpPort,
    'softEtherUdpAdvertised': softEtherUdpAdvertised,
    'l2tpSupported': l2tpSupported,
    'sstpSupported': sstpSupported,
    'sstpPort': sstpPort,
  };

  factory VpnGateServer.fromJson(Map<String, dynamic> json) {
    int integer(String key) => (json[key] as num?)?.toInt() ?? 0;
    String string(String key) => json[key] as String? ?? '';
    bool boolean(String key) => json[key] as bool? ?? false;
    final server = VpnGateServer(
      hostName: string('hostName'),
      ip: string('ip'),
      score: integer('score'),
      pingMs: integer('pingMs'),
      speedBytesPerSecond: integer('speedBytesPerSecond'),
      country: string('country'),
      countryCode: string('countryCode'),
      sessions: integer('sessions'),
      uptimeSeconds: integer('uptimeSeconds'),
      totalUsers: integer('totalUsers'),
      totalTrafficBytes: integer('totalTrafficBytes'),
      logPolicy: string('logPolicy'),
      operator: string('operator'),
      message: string('message'),
      openVpnConfig: string('openVpnConfig'),
      openVpnTcpPort: integer('openVpnTcpPort'),
      openVpnUdpPort: integer('openVpnUdpPort'),
      softEtherTcpPort: integer('softEtherTcpPort'),
      softEtherUdpAdvertised: boolean('softEtherUdpAdvertised'),
      l2tpSupported: boolean('l2tpSupported'),
      sstpSupported: boolean('sstpSupported'),
      sstpPort: integer('sstpPort'),
    );
    if (server.hostName.isEmpty || !_isValidCachedIpv4(server.ip) ||
        !server.supportsOpenVpn) {
      throw const FormatException('Invalid cached VPN Gate server');
    }
    return server;
  }

  static bool _isValidCachedIpv4(String value) {
    final address = InternetAddress.tryParse(value);
    return address != null && address.type == InternetAddressType.IPv4;
  }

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
    this.protocolMetadataAvailable = false,
    this.rawRows = 0,
    this.rejectedRows = 0,
    this.source = 'https://www.vpngate.net/api/iphone/',
  });

  final List<VpnGateServer> servers;
  final DateTime fetchedAt;
  final List<String> errors;
  final bool protocolMetadataAvailable;
  final int rawRows;
  final int rejectedRows;
  final String source;
}

/// Fetches the public relay list from VPN Gate over HTTPS with a strict
/// response-size limit. This catalog is separate from Xray subscription nodes.
class VpnGateCatalog {
  VpnGateCatalog({http.Client? client}) : _client = client ?? http.Client();

  static final Uri endpoint = Uri.parse('https://www.vpngate.net/api/iphone/');
  static const int maxResponseBytes = 4 * 1024 * 1024;
  static const int maxHtmlBytes = 8 * 1024 * 1024;
  static final Uri _serverTableEndpoint = Uri.parse('https://www.vpngate.net/en/');
  final http.Client _client;

  Future<Map<String, VpnGateProtocolMetadata>> _fetchProtocolMetadata() async {
    final request = http.Request('GET', _serverTableEndpoint)
      ..followRedirects = false
      ..headers.addAll(const {
        'User-Agent': 'Click2Ray-VPNGate/1.0',
        'Accept': 'text/html',
        'Cache-Control': 'no-cache',
      });
    final response = await _client.send(request).timeout(
      const Duration(seconds: 15),
    );
    if (response.statusCode != 200) return const {};
    final finalUri = response.request?.url;
    if (finalUri != null &&
        (finalUri.scheme != 'https' || finalUri.host != 'www.vpngate.net')) {
      return const {};
    }
    final bytes = <int>[];
    await for (final chunk in response.stream.timeout(
      const Duration(seconds: 12),
    )) {
      if (bytes.length + chunk.length > maxHtmlBytes) {
        throw const FormatException('VPN Gate HTML table exceeded size limit');
      }
      bytes.addAll(chunk);
    }
    final source = utf8.decode(bytes, allowMalformed: true);
    return VpnGateProtocolMetadata.parse(source);
  }

  Future<(String, Uri)> _fetchCsvBody() async {
    Object? lastError;
    // Never downgrade the relay catalog to plain HTTP: it contains executable
    // VPN profiles and must remain protected by certificate-validated TLS.
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final request = http.Request('GET', endpoint)
          ..followRedirects = false
          ..headers.addAll(const {
            'User-Agent': 'Mozilla/5.0 (compatible; Click2Ray-VPNGate/1.0)',
            'Accept': 'text/plain,text/csv,*/*',
            'Cache-Control': 'no-cache',
          });
        final response = await _client.send(request).timeout(
          const Duration(seconds: 14),
        );
        if (response.statusCode != 200) {
          throw HttpException('VPN Gate HTTPS HTTP ${response.statusCode}');
        }
        final finalUri = response.request?.url;
        if (finalUri != null &&
            (finalUri.host != 'www.vpngate.net' || finalUri.scheme != 'https')) {
          throw const FormatException('VPN Gate response came from an unexpected host');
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
        if (bytes.isEmpty) {
          throw const FormatException('VPN Gate returned an empty response body');
        }
        final body = utf8.decode(bytes, allowMalformed: false);
        final rows = _parseCsv(body);
        final hasHeader = rows.any((row) => row.isNotEmpty &&
            row.first.replaceAll(String.fromCharCode(0xFEFF), '').trim()
                .replaceFirst(RegExp(r'^[#*]+'), '') == 'HostName');
        if (!hasHeader) {
          throw const FormatException('VPN Gate returned HTTP 200 without a valid CSV header');
        }
        return (body, endpoint);
      } catch (error) {
        lastError = error;
      }
    }
    throw HttpException('VPN Gate HTTPS catalog request failed after retry: $lastError');
  }

  Future<VpnGateCatalogReport> fetch() async {
    Object? officialError;
    try {
      final report = await _fetchOfficial();
      if (report.servers.isNotEmpty) return report;
      officialError = const FormatException('Official VPN Gate catalog contained no usable servers');
    } catch (error) {
      officialError = error;
    }

    try {
      final mirrorReport = await _fetchCommunityMirror();
      return VpnGateCatalogReport(
        servers: mirrorReport.servers,
        fetchedAt: mirrorReport.fetchedAt,
        errors: ['Official VPN Gate source unavailable: $officialError'],
        protocolMetadataAvailable: false,
        rawRows: mirrorReport.rawRows,
        rejectedRows: mirrorReport.rejectedRows,
        source: mirrorReport.source,
      );
    } catch (mirrorError) {
      throw HttpException(
        'Official VPN Gate source failed: $officialError; community mirror failed: $mirrorError',
      );
    }
  }

  Future<VpnGateCatalogReport> _fetchOfficial() async {
    if (endpoint.scheme != 'https' || endpoint.host != 'www.vpngate.net') {
      throw StateError('VPN Gate endpoint is not trusted');
    }
    // Fetch the official HTML table in parallel: the CSV supplies OpenVPN
    // profiles, while the table supplies SoftEther/SSTP/L2TP capabilities.
    final metadataFuture = _fetchProtocolMetadata()
        .timeout(const Duration(seconds: 10))
        .catchError((_) => const <String, VpnGateProtocolMetadata>{});
    final csv = await _fetchCsvBody();
    final body = csv.$1;
    final sourceUrl = csv.$2.toString();
    final rows = _parseCsv(body);
    // VPN Gate has used both a marker line + header and a header-only layout.
    // Locate the real header instead of assuming it is always CSV row #2.
    final headerRowIndex = rows.indexWhere((row) => row.isNotEmpty &&
        row.first.replaceAll(String.fromCharCode(0xFEFF), '').trim().replaceFirst(RegExp(r'^[#*]+'), '') == 'HostName');
    if (headerRowIndex < 0) {
      final preview = body.length > 180 ? body.substring(0, 180) : body;
      throw FormatException('VPN Gate CSV header not found; response preview: $preview');
    }
    final header = rows[headerRowIndex]
        .map((value) => value.replaceAll(String.fromCharCode(0xFEFF), '').trim().replaceFirst(RegExp(r'^[#*]+'), ''))
        .toList();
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

    final protocolMetadata = await metadataFuture;
    final servers = <VpnGateServer>[];
    final seen = <String>{};
    var rawRows = 0;
    var rejectedRows = 0;
    for (final row in rows.skip(headerRowIndex + 1)) {
      if (row.isEmpty) continue;
      rawRows++;
      final host = field(row, 'HostName');
      final ip = field(row, 'IP');
      final config = _decodeProfile(field(row, 'OpenVPN_ConfigData_Base64'));
      if (host.isEmpty || !_isPublicIpv4(ip) || config.isEmpty ||
          !seen.add('$host|$ip')) {
        rejectedRows++;
        continue;
      }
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
        openVpnTcpPort: protocolMetadata[ip]?.openVpnTcpPort ?? 0,
        openVpnUdpPort: protocolMetadata[ip]?.openVpnUdpPort ?? 0,
        softEtherTcpPort: protocolMetadata[ip]?.softEtherTcpPort ?? 0,
        softEtherUdpAdvertised: protocolMetadata[ip]?.softEtherUdpAdvertised ?? false,
        l2tpSupported: protocolMetadata[ip]?.l2tpSupported ?? false,
        sstpSupported: protocolMetadata[ip]?.sstpSupported ?? false,
        sstpPort: protocolMetadata[ip]?.sstpPort ?? 0,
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
      protocolMetadataAvailable: protocolMetadata.isNotEmpty,
      rawRows: rawRows,
      rejectedRows: rejectedRows,
      source: sourceUrl,
    );
  }


  static const List<String> _mirrorHosts = [
    'cdn.jsdelivr.net',
    'fastly.jsdelivr.net',
    'gcore.jsdelivr.net',
    'testingcf.jsdelivr.net',
  ];
  static const String _mirrorRepository = 'GeorgeXie2333/vpngate-list-mirror';
  static const int _maxMirrorIndexBytes = 64 * 1024;
  static const int _maxMirrorServersBytes = 8 * 1024 * 1024;

  Future<VpnGateCatalogReport> _fetchCommunityMirror() async {
    Object? lastError;
    Map<String, dynamic>? index;
    String? indexHost;

    for (final host in _mirrorHosts) {
      try {
        final uri = Uri.https(
          host,
          '/gh/$_mirrorRepository@latest/latest.json',
        );
        final response = await _getMirrorBytes(uri, _maxMirrorIndexBytes);
        if (response.statusCode != 200) {
          throw HttpException('Mirror index HTTP ${response.statusCode}');
        }
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is! Map<String, dynamic> ||
            decoded['schema_version'] != 1) {
          throw const FormatException('Unsupported community mirror index schema');
        }
        final commit = decoded['data_commit'];
        final files = decoded['files'];
        if (commit is! String ||
            !RegExp(r'^[0-9a-f]{40}    final address = InternetAddress.tryParse(value);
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
      final lower = decoded.toLowerCase();
      if (lower.contains('remote ') && (lower.contains('client') || lower.contains('dev tun'))) {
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
).hasMatch(commit) ||
            files is! Map<String, dynamic> ||
            files['data/servers.json'] is! Map<String, dynamic>) {
          throw const FormatException('Invalid community mirror snapshot index');
        }
        index = decoded;
        indexHost = host;
        break;
      } catch (error) {
        lastError = error;
      }
    }
    if (index == null) {
      throw HttpException('Could not retrieve a valid community mirror index: $lastError');
    }

    final commit = index['data_commit'] as String;
    final fileInfo = (index['files'] as Map<String, dynamic>)['data/servers.json']
        as Map<String, dynamic>;
    final expectedBytes = fileInfo['bytes'];
    final expectedHash = fileInfo['sha256'];
    final expectedCount = fileInfo['server_count'];
    if (expectedBytes is! int ||
        expectedBytes <= 0 ||
        expectedBytes > _maxMirrorServersBytes ||
        expectedHash is! String ||
        !RegExp(r'^[0-9a-f]{64}    final address = InternetAddress.tryParse(value);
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
      final lower = decoded.toLowerCase();
      if (lower.contains('remote ') && (lower.contains('client') || lower.contains('dev tun'))) {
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
).hasMatch(expectedHash) ||
        expectedCount is! int ||
        expectedCount <= 0 ||
        expectedCount > 5000) {
      throw const FormatException('Invalid community mirror file metadata');
    }

    final downloadHosts = <String>[indexHost!, ..._mirrorHosts.where((h) => h != indexHost)];
    List<int>? payload;
    for (final host in downloadHosts) {
      try {
        final uri = Uri.https(
          host,
          '/gh/$_mirrorRepository@$commit/data/servers.json',
        );
        final response = await _getMirrorBytes(uri, _maxMirrorServersBytes);
        if (response.statusCode != 200) {
          throw HttpException('Mirror server list HTTP ${response.statusCode}');
        }
        if (response.bodyBytes.length != expectedBytes) {
          throw const FormatException('Community mirror byte length mismatch');
        }
        final digest = sha256.convert(response.bodyBytes).toString();
        if (digest != expectedHash) {
          throw const FormatException('Community mirror SHA-256 mismatch');
        }
        payload = response.bodyBytes;
        break;
      } catch (error) {
        lastError = error;
      }
    }

    if (payload == null) {
      final rawUri = Uri.https(
        'raw.githubusercontent.com',
        '/$_mirrorRepository/$commit/data/servers.json',
      );
      try {
        final response = await _getMirrorBytes(rawUri, _maxMirrorServersBytes);
        if (response.statusCode != 200 ||
            response.bodyBytes.length != expectedBytes ||
            sha256.convert(response.bodyBytes).toString() != expectedHash) {
          throw const FormatException('GitHub Raw mirror snapshot verification failed');
        }
        payload = response.bodyBytes;
      } catch (error) {
        throw HttpException('Could not download verified mirror data: $error; CDN error: $lastError');
      }
    }

    final decoded = jsonDecode(utf8.decode(payload));
    if (decoded is! Map<String, dynamic> || decoded['servers'] is! List) {
      throw const FormatException('Community mirror server list has an invalid structure');
    }
    final rawServers = decoded['servers'] as List;
    if (rawServers.length != expectedCount ||
        index['server_count'] != expectedCount) {
      throw const FormatException('Community mirror server count mismatch');
    }

    final servers = <VpnGateServer>[];
    final seen = <String>{};
    var rejected = 0;
    for (final item in rawServers) {
      try {
        if (item is! Map<String, dynamic>) {
          throw const FormatException('Invalid mirror server row');
        }
        final hostName = item['hostname'] as String? ?? '';
        final ip = item['ip'] as String? ?? '';
        final encoded = item['openvpn_config_base64'] as String? ?? '';
        final config = _decodeProfile(encoded);
        if (hostName.isEmpty || !_isPublicIpv4(ip) || config.isEmpty ||
            !seen.add('$hostName|$ip')) {
          throw const FormatException('Rejected mirror server row');
        }
        int number(String key) => (item[key] as num?)?.toInt() ?? 0;
        servers.add(VpnGateServer(
          hostName: hostName,
          ip: ip,
          score: number('score'),
          pingMs: number('ping_ms'),
          speedBytesPerSecond: number('speed_bps'),
          country: item['country_name'] as String? ?? '',
          countryCode: item['country_code'] as String? ?? '',
          sessions: number('num_vpn_sessions'),
          uptimeSeconds: 0,
          totalUsers: 0,
          totalTrafficBytes: 0,
          logPolicy: '',
          operator: '',
          message: '',
          openVpnConfig: config,
        ));
      } catch (_) {
        rejected++;
      }
    }
    if (servers.isEmpty) {
      throw const FormatException('Community mirror contained no valid OpenVPN servers');
    }
    servers.sort((a, b) {
      final aPing = a.pingMs > 0 ? a.pingMs : 1 << 30;
      final bPing = b.pingMs > 0 ? b.pingMs : 1 << 30;
      final pingOrder = aPing.compareTo(bPing);
      return pingOrder != 0 ? pingOrder : b.score.compareTo(a.score);
    });
    return VpnGateCatalogReport(
      servers: servers,
      fetchedAt: DateTime.tryParse(index['fetched_at'] as String? ?? '') ??
          DateTime.now(),
      rawRows: rawServers.length,
      rejectedRows: rejected,
      source: 'Community mirror (snapshot $commit)',
    );
  }

  Future<http.Response> _getMirrorBytes(Uri uri, int maxBytes) async {
    bool trustedHost(String host) =>
        _mirrorHosts.contains(host) || host == 'raw.githubusercontent.com';
    if (uri.scheme != 'https' || !trustedHost(uri.host)) {
      throw const FormatException('Untrusted community mirror URL');
    }
    final request = http.Request('GET', uri)
      ..followRedirects = true
      ..maxRedirects = 3
      ..headers.addAll(const {
        'User-Agent': 'Click2Ray-VPNGate/1.0',
        'Accept': 'application/json',
        'Cache-Control': 'no-cache',
      });
    final streamed = await _client.send(request).timeout(
      const Duration(seconds: 14),
    );
    final finalUri = streamed.request?.url;
    if (finalUri != null &&
        (finalUri.scheme != 'https' || !trustedHost(finalUri.host))) {
      throw const FormatException('Community mirror redirected to an untrusted host');
    }
    final bytes = <int>[];
    await for (final chunk in streamed.stream.timeout(
      const Duration(seconds: 12),
    )) {
      if (bytes.length + chunk.length > maxBytes) {
        throw const FormatException('Community mirror response exceeded size limit');
      }
      bytes.addAll(chunk);
    }
    return http.Response.bytes(
      bytes,
      streamed.statusCode,
      request: streamed.request,
      headers: streamed.headers,
      isRedirect: streamed.isRedirect,
      persistentConnection: streamed.persistentConnection,
      reasonPhrase: streamed.reasonPhrase,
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
      final lower = decoded.toLowerCase();
      if (lower.contains('remote ') && (lower.contains('client') || lower.contains('dev tun'))) {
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
