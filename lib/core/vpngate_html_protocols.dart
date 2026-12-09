import 'package:html/parser.dart' show parse;

/// Protocol ports and capability flags read from VPN Gate's public server table.
///
/// The official CSV endpoint provides OpenVPN profiles; this HTML supplement
/// supplies the additional per-server protocol columns shown on the public page.
class VpnGateProtocolMetadata {
  const VpnGateProtocolMetadata({
    this.openVpnTcpPort = 0,
    this.openVpnUdpPort = 0,
    this.softEtherTcpPort = 0,
    this.softEtherUdpPort = 0,
    this.l2tpSupported = false,
    this.sstpSupported = false,
    this.sstpPort = 0,
  });

  final int openVpnTcpPort;
  final int openVpnUdpPort;
  final int softEtherTcpPort;
  final int softEtherUdpPort;
  final bool l2tpSupported;
  final bool sstpSupported;
  final int sstpPort;

  bool get supportsSoftEther => softEtherTcpPort > 0;
  bool get supportsSstp => sstpSupported;
  bool get supportsL2tp => l2tpSupported;

  static Map<String, VpnGateProtocolMetadata> parse(String source) {
    final document = parseHtml(source);
    final tables = document.querySelectorAll('#vg_hosts_table_id');
    if (tables.isEmpty) return const {};
    // VPN Gate currently renders repeated header/layout tables with this ID;
    // the third instance is the live relay-server table.
    final table = tables.length >= 3 ? tables[2] : tables.last;
    final result = <String, VpnGateProtocolMetadata>{};

    int port(String text, RegExp pattern) {
      final match = pattern.firstMatch(text);
      final value = int.tryParse(match?.group(1) ?? '') ?? 0;
      return value > 0 && value <= 65535 ? value : 0;
    }

    final tcpPattern = RegExp(r'\\bTCP\\s*:\\s*(\\d{1,5})', caseSensitive: false);
    final udpPattern = RegExp(r'\\bUDP\\s*:\\s*(\\d{1,5})', caseSensitive: false);
    final sstpPortPattern = RegExp(
      r'SSTP\\s+Hostname\\s*:\\s*[^\\s:]+(?::(\\d{1,5}))?',
      caseSensitive: false,
    );
    final ipPattern = RegExp(r'\\b(?:\\d{1,3}\\.){3}\\d{1,3}\\b');

    for (final row in table.querySelectorAll('tr')) {
      final cells = row.querySelectorAll('td');
      if (cells.length < 9) continue;

      final openVpnAnchor = cells[6].querySelector('a[href*="do_openvpn.aspx"]');
      final href = openVpnAnchor?.attributes['href'] ?? '';
      final query = Uri.tryParse('https://www.vpngate.net/$href')?.queryParameters ??
          const <String, String>{};
      final ip = (query['ip'] ?? ipPattern.firstMatch(cells[1].text)?.group(0) ?? '').trim();
      final address = Uri.tryParse('http://$ip');
      if (address == null || address.host != ip || !ipPattern.hasMatch(ip)) continue;

      final softEtherText = cells[4].text;
      final softEtherTcp = port(softEtherText, tcpPattern);
      final hasSoftEtherUdp = RegExp(
        r'\\bUDP\\s*:\\s*Supported\\b',
        caseSensitive: false,
      ).hasMatch(softEtherText);
      // VPN Gate advertises SoftEther UDP as "Supported", not as a port.
      // Its published client maps that listener to the SE TCP port.
      final softEtherUdp = hasSoftEtherUdp && softEtherTcp > 0
          ? softEtherTcp
          : 0;

      final l2tp = cells[5].querySelector('a[href*="howto_l2tp.aspx"]') != null;
      final sstp = cells[7].querySelector('a[href*="howto_sstp.aspx"]') != null;
      final sstpText = cells[7].text;
      final explicitSstpPort = port(sstpText, sstpPortPattern);
      final sstpPort = sstp ? (explicitSstpPort > 0 ? explicitSstpPort : 443) : 0;

      final metadata = VpnGateProtocolMetadata(
        openVpnTcpPort: int.tryParse(query['tcp'] ?? '') ?? 0,
        openVpnUdpPort: int.tryParse(query['udp'] ?? '') ?? 0,
        softEtherTcpPort: softEtherTcp,
        softEtherUdpPort: softEtherUdp,
        l2tpSupported: l2tp,
        sstpSupported: sstp,
        sstpPort: sstpPort,
      );
      result[ip] = metadata;
    }
    return result;
  }
}

/// Keep the package import name distinct from this class's parse method.
dynamic parseHtml(String source) => parse(source);
