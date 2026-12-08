# Click2Ray

Click2Ray is a Persian-first Android VPN client built with Flutter and the Xray core through `flutter_v2ray_client`.

## Current app capabilities

- Import VLESS, VMess, Trojan, Shadowsocks, Hysteria2 and TUIC links.
- Manage subscription sources and personal server groups.
- Measure server responsiveness, retain unresponsive entries, and connect to the fastest server with a successful test.
- Restore the previously selected server.
- Exclude selected Android applications from the VPN tunnel.
- Configure plain DNS or DNS-over-HTTPS, DNS query strategy, local-network bypass, IPv6 dual-stack mode and smart domain-based routing.
- Compose two- to four-hop Xray proxy chains from imported server profiles.
- Navigate dedicated Dashboard, Servers and Settings pages using the Click2Ray Material 3 design system.
- View active network capabilities on the dashboard and use backup/restore.
- Route app lifecycle, diagnostics, permission handling and latency probes through a backend-neutral core engine contract; Xray remains the production backend.
- An opt-in experimental Aether bridge builds the pinned upstream Rust client for Android ABIs, supervises its SOCKS5 process, and uses it as the transport relay for Xray server connections. Xray remains the default; Aether is disabled by default.
- Physical-device IPv6 leak, Aether egress, and two-to-four-hop proxy-chain test instructions are in `docs/DEVICE_NETWORK_TEST_PLAN.md`.
- View Xray version and engine logs.

## IPv6 dual-stack work

The `upgrade/ipv6-pattng-engine` branch adds a build-time patch for the pinned `flutter_v2ray_client 3.5.0` Android source:

- Adds an IPv6 address and default IPv6 route to Android `VpnService.Builder` when IPv6 is enabled.
- Uses Xray `UseIP` DNS strategy in dual-stack mode and `UseIPv4` when IPv6 is disabled.
- Reads DNS server addresses from the Xray configuration and registers IPv4/IPv6 DNS servers with Android.
- Falls back to IPv4-only startup if dual-stack interface setup fails, while retaining an IPv6 sinkhole route. If that leak-protection route cannot be installed, VPN startup fails closed rather than silently exposing IPv6 traffic.
- The IPv6 toggle and DNS settings are persisted and included in app backups.

**Important:** a successful CI build verifies compilation, not end-to-end IPv6 connectivity. Before describing IPv6 as fully validated, test on a real Android device and an IPv6-capable network. Verify IPv4 and IPv6 egress, DNS AAAA resolution, IPv6-only destinations, app exclusions, LAN bypass, reconnect/disconnect and fallback behavior. A network without IPv6 connectivity cannot prove IPv6 tunnel operation.

## Architecture notes

- Flutter provides the app UI and subscription/server management.
- Android `VpnService` establishes the TUN interface.
- Xray processes traffic and routing rules.
- The plugin version is pinned to `3.5.0`; the workflow applies the Click2Ray native patch after `flutter pub get` so dependency upgrades do not silently skip it.

## Build

GitHub Actions builds the Android release APK on pushes to `main` and `upgrade/**`, and can also be started manually from the Actions tab.
