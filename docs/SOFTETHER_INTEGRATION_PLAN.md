# SoftEther Android Engine Integration

## Status

The first integration scaffold is committed on the feature branch: reproducible pinned source preparation, Gradle module inclusion, Android revoke cleanup, native Flutter MethodChannel/EventChannel plumbing, a Dart bridge, event-parsing tests, and packaged upstream license texts. SoftEther is **not yet a user-facing connection engine**: VPN Gate UI and the app's single-engine state machine are not wired to this bridge, and no Android Gradle build or physical-device traffic test has been run.

## Selected upstream implementation

- Repository: https://github.com/hoang-rio/SoftEther-Android-Module
- Upstream branch inspected: `main`
- Exact upstream commit pinned for integration: `7310cb8af751b0ce176615b6d9ed61d8c2d0826d` (2026-11-06).
- License declared by upstream: Apache-2.0 for original module code.
- OpenSSL is a nested Git submodule at `src/main/cpp/openssl`; its license must be carried into app notices.
- `.gitmodules` also references `SoftEtherVPN_Stable`, but the current Android CMake source list builds the module's own `softether-core` sources and does not compile that reference checkout. The build-preparation step should initialize the pinned OpenSSL submodule only; the reference checkout is not a required build input.
- The upstream repository commits static `libssl.a` and `libcrypto.a` archives for `arm64-v8a`, `armeabi-v7a`, `x86`, and `x86_64`. CMake links these archives while compiling the JNI shared library. Their presence must be checked before invoking Gradle; do not silently fall back to host/system OpenSSL.
- The module uses CMake 3.22.1, NDK ABI filters for all four ABIs, AndroidX Core KTX, BouncyCastle, and Kotlin coroutines. Its Gradle file currently refers to `project.ext.compileSdkVersion`, `minSdkVersion`, and `targetSdkVersion`, so it must be adapted to Flutter's generated Gradle project and Kotlin plugin setup.

## What the module contains

- Android `VpnService` implementation: `vn.unlimit.softether.SoftEtherVpnService`.
- Parcelable connection configuration: `vn.unlimit.softether.model.ConnectionConfig`.
- `ACTION_CONNECT`, `ACTION_DISCONNECT`, and `EXTRA_CONFIG` service contract.
- State listener callbacks and assigned tunnel IP.
- Kotlin coroutine-based controller and native JNI implementation.
- CMake native build and OpenSSL static-library integration.
- TCP transport and SoftEther RUDP V1/V2 support according to its README and implementation plan.
- A service manifest entry with `BIND_VPN_SERVICE`, foreground service declarations and Android 14 special-use metadata.

## VPN Gate transport caveat discovered during review

The upstream module's RUDP implementation notes report that UDP-only VPN Gate relays did not connect in repeated sweeps, including with the official SoftEther client; the same relays could still work through their separate OpenVPN listener. Therefore:

- A VPN Gate row saying "UDP: Supported" is not sufficient evidence that a SoftEther UDP connection will work.
- Do not infer a SoftEther UDP port from the SoftEther TCP port.
- Prefer a relay with a published SoftEther TCP port for the first integration milestone.
- Keep the validated OpenVPN profile as the fallback path when a relay has no usable SoftEther TCP listener.
- Treat RUDP support in the Android module as a protocol capability, not proof of interoperability with every VPN Gate relay.

Upstream reference: https://github.com/hoang-rio/SoftEther-Android-Module/blob/main/RUDP_IMPLEMENTATION_PLAN.md

## Latest source audit (2026-12-09)

The upstream module was re-inspected at the exact pinned commit rather than relying on the earlier repository snapshot.

- `SoftEtherVpnService` exposes companion-object `addStateListener` / `removeStateListener`, current state and assigned IP; it accepts `ACTION_CONNECT` with Parcelable `ConnectionConfig` and `ACTION_DISCONNECT`.
- State callbacks include CONNECTING, TLS_HANDSHAKE, PROTOCOL_HANDSHAKE, AUTHENTICATING, SESSION_SETUP, CONNECTED, DISCONNECTING, DISCONNECTED, and ERROR.
- The service starts its foreground notification before parsing the action, then starts the controller coroutine. This must be retained when called with `ContextCompat.startForegroundService`.
- `ConnectionConfig` defaults to TCP enabled and UDP disabled. Its VPN Gate-oriented model includes a virtual hub, username/password, route/DNS settings, UDP port and optional excluded apps.
- `ConnectionController.disconnect()` is synchronous and may interrupt native sockets; service cleanup is asynchronous. The Flutter bridge must therefore treat the state callback—not merely completion of `startService` / `stopService`—as the authoritative lifecycle signal.
- The upstream service uses static listener collections. The bridge must add/remove exactly one listener per active EventChannel subscription and must not retain an Activity.
- The upstream `ConnectionConfig` defaults to full IPv4 and IPv6 routes. Importantly, a blank `localAddressV6` does **not** disable IPv6: the service derives a per-install ULA and still installs the IPv6 default route and DNS. A true IPv4-only first milestone therefore needs a small, explicit upstream patch (for example `enableIpv6=false`) that skips IPv6 address, DNS and route setup and installs an IPv6 sinkhole route. Merely passing an empty address or empty route list is not safe.
- Click2Ray's generated Android integration patch adds `onRevoke()` cleanup: it requests controller/TUN teardown and stops the foreground service when Android revokes VPN consent.
- Click2Ray's build-time patch also replaces the upstream IPv6 builder block with an IPv6 sinkhole route (`::/0`) and omits IPv6 DNS/address assignment. This is intentionally fail-closed until the module's IPv6 forwarding is independently verified; it must not be described as dual-stack support.
- The service's own notifications and resources are packaged inside the library; its manifest merges a second `VpnService` declaration. Click2Ray must not start this service while OpenVPN, Xray or Aether still owns the Android VPN slot.

## Required Click2Ray integration

### 1. Reproducible source acquisition

- Implemented in tool/prepare_softether_android.sh.
- Clone and checkout the exact upstream commit 7310cb8af751b0ce176615b6d9ed61d8c2d0826d.
- Initialize only the pinned OpenSSL headers submodule required by the current CMake build; the SoftEtherVPN_Stable reference submodule is not compiled by the current CMake source list.
- Run the upstream header-generation mode to materialize OpenSSL public headers from its .in templates before CMake configuration.
- Verify native source, generated headers and both static OpenSSL archives for all four ABIs.
- Copy the exact module and OpenSSL license texts into LICENSES/ before flutter pub get.

### 2. Android Gradle integration

- Implemented in tool/patch_softether_android.py and added to the Android workflow after flutter create.
- The patch includes android/softether as a Gradle subproject and adds it to the app dependencies.
- The upstream library's SDK references are adapted to compile/target SDK 36 and min SDK 23; the Kotlin Android plugin is explicitly applied.
- The upstream CMake configuration uses CMake 3.22.1 and the workflow's NDK 27.2.12479018.
- Prebuilt OpenSSL archives are validated for arm64-v8a, armeabi-v7a, x86 and x86_64; no host OpenSSL fallback is accepted by the preparation script.
- Still required: actual Gradle compilation, native ABI inspection, and final APK size review.

### 3. Manifest and Android service

- Merge the module's VPN service declaration into the app manifest.
- Reconcile foreground-service permissions and Android 14 `specialUse` declarations with the app's existing manifest.
- Keep the service non-exported and protected by `android.permission.BIND_VPN_SERVICE`.
- Do not register two active VPN services simultaneously.

### 4. Flutter platform bridge

- Implemented by tool/patch_softether_android.py in the generated Android MainActivity.
- MethodChannel methods: start, stop and status.
- EventChannel forwards CONNECTING, TLS_HANDSHAKE, PROTOCOL_HANDSHAKE, AUTHENTICATING, SESSION_SETUP, CONNECTED, DISCONNECTING, DISCONNECTED and ERROR, including the assigned IP.
- Android VPN consent is requested if the app does not already hold it.
- Dart wrapper: lib/core/softether_bridge.dart. Event parsing tests: test/softether_bridge_test.dart.
- `connectAndWait()` subscribes before service start, waits for a terminal native state, and requests teardown on handshake timeout. The method is a bridge primitive only; the VPN Gate UI and single-engine coordinator still do not call it.
- The initial native profile uses the validated numeric IPv4 relay address and advertised SoftEther TCP port; UDP/RUDP is intentionally disabled for the first milestone.
- `lib/core/vpngate_softether_policy.dart` now allows only a public IPv4 relay with an explicit SoftEther TCP port in range; a generic UDP flag is never converted into an RUDP port. Unit tests cover valid TCP, UDP-only rejection, private/special IPv4 ranges and invalid ports.
- The build-time patch forces IPv6 traffic into a sinkhole route while SoftEther is IPv4-only, preventing fallback to the physical network if the TUN route is accepted by Android. Physical-device leak testing remains mandatory.
- Event listeners are removed on stream cancellation and Activity destruction. Credentials are not logged.
- Remaining: wire the bridge into the VPN Gate UI and shared engine state machine, then verify tunnel traffic and shutdown on devices.

### 5. Single-engine handoff

Before SoftEther starts:

1. Set the app's handoff/busy guard.
2. Stop OpenVPN if active and wait for its disconnected callback.
3. Stop Xray/Aether if active and wait for service shutdown.
4. Start SoftEther only after the previous engine has released the Android VPN slot.
5. Keep the guard until the SoftEther service reports CONNECTED and a separate HTTPS egress check confirms traffic through the tunnel.

On stop, failure, Android revoke, or service death, clear the active engine state and prevent late callbacks from starting another engine.

### 6. VPN Gate mapping and security

- Use the validated numeric relay IP and the SoftEther port advertised by the official table.
- For public VPN Gate anonymous/password-compatible relays, use the module's documented VPN Gate credential convention only after confirming the current server guidance; do not assume every relay permits the same authentication mode or hub.
- Treat protocol support flags as discovery hints, not proof that the relay is reachable or accepts authentication.
- Do not silently fall back to another protocol after authentication failure.
- Validate the assigned IP, default route, DNS, IPv6 leak behavior, and public egress on a physical Android device.

## Acceptance checklist

- [ ] Pinned source and nested submodules are fetched reproducibly.
- [ ] Gradle configuration builds all intended Android ABIs.
- [ ] Native libraries load on physical arm64 and supported 32-bit devices.
- [ ] Manifest merges without duplicate/conflicting VPN service declarations.
- [ ] Android VPN consent and service start work on supported Android versions.
- [ ] Start/stop/reconnect/revoke/service-death transitions are race-safe.
- [ ] OpenVPN, Xray, Aether, and SoftEther never own the VPN slot simultaneously.
- [ ] VPN Gate SoftEther TCP works against multiple live relays.
- [ ] RUDP is separately validated; it is not assumed to work merely because TCP does.
- [ ] IPv4 traffic and DNS are verified on device.
- [ ] IPv6 sinkhole behavior is confirmed with leak tests on supported Android versions before SoftEther is exposed to users.
- [ ] Dual-stack SoftEther is not enabled until its native forwarding path and DNS behavior are separately verified.
- [ ] License notices and final APK native-library size are reviewed.

## Important limitation

The upstream repository's implementation plan reports its own protocol and instrumentation work as complete, but this is not evidence that the module builds or works when embedded in Click2Ray. Click2Ray must still perform its own Android build, native ABI checks, and physical-device tests. No APK build or CI workflow should be started until the user explicitly requests a new build.
