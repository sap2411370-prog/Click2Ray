# Click2Ray core architecture and Aether evaluation

## Current stable path

- Flutter owns the UI, subscriptions, server selection, persistence and user settings.
- flutter_v2ray_client 3.5.0 owns the Android VpnService lifecycle and starts the bundled Xray engine.
- Click2Ray applies a build-time native patch to the pinned plugin for the dual-stack TUN experiment.
- The current Xray path remains the default and rollback path. Aether is not selected by the app and is not represented as integrated.

## PattNG Aether findings

The inspected PattNG my-releases tree contains a substantial Kotlin integration, not a drop-in engine library:
- AetherCore and AetherCoreManager manage command arguments, process lifecycle, listener allocation, readiness checks, cleanup and logging.
- CoreConfigContextBuilder and CoreOutboundBuilder translate profile models and build Xray-compatible outbounds around Aether exits.
- Proxy-chain support has profile resolution and validation; PattNG rejects a second Aether hop because only one Aether process is managed at a time.
- compile-aether.sh requires a separate aether/aether Rust source checkout, Rust/Cargo, Android NDK and ABI-specific cross-compilation. The expected source directory is not present in the inspected PattNG Git tree.
- The PattNG app uses app/libs for native AAR/JAR/JNI payloads and declares JNI library packaging. Its build targets Android API 29+ and ships several ABIs.

Therefore, copying Kotlin files alone would not integrate Aether. Click2Ray would also need the compatible Aether Rust source/submodule, native build pipeline and binaries, Android process/service lifecycle bridge, profile/config translation, permissions and ABI coverage. PattNG is GPL-3.0; any code reuse or distribution of a derivative must preserve the applicable license and source/corresponding-source obligations and notices. This branch does not copy PattNG source or binaries.

## Safe integration sequence

1. Keep Xray as the production/default engine.
2. Define a backend-neutral engine contract and lifecycle states.
3. Add Aether only behind an explicit experimental backend flag after source, license and ABI inputs are available.
4. Build and test Xray and Aether independently; never switch a live VPN session between engines.
5. Promote Aether only after connection, disconnection, crash recovery, IPv4/IPv6, DNS, excluded apps, LAN bypass, battery and ABI tests pass on real devices.

## Advanced networking work in this branch

- DNS resolver choices include plain DNS and DNS-over-HTTPS endpoints.
- DNS query strategy and domain-to-IP routing strategy are persisted and included in backup/restore.
- Proxy chain composition is isolated in lib/core/xray_proxy_chain.dart. Each selected profile contributes its first non-direct proxy outbound. The first profile retains routing/DNS/inbounds; the proxy outbounds are linked using Xray proxySettings.tag. The chain is limited to four hops in the UI.
- Chain composition must be tested against real VLESS/VMess/Trojan/SS configurations before being treated as production-ready. Some custom configs or transports may require special handling.

## Validation gate

CI compilation and unit tests do not prove a working tunnel. Device validation must include:
- IPv4 and IPv6 egress, DNS AAAA answers and IPv6-only destinations.
- DNS-over-HTTPS resolution and fallback behavior.
- Two-, three- and four-hop chains with each supported protocol family.
- Start/stop/reconnect, permission denial, process crash and no-leak behavior.
- Per-app exclusions, private LAN access and server subscriptions.
