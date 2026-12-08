#!/usr/bin/env python3
"""Patch the generated Flutter Android host with read-only VPN lockdown status."""
from pathlib import Path
import re

matches = list(Path("android/app/src/main/kotlin").rglob("MainActivity.kt"))
if len(matches) != 1:
    raise SystemExit(f"Expected one generated MainActivity.kt, found {len(matches)}")
path = matches[0]
source = path.read_text(encoding="utf-8")
if "click2ray/system_vpn" in source:
    # Upgrade an already-generated bridge without replacing the existing handlers.
    if '"readUidTrafficStats"' not in source:
        anchor = "                    else -> result.notImplemented()"
        case = """                    "readUidTrafficStats" -> {
                        try {
                            val uid = Process.myUid()
                            result.success(
                                mapOf(
                                    "rxBytes" to TrafficStats.getUidRxBytes(uid),
                                    "txBytes" to TrafficStats.getUidTxBytes(uid)
                                )
                            )
                        } catch (error: Exception) {
                            result.error("TRAFFIC_STATS_UNAVAILABLE", error.message, null)
                        }
                    }
"""
        if anchor not in source:
            raise SystemExit("Could not locate existing MethodChannel handler fallback.")
        source = source.replace(anchor, case + anchor, 1)
    for item in ["import android.net.TrafficStats", "import android.os.Process"]:
        if item not in source:
            package_line_end = source.find("\\n") + 1
            source = source[:package_line_end] + item + "\\n" + source[package_line_end:]
    path.write_text(source, encoding="utf-8")
    print("Updated Android VPN bridge with app UID traffic counters.")
    raise SystemExit(0)

activity_match = re.search(r"class MainActivity\s*:\s*FlutterActivity\s*\(\s*\)\s*(?:\{\s*\})?", source)
if not activity_match:
    raise SystemExit("Unexpected Flutter MainActivity template; no changes made.")

replacement = """class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.click2ray/system_vpn")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getKillSwitchStatus" -> {
                        try {
                            val alwaysOnPackage = Settings.Secure.getString(
                                contentResolver, "always_on_vpn_app"
                            )
                            val lockdownEnabled = Settings.Secure.getInt(
                                contentResolver, "always_on_vpn_lockdown", 0
                            ) == 1
                            val alwaysOnForThisApp = alwaysOnPackage == packageName
                            result.success(
                                mapOf(
                                    "alwaysOnForThisApp" to alwaysOnForThisApp,
                                    "lockdownEnabled" to lockdownEnabled,
                                    "fullyEnabled" to (alwaysOnForThisApp && lockdownEnabled)
                                )
                            )
                        } catch (error: Exception) {
                            result.error("VPN_STATUS_UNAVAILABLE", error.message, null)
                        }
                    }
                    "openVpnSettings" -> {
                        try {
                            startActivity(Intent(Settings.ACTION_VPN_SETTINGS))
                            result.success(true)
                        } catch (error: Exception) {
                            result.error("VPN_SETTINGS_UNAVAILABLE", error.message, null)
                        }
                    }
                    "readUidTrafficStats" -> {
                        try {
                            val uid = Process.myUid()
                            result.success(
                                mapOf(
                                    "rxBytes" to TrafficStats.getUidRxBytes(uid),
                                    "txBytes" to TrafficStats.getUidTxBytes(uid)
                                )
                            )
                        } catch (error: Exception) {
                            result.error("TRAFFIC_STATS_UNAVAILABLE", error.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}"""
source = source[:activity_match.start()] + replacement + source[activity_match.end():]
imports = [
    "import android.content.Intent",
    "import android.net.TrafficStats",
    "import android.os.Process",
    "import android.provider.Settings",
    "import io.flutter.embedding.engine.FlutterEngine",
    "import io.flutter.plugin.common.MethodChannel",
]
if not source.startswith("package "):
    raise SystemExit("Generated MainActivity.kt has no package declaration.")
package_line_end = source.find("\n") + 1
if package_line_end <= 0:
    raise SystemExit("Generated MainActivity.kt package declaration is malformed.")
for item in imports:
    if item not in source:
        source = source[:package_line_end] + item + "\n" + source[package_line_end:]
        package_line_end = source.find("\n") + 1
path.write_text(source, encoding="utf-8")
print(f"Installed read-only Android VPN status bridge in {path}")
