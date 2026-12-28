# Click2Ray real-device network validation

CI can validate source analysis, unit tests, Android packaging and ABI presence. It cannot prove that a handset's carrier/Wi-Fi has working IPv6 or that the VPN routes packets correctly. Complete this checklist on a physical Android device before enabling Aether by default.

## Device and network record

Record Android version, device ABI, app build SHA, Wi-Fi or mobile network, and whether the network has native IPv6. Run the tests once on Wi-Fi and once on mobile data if possible.

## Xray IPv4/IPv6 tunnel

1. Keep the Aether experimental switch OFF.
2. Connect one known-good VLESS/VMess/Trojan server.
3. Open `https://test-ipv6.com` in a separate browser app. The browser must not be excluded from Click2Ray.
4. If the access network supports IPv6, the IPv6 address shown must be the VPN egress, not the ISP/mobile carrier address.
5. Check `https://ipleak.net` for DNS and IP leaks. Compare results with VPN disconnected.
6. Repeat with IPv6 disabled in Click2Ray. IPv4 must continue to work and IPv6 must not fall back to the physical network.

A network without native IPv6 cannot prove dual-stack success. Use a second IPv6-capable Wi-Fi/mobile network for that test.

## Aether bridge

1. Turn ON **موتور آزمایشی Aether** while disconnected.
2. Connect a single Xray profile. Allow Aether its scan/startup window.
3. Verify both processes remain alive and the connection reaches Connected.
4. Open the same IP/DNS leak test pages in a separate browser app.
5. Disconnect from the Click2Ray notification and from the app. Confirm Aether stops as well and the local SOCKS5 port is released.
6. Repeat start/stop/reconnect at least five times. Any stuck process, app freeze, or failure to disconnect is a release blocker.

Aether's native bridge waits for a successful SOCKS5 CONNECT probe to `example.com:80` before returning ready. The domain-based probe can resolve to either address family, but it does not prove that the Android VPN routes browser traffic through Aether or that IPv6 is leak-free. The browser-based tests above are still required to validate the complete path.

## Xray proxy chain

1. Turn OFF Aether first to isolate the Xray chain test.
2. Configure a two-hop chain using two independently working profiles.
3. Connect and check the egress IP in a separate browser app. It should correspond to the chain's final exit, not the first server or ISP.
4. Repeat with three and four hops, then disconnect/reconnect.
5. Turn Aether ON and repeat a two-hop chain test. In this mode Aether is the outer transport relay used to reach the first selected Xray hop; the last selected Xray profile remains the actual exit.

## Evidence to collect

- Screenshot of `test-ipv6.com` and `ipleak.net` with the VPN connected.
- Click2Ray connection screen and engine logs after each test.
- Whether IPv4, IPv6, DNS, two-hop, three-hop and four-hop cases passed.
- Any freeze, long startup, unexpected disconnect or failure to release the VPN.

Do not promote the Aether switch from experimental or remove the IPv6 fail-closed behavior until these device tests pass.
