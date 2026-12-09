# MS-SSTP Android Engine Integration

## Status

Research only. VPN Gate SSTP capability can be discovered from its public server table, but Click2Ray does not yet have an SSTP connection engine. Do not expose an SSTP connect action until the module has been decoupled, bridged, built, and validated.

## Candidate implementation

- Repository: https://github.com/hoang-rio/Open-SSTP-Client
- Branch inspected: vpngate-connector
- Exact candidate revision audited: 2a3b7db874a7b9ffbf30d38bc4dae9db1f27b125 (2026-11-06; signed commit).
- License declared by repository: MIT.
- Main service: kittoku.osc.service.SstpVpnService.
- The service is in the root Android library module; app UI is separate under app/. The root module is therefore easier to isolate than the full app, but it is still tightly coupled to app state.

## Latest source audit (2026-12-09)

The candidate branch was re-fetched at its exact commit rather than relying on the earlier snapshot.

- The service exposes internal actions ACTION_VPN_CONNECT and ACTION_VPN_DISCONNECT, but the connect action does not carry an immutable connection object. It initializes Controller(SharedBridge(this)).
- SharedBridge constructs its own PreferenceManager default preferences and snapshots HOME_USERNAME, HOME_PASSWORD, PPP MTU/MRU, authentication methods, IPv4/IPv6 toggles and ULA settings from app-specific OscPrefKey values.
- SstpVpnService itself registers SharedPreferences listeners, persists the connected IP and reconnect life, and drives reconnect through app preference values. It has a TrafficListener for byte counters, but no clean public connection-state callback suitable for a Dart bridge.
- The service has no onRevoke() override at the pinned revision.
- The manifest declares the VPN service with BIND_VPN_SERVICE and specialUse foreground type, but also exports a Quick Settings tile and app-specific notification/theme/network-security resources. The tile should not be imported into Click2Ray.
- The root library Gradle file applies the Kotlin serialization plugin using a root variable $kotlin_version and depends on Preference KTX, Material, DocumentFile and kotlinx-serialization-json. It also references project.ext SDK values.
- The service's manifest currently marks the VPN service exported=true with BIND_VPN_SERVICE. Preserve the required VPN binding permission; do not blindly change exported semantics without checking Android's VPN service binding requirements.

## Integration blockers found

The candidate is not a self-contained Android VPN library:

- Its service reads and writes app-specific SharedPreferences through `OscPrefKey` accessors.
- It depends on `Controller`, `LogWriter`, `SharedBridge`, app preference definitions, and many resource IDs.
- The service starts from preference-driven state rather than a clean immutable connection-config Intent.
- Its manifest includes its own VPN service, Quick Settings tile, broad package queries, notification permissions, and a theme/network-security configuration.
- Its Gradle file references root project extension properties and a Kotlin serialization plugin version variable; these are not guaranteed in Flutter's generated Gradle project.
- It includes a foreground VPN service, so it must participate in the same single-engine handoff lock as Xray, Aether, OpenVPN and SoftEther.

Simply adding the repository as a Gradle dependency is not sufficient and may introduce duplicate resources, manifest conflicts, or a service that cannot be controlled by Click2Ray.

## Preferred decoupling design

Avoid writing VPN Gate credentials into the app's persistent default SharedPreferences. The cleanest adaptation is to introduce an in-memory SharedPreferences implementation for the SSTP service session:

- Build one immutable SstpSessionConfig from the validated VPN Gate row: hostname (for TLS identity/SNI), numeric relay IP (for the TCP socket), published SSTP port, username/password, server display name and IPv4/IPv6 policy.
- Populate an in-memory SharedPreferences adapter with the exact OscPrefKey values consumed by SstpVpnService, SharedBridge, SSLTerminal, IP terminal and Controller.
- Change SstpVpnService.onCreate and SharedBridge to use the same in-memory preferences instance rather than PreferenceManager.getDefaultSharedPreferences.
- Add a dedicated HOME_IP key so SSLTerminal can open the TCP socket to the validated numeric IP while SSLEngine and hostname verification continue using the published hostname. Do not replace TLS identity with the numeric IP.
- Keep automatic reconnect disabled for the first Click2Ray milestone; the existing upstream reconnect loop relies on preference counters and should not outlive the session config.
- On disconnect, revoke, service death or failed start, clear the in-memory session config and all listeners. Never persist the password or server credentials to disk.
- Add a lifecycle/status callback and an explicit onRevoke() teardown path before exposing the service to Flutter.

This isolates only the service/protocol core and avoids importing the upstream UI, profile manager, certificate-folder picker, app theme or Quick Settings tile.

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
