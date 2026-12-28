# Click2Ray core architecture and Aether integration

## Production path

- Flutter owns the UI, subscriptions, server selection, persistence and user settings.
- `flutter_v2ray_client 3.5.0` embeds Xray 26.9.9 and owns the Android VpnService lifecycle and native TUN.
- The Xray backend remains the default and rollback path.
- The native IPv6 patch configures the Android TUN for dual-stack operation, uses an IPv4-only fallback when necessary, and fails closed if the IPv6 sinkhole route cannot be installed.

## Native Aether bridge (experimental)

The bridge is implemented on the `upgrade/ipv6-pattng-engine` branch:

- CI fetches Aether source at pinned commit `d58f9d568083129ce2c767c85054021eb3ee6a38` and builds Android executables for `armeabi-v7a`, `arm64-v8a`, and `x86_64`.
- The executable is packaged as `libaether.so` in the pinned Flutter plugin's Android `jniLibs`.
- A Java process supervisor in the plugin starts/stops the binary, stores its identity/configuration under the app-private files directory, captures logs, and checks SOCKS5 CONNECT reachability before reporting ready.
- Flutter controls it through the plugin's method channel. The setting is opt-in and disabled by default.
- Aether is currently started in MASQUE + balanced scan mode; IPv6 preference selects dual-stack scan or IPv4-only mode. This first bridge does not yet expose all PattNG Aether options such as WireGuard, gool/mim, Tor, Psiphon and custom obfuscation profiles.
- Android 10+ is required for this experimental Aether binary. Xray remains available on older Android versions.

### Traffic path and loop prevention

Aether exposes a local SOCKS5 proxy; it is not itself an Android VpnService. Click2Ray therefore uses a hybrid path:

1. Android VpnService excludes Click2Ray's own package UID from the TUN.
2. The Aether child process runs under that same UID, so its physical-network sockets do not get captured by the VPN it helps carry.
3. Xray uses Aether's loopback SOCKS5 listener as the transport relay for the first selected Xray hop.
4. The selected Xray profiles still form the proxy chain and the last selected profile remains the actual exit.

This is deliberately different from claiming that Aether is the final internet exit. It provides an alternate transport path to reach Xray servers and avoids a self-capture routing loop. The app tears Aether down when the VPN service is destroyed.

## Xray chain direction

The user selects profiles in physical route order: first = entry, last = exit. Xray's outbound proxy setting describes the dialer used to reach that outbound server, so the final selected profile is the primary/default outbound and is dialed through the previous profile. Routing rules that previously targeted a selected chain member are redirected to the selected exit tag. Unit tests cover the generated chain and Aether relay attachment; real end-to-end traffic still needs device testing.

## Licensing

- Click2Ray does not copy PattNG application source or prebuilt PattNG binaries.
- The Aether executable is built from the upstream `patterniha/Aether` source. Its Cargo package declares **AGPL-3.0-only**; the exact source pin and license are recorded in `THIRD_PARTY_NOTICES.md` and `LICENSES/AGPL-3.0.txt`.
- Preserve the notice and provide the corresponding source/license materials when distributing builds that contain Aether.

## Device validation gate

CI compilation and unit tests do not prove a working Android tunnel. Before enabling Aether by default, test on real Android devices:

- IPv4/IPv6 egress, DNS AAAA answers, IPv6-only destinations and leak behavior on an IPv6-capable network.
- Aether start/stop, SOCKS5 transport reachability, reconnect, crash recovery and no orphan process.
- One-, two-, three- and four-hop Xray chains, with and without Aether transport relay.
- DNS leak behavior, per-app exclusions, private LAN access, battery use and Android ABI coverage.

See `docs/DEVICE_NETWORK_TEST_PLAN.md` for the step-by-step device checklist.
