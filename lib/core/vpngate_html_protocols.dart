import 'package:html/parser.dart' as html_parser;

/// Protocol capabilities read from VPN Gate's public HTML server table.
///
/// The official CSV API supplies OpenVPN profiles. The table supplements
/// that data with SoftEther TCP, L2TP and SSTP availability.
class VpnGateProtocolMetadata {
  const VpnGateProtocolMetadata({
    this.openVpnTcpPort = 0,
    this.openVpnUdpPort = 0,
    this.softEtherTcpPort = 0,
    this.softEtherUdpAdvertised = false,
    this.l2tpSupported = false,
    this.sstpSupported = false,
    this.sstpPort = 0,
  });

  final int openVpnTcpPort;
  final int openVpnUdpPort;
  final int softEtherTcpPort;

  /// True when the table says "UDP: Supported". This is not a UDP port.
  final bool softEtherUdpAdvertised;

  final bool l2tpSupported;
  final bool sstpSupported;
  final int sstpPort;

  bool get supportsSoftEther => softEtherTcpPort > 0;
  bool get supportsSstp => sstpSupported;
  bool get supportsL2tp => l2tpSupported;

  static Map<String, VpnGateProtocolMetadata> parse(String source) {
    final document = html_parser.parse(source);

    // VPN Gate's page can contain several tables with the same id (despite
    // HTML's requirement that IDs be unique). Some HTML parsers optimize an
    // ID selector and return only the first match, so enumerate tables and
    // filter by the literal id to reliably inspect every matching table.
    final tables = document
        .querySelectorAll('table')
        .where((table) => table.id == 'vg_hosts_table_id')
        .toList(growable: false);
    if (tables.isEmpty) return const {};

    final result = <String, VpnGateProtocolMetadata>{};

    int port(String text, RegExp pattern) {
      final match = pattern.firstMatch(text);
      final value = int.tryParse(match?.group(1) ?? '') ?? 0;
      return value > 0 && value <= 65535 ? value : 0;
    }

    final tcpPattern = RegExp(r'\bTCP\s*:\s*(\d{1,5})', caseSensitive: false);
    final sstpPortPattern = RegExp(
      r'SSTP\s+Hostname\s*:\s*[^\s:]+(?::(\d{1,5}))?',
      caseSensitive: false,
    );
    final ipPattern = RegExp(r'\b(?:\d{1,3}\.){3}\d{1,3}\b');

    // Accept only rows with an OpenVPN relay link, independent of which
    // repeated table-id instance contains the row.
    for (final table in tables) {
      for (final row in table.querySelectorAll('tr')) {
        final cells = row.querySelectorAll('td');
        if (cells.length < 9) continue;

        // SSTP/L2TP rows may exist without an OpenVPN download link.
        // In that case, identify the relay from the hostname cell.
        final openVpnAnchor =
            cells[6].querySelector('a[href*="do_openvpn.aspx"]');
        final href = openVpnAnchor?.attributes['href'] ?? '';
        final query =
            Uri.tryParse('https://www.vpngate.net/$href')?.queryParameters ??
                const <String, String>{};
        final ip = (query['ip'] ??
                ipPattern.firstMatch(cells[1].text)?.group(0) ??
                '')
            .trim();
        final address = Uri.tryParse('http://$ip');
        if (address == null || address.host != ip || !ipPattern.hasMatch(ip)) {
          continue;
        }

        final softEtherText = cells[4].text;
        final softEtherTcp = port(softEtherText, tcpPattern);
        final normalizedSoftEtherText =
            softEtherText.replaceAll(RegExp(r'\s+'), ' ').trim();
        final hasSoftEtherUdp = RegExp(
          r'UDP\s*:\s*Supported',
          caseSensitive: false,
        ).hasMatch(normalizedSoftEtherText);

        // UDP is advertised without a port. Never infer a SoftEther UDP
        // port from the separate TCP listener.
        final l2tp =
            cells[5].querySelector('a[href*="howto_l2tp.aspx"]') != null;
        final sstp =
            cells[7].querySelector('a[href*="howto_sstp.aspx"]') != null;
        final explicitSstpPort = port(cells[7].text, sstpPortPattern);
        final sstpPort = sstp
            ? (explicitSstpPort > 0 ? explicitSstpPort : 443)
            : 0;

        result[ip] = VpnGateProtocolMetadata(
          openVpnTcpPort: int.tryParse(query['tcp'] ?? '') ?? 0,
          openVpnUdpPort: int.tryParse(query['udp'] ?? '') ?? 0,
          softEtherTcpPort: softEtherTcp,
          softEtherUdpAdvertised: hasSoftEtherUdp,
          l2tpSupported: l2tp,
          sstpSupported: sstp,
          sstpPort: sstpPort,
        );
      }
    }
    return result;
  }
}
