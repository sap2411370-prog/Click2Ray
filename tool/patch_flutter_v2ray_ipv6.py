#!/usr/bin/env python3
"""Patch flutter_v2ray_client 3.5.0 with dual-stack TUN support for Click2Ray."""
from pathlib import Path
import re
import sys

root = Path.home() / ".pub-cache/hosted/pub.dev/flutter_v2ray_client-3.5.0/android/src/main/java/dev/amirzr/flutter_v2ray_client/v2ray"
service_path = root / "services/V2rayVPNService.java"
utilities_path = root / "utils/Utilities.java"
core_manager_path = root / "core/V2rayCoreManager.java"
plugin_path = root.parent / "FlutterV2rayPlugin.java"
manager_source = Path(__file__).with_name("AetherProcessManager.java")
manager_target = root.parent / "AetherProcessManager.java"

for path in (service_path, utilities_path, core_manager_path, plugin_path, manager_source):
    if not path.is_file():
        raise SystemExit(f"Expected flutter_v2ray_client 3.5.0 source not found: {path}")

service = service_path.read_text(encoding="utf-8")
pattern = re.compile(
    r"    private boolean establishVpnInterface\(\) \{.*?\n    \}\n\n    private static boolean isPlainIpAddress",
    re.S,
)
replacement = r'''    private boolean establishVpnInterface() {
        Intent prepareIntent = prepare(this);
        if (prepareIntent != null) {
            Log.e("V2rayVPNService", "VPN permission not granted");
            return false;
        }

        boolean ipv6Enabled = false;
        try {
            JSONObject config = new JSONObject(v2rayConfig.V2RAY_FULL_JSON_CONFIG);
            ipv6Enabled = config.optBoolean("_click2ray_ipv6", false);
        } catch (Exception e) {
            Log.w("V2rayVPNService", "Could not read Click2Ray IPv6 preference", e);
        }

        try {
            mInterface = buildVpnInterface(ipv6Enabled);
            if (mInterface == null) return false;
            Log.i("V2rayVPNService", ipv6Enabled
                    ? "Dual-stack IPv4/IPv6 VPN interface established"
                    : "IPv4 VPN interface established with IPv6 leak protection");
        } catch (Exception ipv6Error) {
            if (!ipv6Enabled) {
                Log.e("V2rayVPNService", "Failed to establish IPv4 VPN interface", ipv6Error);
                return false;
            }
            Log.w("V2rayVPNService", "IPv6 interface unavailable; retrying safely with IPv4-only and IPv6 sinkhole", ipv6Error);
            try {
                // Tell Xray to return IPv4 DNS answers only on the fallback path.
                JSONObject fallbackConfig = new JSONObject(v2rayConfig.V2RAY_FULL_JSON_CONFIG);
                fallbackConfig.put("_click2ray_ipv6", false);
                JSONObject fallbackDns = fallbackConfig.optJSONObject("dns");
                if (fallbackDns != null) {
                    fallbackDns.put("queryStrategy", "UseIPv4");
                }
                v2rayConfig.V2RAY_FULL_JSON_CONFIG = fallbackConfig.toString();
                mInterface = buildVpnInterface(false);
                if (mInterface == null) return false;
            } catch (Exception fallbackError) {
                Log.e("V2rayVPNService", "IPv4 fallback VPN interface also failed", fallbackError);
                return false;
            }
        }

        isRunning = true;
        vpnInterfaceReady = true;
        return true;
    }

    private ParcelFileDescriptor buildVpnInterface(boolean ipv6Enabled) throws Exception {
        boolean aetherEnabled = false;
        try {
            JSONObject config = new JSONObject(v2rayConfig.V2RAY_FULL_JSON_CONFIG);
            aetherEnabled = config.optBoolean("_click2ray_aether", false);
        } catch (Exception e) {
            Log.w("V2rayVPNService", "Could not read Click2Ray Aether preference", e);
        }
        Builder builder = new Builder();
        builder.setSession(v2rayConfig.REMARK != null ? v2rayConfig.REMARK : "Click2Ray");
        // Conservative inner MTU reduces fragmentation/black-hole issues on
        // mobile carriers and restrictive paths; keep a lower upstream value.
        builder.setMtu(Math.min(VPN_MTU, 1280));
        builder.addAddress("26.26.26.1", 30);
        builder.addRoute("0.0.0.0", 0);

        if (ipv6Enabled) {
            // ULA address for the local TUN endpoint; Xray's native TUN owns packet processing.
            builder.addAddress("fd00:1:fd00:1:fd00:1:fd00:2", 126);
            builder.addRoute("::", 0);
        } else {
            // Fail closed: never establish an IPv4-only tunnel if IPv6 could bypass it.
            // If the platform cannot install the IPv6 sinkhole route, VPN startup must fail.
            builder.addAddress("fd00:1:fd00:1:fd00:1:fd00:1", 126);
            builder.addRoute("::", 0);
        }

        if (aetherEnabled) {
            // Aether is a separate native process without VpnService socket
            // protection. Keep the app UID outside the TUN to prevent loops.
            try {
                builder.addDisallowedApplication(getPackageName());
            } catch (Exception e) {
                throw new IllegalStateException("Cannot exclude Click2Ray from its own VPN; refusing Aether to prevent a routing loop", e);
            }
        } else {
            // In Xray mode, include the app UID in the TUN. This is required
            // for in-app public-IP and authoritative DNS leak probes to measure
            // the VPN route rather than the underlying network.
            Log.i("V2rayVPNService", "Click2Ray app traffic is included in VPN for routed security probes");
        }
        if (v2rayConfig.BLOCKED_APPS != null) {
            for (String app : v2rayConfig.BLOCKED_APPS) {
                // In Xray mode the app itself must stay in the TUN so its
                // security probes measure the VPN route. Aether mode excludes
                // the app above to prevent its unprotected native sockets looping.
                if (!aetherEnabled && getPackageName().equals(app)) {
                    continue;
                }
                try {
                    builder.addDisallowedApplication(app);
                } catch (Exception ignored) {
                }
            }
        }

        boolean addedDns = false;
        try {
            JSONObject json = new JSONObject(v2rayConfig.V2RAY_FULL_JSON_CONFIG);
            JSONObject dnsObject = json.optJSONObject("dns");
            JSONArray serversArray = dnsObject == null ? null : dnsObject.optJSONArray("servers");
            if (serversArray != null) {
                for (int i = 0; i < serversArray.length(); i++) {
                    Object entry = serversArray.get(i);
                    String candidate = null;
                    if (entry instanceof String) {
                        candidate = (String) entry;
                    } else if (entry instanceof JSONObject) {
                        candidate = ((JSONObject) entry).optString("address", null);
                    }
                    if (candidate != null && isPlainIpAddress(candidate)
                            && (ipv6Enabled || !candidate.contains(":"))) {
                        try {
                            builder.addDnsServer(candidate);
                            addedDns = true;
                        } catch (IllegalArgumentException e) {
                            Log.w("V2rayVPNService", "Skipping unavailable VPN DNS server " + candidate, e);
                        }
                    }
                }
            }
        } catch (Exception e) {
            Log.w("V2rayVPNService", "Could not read DNS servers from Xray config", e);
        }
        if (!addedDns) {
            builder.addDnsServer("1.1.1.1");
            if (ipv6Enabled) {
                try {
                    builder.addDnsServer("2606:4700:4700::1111");
                } catch (IllegalArgumentException e) {
                    Log.w("V2rayVPNService", "IPv6 DNS unavailable on this device", e);
                }
            }
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            builder.setMetered(false);
        }

        try {
            if (mInterface != null) {
                mInterface.close();
                mInterface = null;
            }
        } catch (Exception ignored) {
        }

        ParcelFileDescriptor established = builder.establish();
        if (established == null) {
            throw new IllegalStateException("VpnService.Builder.establish returned null");
        }
        return established;
    }

    private static boolean isPlainIpAddress'''
service2, count = pattern.subn(replacement, service, count=1)
if count != 1:
    raise SystemExit("Could not locate the expected VPN interface method; no source files changed.")

core_manager = core_manager_path.read_text(encoding="utf-8")
# Do not publish CONNECTED just because startLoop() returned. The native
# service must confirm that libv2ray actually owns a running core first.
old_start_state = '''            coreController.startLoop(config, tunFd);
            V2RAY_STATE = AppConfigs.V2RAY_STATES.V2RAY_CONNECTED;
            if (isV2rayCoreRunning()) {
                showNotification(v2rayConfig);
            }'''
new_start_state = '''            coreController.startLoop(config, tunFd);
            long startupDeadline = System.currentTimeMillis() + 5000L;
            while (!isV2rayCoreRunning() && System.currentTimeMillis() < startupDeadline) {
                try {
                    Thread.sleep(100L);
                } catch (InterruptedException interrupted) {
                    Thread.currentThread().interrupt();
                    throw new IllegalStateException("Interrupted while waiting for Xray core startup", interrupted);
                }
            }
            if (!isV2rayCoreRunning()) {
                V2RAY_STATE = AppConfigs.V2RAY_STATES.V2RAY_DISCONNECTED;
                throw new IllegalStateException("Xray startLoop returned but native core is not running");
            }
            V2RAY_STATE = AppConfigs.V2RAY_STATES.V2RAY_CONNECTED;
            showNotification(v2rayConfig);'''
if old_start_state in core_manager:
    core_manager = core_manager.replace(old_start_state, new_start_state, 1)
elif 'Xray startLoop returned but native core is not running' not in core_manager:
    raise SystemExit("Could not locate native Xray start state transition.")
old_start_failure = '''        } catch (Exception e) {
            Log.e(V2rayCoreManager.class.getSimpleName(), "startCore failed =>", e);
            return false;
        }
        return true;'''
new_start_failure = '''        } catch (Exception e) {
            V2RAY_STATE = AppConfigs.V2RAY_STATES.V2RAY_DISCONNECTED;
            if (countDownTimer != null) {
                try { countDownTimer.cancel(); } catch (Exception ignored) {}
            }
            Log.e(V2rayCoreManager.class.getSimpleName(), "startCore failed =>", e);
            return false;
        }
        return true;'''
if old_start_failure in core_manager:
    core_manager = core_manager.replace(old_start_failure, new_start_failure, 1)
elif 'V2RAY_STATE = AppConfigs.V2RAY_STATES.V2RAY_DISCONNECTED;' not in core_manager:
    raise SystemExit("Could not locate native core startup failure handler.")
old_notification_guard = '''        // Check notification permission for Android 13+
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (ActivityCompat.checkSelfPermission(context,
                    Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                return;
            }
        }'''
new_notification_guard = '''        // Android may hide this notification when permission is denied, but
        // the foreground service must still call startForeground().
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                ActivityCompat.checkSelfPermission(context,
                        Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            Log.w("V2rayCoreManager", "POST_NOTIFICATIONS denied; foreground notification may be hidden");
        }'''
if old_notification_guard in core_manager:
    core_manager = core_manager.replace(old_notification_guard, new_notification_guard, 1)
elif 'POST_NOTIFICATIONS denied; foreground notification may be hidden' not in core_manager:
    raise SystemExit("Could not locate notification permission guard in V2rayCoreManager.java.")

utilities = utilities_path.read_text(encoding="utf-8")
needle = '''            JSONObject json = new JSONObject(config);
            JSONArray inbounds = json.optJSONArray("inbounds");'''
insert = '''            JSONObject json = new JSONObject(config);
            boolean ipv6Enabled = json.optBoolean("_click2ray_ipv6", false);
            json.remove("_click2ray_ipv6");
            json.remove("_click2ray_aether");
            JSONArray inbounds = json.optJSONArray("inbounds");'''
if needle in utilities:
    utilities2 = utilities.replace(needle, insert, 1)
elif 'json.optBoolean("_click2ray_ipv6", false)' in utilities:
    utilities2 = utilities
else:
    raise SystemExit("Could not locate Utilities.ensureTunInbound config parser.")
# Ensure the private Aether marker never reaches Xray, including when a
# previously patched pub-cache copy is reused by CI.
if 'json.remove("_click2ray_aether");' not in utilities2:
    marker = '            json.remove("_click2ray_ipv6");'
    if marker not in utilities2:
        raise SystemExit("Could not locate private IPv6 marker removal.")
    utilities2 = utilities2.replace(marker, marker + "\n            json.remove(\"_click2ray_aether\");", 1)

old_dns = '''            if (!dns.has("queryStrategy")) {
                dns.put("queryStrategy", "UseIPv4");
            }'''
new_dns = '''            if (!dns.has("queryStrategy")) {
                dns.put("queryStrategy", ipv6Enabled ? "UseIP" : "UseIPv4");
            }'''
forced_dns = '''            dns.put("queryStrategy", ipv6Enabled ? "UseIP" : "UseIPv4");'''
if old_dns in utilities2:
    utilities2 = utilities2.replace(old_dns, new_dns, 1)
elif forced_dns in utilities2:
    utilities2 = utilities2.replace(forced_dns, new_dns, 1)
elif 'if (!dns.has("queryStrategy"))' not in utilities2:
    raise SystemExit("Could not locate DNS queryStrategy block.")

# Add a native Aether process bridge to the pinned plugin. The Aether executable
# is built separately and packaged in the plugin's jniLibs/<abi>/libaether.so.
plugin = plugin_path.read_text(encoding="utf-8")
manager_java = manager_source.read_text(encoding="utf-8")
field_anchor = "    private final ExecutorService executor = Executors.newCachedThreadPool();"
field_insert = field_anchor + "\n    private static AetherProcessManager aetherProcessManager;"
if "private static AetherProcessManager aetherProcessManager;" not in plugin:
    if field_anchor not in plugin:
        raise SystemExit("Could not locate FlutterV2rayPlugin executor field.")
    plugin = plugin.replace(field_anchor, field_insert, 1)

context_anchor = "        this.appContext = binding.getApplicationContext();"
context_insert = context_anchor + "\n        aetherProcessManager = AetherProcessManager.getInstance(this.appContext);"
if "aetherProcessManager = AetherProcessManager.getInstance(this.appContext);" not in plugin:
    if context_anchor not in plugin:
        raise SystemExit("Could not locate FlutterV2rayPlugin application context setup.")
    plugin = plugin.replace(context_anchor, context_insert, 1)

case_anchor = "                default:\n                    break;"
case_insert = '''                case "startAether":
                    executor.submit(() -> {
                        try {
                            boolean ipv6 = Boolean.TRUE.equals(call.argument("ipv6"));
                            result.success(aetherProcessManager.start(ipv6));
                        } catch (Exception e) {
                            Log.e("FlutterV2rayPlugin", "Aether startup failed", e);
                            result.error("AETHER_START", e.getMessage(), null);
                        }
                    });
                    break;
                case "stopAether":
                    executor.submit(() -> {
                        try {
                            aetherProcessManager.stop();
                            result.success(null);
                        } catch (Exception e) {
                            result.error("AETHER_STOP", e.getMessage(), null);
                        }
                    });
                    break;
                case "aetherStatus":
                    result.success(aetherProcessManager != null && aetherProcessManager.isRunning());
                    break;
                case "aetherLastLog":
                    result.success(aetherProcessManager == null ? "" : aetherProcessManager.getLastOutput());
                    break;
                default:
                    break;'''
if 'case "startAether":' not in plugin:
    if case_anchor not in plugin:
        raise SystemExit("Could not locate FlutterV2rayPlugin method switch default.")
    plugin = plugin.replace(case_anchor, case_insert, 1)

# Copy the manager into the plugin Java package and persist all patched sources.
service_path.write_text(service2, encoding="utf-8")
utilities_path.write_text(utilities2, encoding="utf-8")
# Stop Aether only after Xray has stopped, including notification/OS-driven
# teardown, so active Xray sockets are not cut off prematurely.
stop_anchor = '''        try {
            stopForeground(true);'''
stop_insert = '''        try {
            dev.amirzr.flutter_v2ray_client.AetherProcessManager.getInstance(this).stop();
        } catch (Exception e) {
            Log.w("V2rayVPNService", "Aether shutdown during VPN teardown failed", e);
        }

        try {
            stopForeground(true);'''
if "AetherProcessManager.getInstance(this).stop();" not in service2:
    if stop_anchor not in service2:
        raise SystemExit("Could not locate post-Xray VPN service teardown hook.")
    service2 = service2.replace(stop_anchor, stop_insert, 1)

old_revoke = '''    @Override
    public void onRevoke() {
        try {
            V2rayCoreManager.getInstance().stopCore();
        } catch (Exception e) {
            stopAllProcess();
        }
    }'''
new_revoke = '''    @Override
    public void onRevoke() {
        try {
            V2rayCoreManager.getInstance().stopCore();
        } catch (Exception e) {
            Log.e("V2rayVPNService", "Xray shutdown during VPN revoke failed", e);
        }
        try {
            dev.amirzr.flutter_v2ray_client.AetherProcessManager.getInstance(this).stop();
        } catch (Exception e) {
            Log.w("V2rayVPNService", "Aether shutdown during VPN revoke failed", e);
        }
        stopAllProcess();
        super.onRevoke();
    }'''
if old_revoke in service2:
    service2 = service2.replace(old_revoke, new_revoke, 1)
else:
    revoke_start = service2.find("public void onRevoke()")
    revoke_end = service2.find("\n    }", revoke_start)
    revoke_block = service2[revoke_start:revoke_end + 6] if revoke_start >= 0 and revoke_end >= 0 else ""
    if "AetherProcessManager.getInstance(this).stop();" not in revoke_block:
        raise SystemExit("Could not locate onRevoke cleanup hook.")

plugin_path.write_text(plugin, encoding="utf-8")
core_manager_path.write_text(core_manager, encoding="utf-8")
manager_target.write_text(manager_java, encoding="utf-8")
service_path.write_text(service2, encoding="utf-8")
print("Patched flutter_v2ray_client 3.5.0: dual-stack TUN, IPv4 fallback, fail-closed IPv6, DNS strategy, and supervised native Aether bridge.")
