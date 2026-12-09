# SoftEther Android Engine Integration

## Status

Research and integration design only. SoftEther is **not yet an available connection engine** in Click2Ray. VPN Gate protocol discovery may report that a relay advertises SoftEther, but the app must not offer a SoftEther connect action until the Android service, native binaries, lifecycle bridge, and traffic verification are integrated and tested.

## Selected upstream implementation

- Repository: https://github.com/hoang-rio/SoftEther-Android-Module
- Upstream branch inspected: `main`
- Upstream tree commit inspected: `7310cb8af751b0ce176615b6d9ed61d8c2d0826d`
- License declared by upstream: Apache-2.0 for original module code.
- Reference SoftEther implementation: `SoftEtherVPN_Stable`, declared Apache-2.0 by upstream.
- OpenSSL is a nested Git submodule and retains its own license; its license must be carried into the app's notices.
- The module's `.gitmodules` also references `SoftEtherVPN_Stable` as a submodule. Both nested dependencies must be pinned and fetched recursively; copying only the top-level source tree is incomplete.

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

## Required Click2Ray integration

### 1. Reproducible source acquisition

- Pin the upstream module to an immutable commit, not a moving branch.
- Fetch nested Git submodules recursively and pin their exact commits.
- Verify the source tree contains the native source, OpenSSL headers, and all required build scripts before continuing.
- Keep the module source and license notices in the build workspace; do not download executable/native artifacts from an unpinned URL.

### 2. Android Gradle integration

- Flutter currently creates the Android project during CI, so integration must run after `flutter create` and before Gradle compilation.
- Include the SoftEther Android library as a Gradle subproject and add it as an app dependency.
- Adapt its upstream Gradle file to the generated Flutter Android Gradle Plugin/Kotlin versions; the upstream script references `project.ext.compileSdkVersion`, `minSdkVersion`, and `targetSdkVersion`, which are not guaranteed to exist in the generated project.
- Confirm the configured NDK and CMake versions match the module's `CMakeLists.txt` (CMake 3.22.1) and ABI filters.
- Build OpenSSL for each shipped ABI as required by the module's CMake configuration. Do not rely on the module's system-OpenSSL fallback without proving that the Android NDK toolchain supplies compatible libraries.
- Check final APK size and native ABI coverage.

### 3. Manifest and Android service

- Merge the module's VPN service declaration into the app manifest.
- Reconcile foreground-service permissions and Android 14 `specialUse` declarations with the app's existing manifest.
- Keep the service non-exported and protected by `android.permission.BIND_VPN_SERVICE`.
- Do not register two active VPN services simultaneously.

### 4. Flutter platform bridge

Implement a dedicated MethodChannel and EventChannel in the generated Android `MainActivity`:

- `softEtherStart`: validate and translate the Dart map to `ConnectionConfig`, then start the module service using `ACTION_CONNECT` and `EXTRA_CONFIG`.
- `softEtherStop`: send `ACTION_DISCONNECT`.
- `softEtherStatus`: return the module's current state and assigned IP.
- Event stream: forward CONNECTING, TLS_HANDSHAKE, PROTOCOL_HANDSHAKE, AUTHENTICATING, SESSION_SETUP, CONNECTED, DISCONNECTING, DISCONNECTED, and ERROR.
- Remove listeners in the channel handler's lifecycle cleanup and avoid retaining an Activity reference from a static listener.
- Never send passwords or full configuration strings to logs.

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
- [ ] IPv4, IPv6, DNS, excluded apps, and traffic egress are verified on device.
- [ ] License notices and final APK native-library size are reviewed.

## Important limitation

The upstream repository's implementation plan reports its own protocol and instrumentation work as complete, but this is not evidence that the module builds or works when embedded in Click2Ray. Click2Ray must still perform its own Android build, native ABI checks, and physical-device tests. No APK build or CI workflow should be started until the user explicitly requests a new build.
