import 'dart:io';

import 'vpngate_catalog.dart';

/// Explicitly selects only a published SoftEther TCP endpoint.
///
/// VPN Gate's generic UDP flag is not a SoftEther RUDP port and must never be
/// treated as one. UDP-only rows are intentionally left to the OpenVPN path
/// until a relay-specific SoftEther RUDP endpoint is independently verified.
class VpnGateSoftEtherPolicy {
  const VpnGateSoftEtherPolicy._();

  static bool isEligible(VpnGateServer server) {
    if (server.softEtherTcpPort < 1 || server.softEtherTcpPort > 65535) {
      return false;
    }
    final address = InternetAddress.tryParse(server.ip);
    if (address == null || address.type != InternetAddressType.IPv4) {
      return false;
    }
    final octets = address.rawAddress;
    final a = octets[0];
    final b = octets[1];
    if (a == 0 || a == 10 || a == 127 || a >= 224) return false;
    if (a == 100 && b >= 64 && b <= 127) return false;
    if (a == 169 && b == 254) return false;
    if (a == 172 && b >= 16 && b <= 31) return false;
    if (a == 192 && b == 168) return false;
    if (a == 192 && b == 0 && (octets[2] == 0 || octets[2] == 2)) return false;
    if (a == 192 && b == 88 && octets[2] == 99) return false;
    if (a == 198 && (b == 18 || b == 19 || b == 51)) return false;
    if (a == 203 && b == 0 && octets[2] == 113) return false;
    return true;
  }

  static int? tcpPort(VpnGateServer server) =>
      isEligible(server) ? server.softEtherTcpPort : null;
}
