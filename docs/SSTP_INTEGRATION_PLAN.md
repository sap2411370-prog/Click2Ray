# MS-SSTP Android Engine Integration

## Status

Research only. VPN Gate SSTP capability can be discovered from its public server table, but Click2Ray does not yet have an SSTP connection engine. Do not expose an SSTP connect action until the module has been decoupled, bridged, built, and validated.

## Candidate implementation

- Repository: https://github.com/hoang-rio/Open-SSTP-Client
- Branch inspected: `vpngate-connector`
- License declared by repository: MIT.
- Main service: `kittoku.osc.service.SstpVpnService`.

## Integration blockers found

The candidate is not a self-contained Android VPN library:

- Its service reads and writes app-specific SharedPreferences through `OscPrefKey` accessors.
- It depends on `Controller`, `LogWriter`, `SharedBridge`, app preference definitions, and many resource IDs.
- The service starts from preference-driven state rather than a clean immutable connection-config Intent.
- Its manifest includes its own VPN service, Quick Settings tile, broad package queries, notification permissions, and a theme/network-security configuration.
- Its Gradle file references root project extension properties and a Kotlin serialization plugin version variable; these are not guaranteed in Flutter's generated Gradle project.
- It includes a foreground VPN service, so it must participate in the same single-engine handoff lock as Xray, Aether, OpenVPN and SoftEther.

Simply adding the repository as a Gradle dependency is not sufficient and may introduce duplicate resources, manifest conflicts, or a service that cannot be controlled by Click2Ray.

## Required adaptation

1. Pin an immutable upstream commit and retain its MIT license.
2. Extract the SSTP protocol/controller core from the preference- and UI-coupled application layer.
3. Define a small immutable connection model: hostname, validated IP, port, username, password, server name/SNI, routes, DNS, MTU and reconnect policy.
4. Add explicit connect/disconnect/status methods instead of relying on app preferences.
5. Add a lifecycle-safe Kotlin MethodChannel/EventChannel bridge.
6. Merge only the required service, foreground permissions and resources into Click2Ray's generated Android project.
7. Keep credentials out of logs and persistent preferences unless the user explicitly saves them.
8. Stop all other VPN engines before starting SSTP; do not allow concurrent VpnService ownership.
9. Verify actual HTTPS egress through the SSTP tunnel, then test DNS, IPv4/IPv6 leak behavior, stop, reconnect and Android revoke on physical devices.

## VPN Gate discovery

The official HTML server table can advertise SSTP support and provide an SSTP hostname. A default port of 443 is only a fallback convention when the table does not publish an explicit port; the app must still validate reachability and certificate/hostname behavior. An advertised SSTP flag does not guarantee a live relay or valid authentication.

## Acceptance checklist

- [ ] Protocol core is independent of the upstream app's SharedPreferences and UI.
- [ ] Gradle and manifest integration works in Flutter's generated Android project.
- [ ] Service lifecycle is controllable from Dart.
- [ ] Only one VPN engine can own the Android VPN slot.
- [ ] Hostname/SNI and certificate validation are correct.
- [ ] Multiple live VPN Gate relays connect successfully.
- [ ] Actual tunnel egress and DNS/IPv6 leak checks pass on a physical Android device.
- [ ] MIT and transitive dependency notices are included.

No APK build, Actions run, or release should be started until the user explicitly requests it.
