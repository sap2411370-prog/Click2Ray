# Click2Ray

Flutter Android starter for the Click2Ray project.

## Current build scope
- Persian-first Flutter UI.
- Three default subscription URLs: RadarHub, Verified Iran and Mixed Iran.
- Fetches plain-text/Base64 subscription feeds.
- Extracts and de-duplicates VLESS, VMess, Trojan, Shadowsocks, Hysteria2 and TUIC share links.
- Displays the received server links.

## Important limitation
This initial CI APK is **not yet a VPN client**: it does not start Android VpnService or run sing-box. VPN core integration, connection lifecycle, traffic routing, ping measurements and on-device testing are separate required work. Do not treat this build as a secure or working VPN tunnel.

## Build
GitHub Actions workflow builds a release APK on every push to main.
