#!/usr/bin/env python3
"""Wire the pinned SoftEther Android library into Flutter's generated Android host."""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
ANDROID = ROOT / "android"
MODULE = ANDROID / "softether"
APP_GRADLE = ANDROID / "app" / "build.gradle.kts"
SETTINGS = ANDROID / "settings.gradle.kts"
SERVICE = MODULE / "src/main/java/vn/unlimit/softether/SoftEtherVpnService.kt"

for required in (MODULE / "build.gradle", APP_GRADLE, SETTINGS, SERVICE):
    if not required.is_file():
        raise SystemExit(f"Required Android integration input missing: {required}")

# Adapt the upstream Android library to the generated Flutter Gradle project.
gradle = (MODULE / "build.gradle").read_text(encoding="utf-8")
if "id 'org.jetbrains.kotlin.android'" not in gradle:
    gradle, count = re.subn(
        r"(plugins\s*\{\s*id\s+'com\.android\.library')",
        r"\1\n    id 'org.jetbrains.kotlin.android'",
        gradle,
        count=1,
    )
    if count != 1:
        raise SystemExit("Could not add the Kotlin Android plugin to SoftEther.")
gradle = gradle.replace(
    "compileSdk = project.ext.compileSdkVersion",
    "compileSdk 36",
)
gradle = gradle.replace(
    "minSdkVersion project.ext.minSdkVersion",
    "minSdkVersion 23",
)
gradle = gradle.replace(
    "targetSdkVersion project.ext.targetSdkVersion",
    "targetSdkVersion 36",
)
if "project.ext.compileSdkVersion" in gradle or "project.ext.minSdkVersion" in gradle or "project.ext.targetSdkVersion" in gradle:
    raise SystemExit("Unresolved upstream project.ext SDK reference remains.")
if "compileSdk 36" not in gradle or "minSdkVersion 23" not in gradle:
    raise SystemExit("SoftEther Gradle SDK adaptation did not apply.")
(MODULE / "build.gradle").write_text(gradle, encoding="utf-8")

# Include the local Android library without changing Flutter's plugin loader.
settings = SETTINGS.read_text(encoding="utf-8")
agp_match = re.search(
    r'id\(["\']com\.android\.application["\']\)\s+version\s+["\']([^"\']+)["\']\s+apply\s+false',
    settings,
)
if not agp_match:
    raise SystemExit("Could not read the generated Flutter Android Gradle Plugin version.")
if 'id("com.android.library")' not in settings:
    app_plugin = agp_match.group(0)
    library_plugin = f'id("com.android.library") version "{agp_match.group(1)}" apply false'
    settings = settings.replace(app_plugin, app_plugin + "\n    " + library_plugin, 1)
if 'id("org.jetbrains.kotlin.android")' not in settings:
    raise SystemExit("Generated Flutter settings do not declare the Kotlin Android plugin.")
if 'include(":softether")' not in settings:
    settings += '\ninclude(":softether")\nproject(":softether").projectDir = file("softether")\n'
SETTINGS.write_text(settings, encoding="utf-8")

app_gradle = APP_GRADLE.read_text(encoding="utf-8")
if 'implementation(project(":softether"))' not in app_gradle:
    match = re.search(r"dependencies\s*\{", app_gradle)
    if match:
        insert_at = match.end()
        app_gradle = app_gradle[:insert_at] + '\n    implementation(project(":softether"))' + app_gradle[insert_at:]
    else:
        # Flutter's recent Kotlin DSL template omits an empty dependencies
        # block. Add one rather than assuming a dependency was predeclared.
        app_gradle = app_gradle.rstrip() + '\n\ndependencies {\n    implementation(project(":softether"))\n}\n'
APP_GRADLE.write_text(app_gradle, encoding="utf-8")

# AndroidX Core 1.19.x currently requires compileSdk 37, while this
# pinned SoftEther library is intentionally built with compileSdk 36.
# Apply the compatibility constraint to EVERY Android subproject, not
# only :app; otherwise :softether fails checkReleaseAarMetadata.
root_gradle = ANDROID / "build.gradle.kts"
root_kotlin = root_gradle.is_file()
if not root_kotlin:
    root_gradle = ANDROID / "build.gradle"
if not root_gradle.is_file():
    raise SystemExit("Generated Android root Gradle build file is missing.")
root_text = root_gradle.read_text(encoding="utf-8")
marker = "CLICK2RAY_ANDROIDX_CORE_PIN"
if marker not in root_text:
    if root_kotlin:
        pin_block = """
// CLICK2RAY_ANDROIDX_CORE_PIN
subprojects {
    configurations.configureEach {
        resolutionStrategy.force(
            "androidx.core:core:1.17.0",
            "androidx.core:core-ktx:1.17.0"
        )
    }
}
"""
    else:
        pin_block = """
// CLICK2RAY_ANDROIDX_CORE_PIN
subprojects {
    configurations.configureEach {
        resolutionStrategy.force 'androidx.core:core:1.17.0', 'androidx.core:core-ktx:1.17.0'
    }
}
"""
    root_gradle.write_text(root_text.rstrip() + "\\n" + pin_block, encoding="utf-8")

# The upstream service does not override onRevoke() at the pinned commit.
# Add deterministic TUN/controller teardown when Android revokes VPN consent.
service = SERVICE.read_text(encoding="utf-8")
if "override fun onRevoke()" not in service:
    marker = "    override fun onDestroy()"
    if marker not in service:
        raise SystemExit("Could not find SoftEtherVpnService.onDestroy() insertion point.")
    service = service.replace(
        marker,
        """    override fun onRevoke() {
        Log.w(TAG, "VPN permission revoked by Android")
        mIsUserDisconnect = true
        stopVpn()
        super.onRevoke()
    }

""" + marker,
        1,
    )
# The upstream service installs an IPv6 default route even when
# localAddressV6 is blank (it derives a ULA). The pinned engine's packet
# forwarding and IPv6 transport have not been verified inside Click2Ray.
# Fail closed for this first integration milestone: do not advertise IPv6 DNS
# or an IPv6 tunnel address, and route all IPv6 traffic into the TUN sinkhole
# so it cannot silently escape over the physical network.
ipv6_start = "        // IPv6 tunnel: unique per-install ULA address, full default route, public DNS"
ipv6_end = "        // Exclude apps from VPN tunnel (they will use normal network instead)"
if "CLICK2RAY_IPV6_SINKHOLE" not in service:
    start = service.find(ipv6_start)
    end = service.find(ipv6_end, start + 1) if start >= 0 else -1
    if start < 0 or end < 0:
        raise SystemExit("Could not locate upstream IPv6 builder block for fail-closed patch.")
    service = service[:start] + """        // CLICK2RAY_IPV6_SINKHOLE
        // SoftEther IPv6 forwarding is not yet verified in Click2Ray.
        // Route IPv6 into the VPN TUN and do not assign an IPv6 DNS server;
        // packets are dropped by the current IPv4-only forwarding engine.
        builder.addRoute("::", 0)

""" + service[end:]
SERVICE.write_text(service, encoding="utf-8")

# Flutter creates this activity from --org com.click2ray --project-name click2ray.
activities = list((ANDROID / "app/src/main/kotlin").rglob("MainActivity.kt"))
if len(activities) != 1:
    raise SystemExit(f"Expected exactly one generated MainActivity.kt, found {len(activities)}")
activity_path = activities[0]
original = activity_path.read_text(encoding="utf-8")
package_match = re.search(r"^package\s+([\w.]+)", original, re.MULTILINE)
if not package_match:
    raise SystemExit("Cannot determine generated MainActivity package.")
package_name = package_match.group(1)

activity_template = r'''package __PACKAGE__

import android.app.Activity
import android.content.Intent
import android.net.VpnService
import android.net.TrafficStats
import android.os.Bundle
import android.os.Process
import android.provider.Settings
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import vn.unlimit.softether.SoftEtherVpnService
import vn.unlimit.softether.model.AuthMethod
import vn.unlimit.softether.model.ConnectionConfig
import vn.unlimit.softether.model.Route

class MainActivity : FlutterActivity(), EventChannel.StreamHandler {
    companion object {
        private const val METHOD_CHANNEL = "click2ray/softether"
        private const val EVENT_CHANNEL = "click2ray/softether_events"
        private const val VPN_PERMISSION_REQUEST = 7234
    }

    private var softEtherEvents: EventChannel.EventSink? = null
    private var pendingSoftEtherResult: MethodChannel.Result? = null
    private var pendingSoftEtherConfig: ConnectionConfig? = null

    private val softEtherStateListener = object : SoftEtherVpnService.StateListener {
        override fun onSoftEtherStateChanged(state: String, assignedIp: String) {
            softEtherEvents?.success(
                mapOf("state" to state, "assignedIp" to assignedIp)
            )
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            METHOD_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> handleSoftEtherStart(call.arguments, result)
                "stop" -> handleSoftEtherStop(result)
                "status" -> result.success(
                    mapOf(
                        "state" to SoftEtherVpnService.currentState,
                        "assignedIp" to SoftEtherVpnService.currentAssignedIp
                    )
                )
                else -> result.notImplemented()
            }
        }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            EVENT_CHANNEL
        ).setStreamHandler(this)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.click2ray/system_vpn"
        ).setMethodCallHandler { call, result ->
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

    private fun handleSoftEtherStart(arguments: Any?, result: MethodChannel.Result) {
        val args = arguments as? Map<*, *>
        if (args == null) {
            result.error("INVALID_ARGUMENT", "SoftEther connection arguments are missing.", null)
            return
        }

        val host = args["host"] as? String ?: ""
        val octets = host.split(".")
        if (octets.size != 4 || octets.any {
                val value = it.toIntOrNull()
                value == null || value !in 0..255
            }) {
            result.error("INVALID_HOST", "SoftEther requires a validated numeric IPv4 relay address.", null)
            return
        }

        val port = (args["port"] as? Number)?.toInt() ?: 0
        if (port !in 1..65535) {
            result.error("INVALID_PORT", "SoftEther TCP port is outside the valid range.", null)
            return
        }

        val country = (args["country"] as? String)?.take(48) ?: ""
        val config = ConnectionConfig(
            serverHost = host,
            serverPort = port,
            username = "vpn",
            password = "vpn",
            virtualHub = "VPN",
            sessionName = "Click2Ray - SoftEther",
            localAddress = "10.21.0.2",
            prefixLength = 24,
            dnsServer = "1.1.1.1",
            secondaryDnsServer = "1.0.0.1",
            mtu = 1400,
            routes = listOf(Route("0.0.0.0", 0)),
            localAddressV6 = "",
            prefixLengthV6 = 128,
            dnsServerV6 = "2606:4700:4700::1111",
            routesV6 = listOf(Route("::", 0)),
            useTcp = true,
            useUdp = false,
            udpPort = 0,
            country = country,
            authMethod = AuthMethod.AUTO,
            clientProductName = "Click2Ray",
            clientVersion = "1.1.0"
        )

        val permissionIntent = VpnService.prepare(this)
        if (permissionIntent != null) {
            if (pendingSoftEtherResult != null) {
                pendingSoftEtherResult?.error("REQUEST_REPLACED", "A previous VPN permission request was replaced.", null)
            }
            pendingSoftEtherResult = result
            pendingSoftEtherConfig = config
            try {
                @Suppress("DEPRECATION")
                startActivityForResult(permissionIntent, VPN_PERMISSION_REQUEST)
            } catch (error: Exception) {
                pendingSoftEtherResult = null
                pendingSoftEtherConfig = null
                result.error("VPN_PERMISSION", error.javaClass.simpleName, null)
            }
            return
        }

        try {
            startSoftEtherService(config)
            result.success(true)
        } catch (error: Exception) {
            result.error("SOFTETHER_START", error.javaClass.simpleName, null)
        }
    }

    private fun startSoftEtherService(config: ConnectionConfig) {
        val intent = Intent(this, SoftEtherVpnService::class.java).apply {
            action = SoftEtherVpnService.ACTION_CONNECT
            putExtra(SoftEtherVpnService.EXTRA_CONFIG, config)
        }
        ContextCompat.startForegroundService(this, intent)
    }

    private fun handleSoftEtherStop(result: MethodChannel.Result) {
        pendingSoftEtherResult?.error("CANCELLED", "SoftEther start was cancelled by the user.", null)
        pendingSoftEtherResult = null
        pendingSoftEtherConfig = null
        try {
            val intent = Intent(this, SoftEtherVpnService::class.java).apply {
                action = SoftEtherVpnService.ACTION_DISCONNECT
            }
            ContextCompat.startForegroundService(this, intent)
            result.success(true)
        } catch (error: Exception) {
            result.error("SOFTETHER_STOP", error.javaClass.simpleName, null)
        }
    }

    @Deprecated("Deprecated in Android")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != VPN_PERMISSION_REQUEST) return

        val callback = pendingSoftEtherResult
        val config = pendingSoftEtherConfig
        pendingSoftEtherResult = null
        pendingSoftEtherConfig = null

        if (resultCode != Activity.RESULT_OK || config == null) {
            callback?.error("VPN_PERMISSION_DENIED", "Android VPN permission was not granted.", null)
            return
        }

        try {
            startSoftEtherService(config)
            callback?.success(true)
        } catch (error: Exception) {
            callback?.error("SOFTETHER_START", error.javaClass.simpleName, null)
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        softEtherEvents = events
        SoftEtherVpnService.addStateListener(softEtherStateListener)
    }

    override fun onCancel(arguments: Any?) {
        SoftEtherVpnService.removeStateListener(softEtherStateListener)
        softEtherEvents = null
    }

    override fun onDestroy() {
        SoftEtherVpnService.removeStateListener(softEtherStateListener)
        softEtherEvents = null
        pendingSoftEtherResult?.error("ACTIVITY_DESTROYED", "Activity closed before VPN permission completed.", null)
        pendingSoftEtherResult = null
        pendingSoftEtherConfig = null
        super.onDestroy()
    }
}
'''
activity_path.write_text(activity_template.replace("__PACKAGE__", package_name), encoding="utf-8")

print("SoftEther Gradle module, revoke cleanup, and Flutter Method/Event channels are integrated.")
print("No Gradle build, APK build, or Android device test was run.")
