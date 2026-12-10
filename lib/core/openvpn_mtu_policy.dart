/// Conservative OpenVPN MTU policy for mobile and filtered networks.
///
/// Smaller inner packets reduce fragmentation and PMTU black-hole symptoms,
/// which commonly appear as text loading while images/video stall.
class OpenVpnMtuPolicy {
  const OpenVpnMtuPolicy._();

  static String apply(String source, {int mtu = 1280}) {
    final lines = source.split(RegExp(r'\r?\n'));
    var isUdp = false;
    for (final line in lines) {
      final match = RegExp(r'^\s*proto\s+(\S+)', caseSensitive: false)
          .firstMatch(line.trim());
      if (match != null && match.group(1)!.toLowerCase().startsWith('udp')) {
        isUdp = true;
      }
    }
    final filtered = lines.where((line) {
      final trimmed = line.trimLeft().toLowerCase();
      if (trimmed.startsWith('#') || trimmed.startsWith(';')) return true;
      return !RegExp(r'^(tun-mtu|mssfix)\b').hasMatch(trimmed);
    }).toList();
    filtered.add('tun-mtu $mtu');
    if (isUdp) filtered.add('mssfix ' + (mtu - 40).toString());
    return filtered.join('\n');
  }
}
