# VPN Engine Readiness Gate

This document is the source of truth for what Click2Ray may expose as a user-selectable engine. A protocol advertisement in a public server list is not proof that the app can establish a tunnel.

| Engine / source | Code status | User-selectable | Required before enablement |
|---|---|---:|---|
| Xray (VLESS/VMess/Trojan/Shadowsocks/Hysteria2/TUIC) | Existing production path | Yes | Continue regression and egress tests |
| OpenVPN / VPN Gate | Existing Android service path | Yes | Live relay validation and disconnect/recovery tests |
| Aether transport | Optional companion transport around Xray | Existing setting | Keep Xray as the actual TUN owner; test fallback |
| SoftEther / VPN Gate TCP | Pinned Android module, Gradle and Flutter bridge scaffold | No | Native build, single-engine handoff, tunnel traffic verification, IPv6/DNS checks, device tests |
| SSTP | No native bridge file or connected engine in the current branch | No | Select/implement a maintained Android SSTP client, establish TLS certificate validation, VPN service lifecycle, and tests |
| L2TP/IPsec | No Click2Ray-managed native engine | No | Separate Android-version support review and device tests |

## SoftEther bridge contract

SoftEtherBridge.start() only confirms that Android accepted a service-start request. It is not a connection-success signal.

SoftEtherBridge.connectAndWait() now subscribes to native state events before requesting service start, waits for CONNECTED or a terminal state, and requests service stop if the handshake times out. A caller must still verify HTTPS egress separately. If stop times out, engine ownership is uncertain and another VPN service must not be started.

## Non-negotiable single-VPN rule

Android permits one active VPN TUN per user profile. The app must never start Xray, OpenVPN, SoftEther, or another VpnService until the previous engine has positively reported DISCONNECTED. A timeout is not proof of shutdown. Keep the engine marked busy/unknown and require a disconnect retry or process/service reconciliation.

## Release gate

No experimental engine may be advertised as supported until all of these are true:

- The Android native module compiles for the shipped ABI set.
- VPN consent, foreground service, notification, stop, revoke, process death and reconnect work.
- The previous engine is confirmed stopped before a new engine starts.
- HTTPS egress succeeds through the tunnel; a CONNECTED callback alone is insufficient.
- IPv4, IPv6, DNS, DNS leak behavior and excluded-app routing are verified.
- A failed connection leaves no orphaned TUN/service and does not falsely mark the app connected.
- Tests pass on physical Android devices and the dependency/license notices ship with the APK.

No APK build or CI workflow is to be started until the user explicitly authorizes a new build.