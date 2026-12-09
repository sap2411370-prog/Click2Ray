#!/usr/bin/env python3
"""Install Click2Ray vector brand assets and a launcher shortcut tile."""
from pathlib import Path
import re

root = Path("android/app/src/main")
res = root / "res"
(res / "drawable").mkdir(parents=True, exist_ok=True)
(res / "mipmap-anydpi-v26").mkdir(parents=True, exist_ok=True)
(res / "mipmap-anydpi").mkdir(parents=True, exist_ok=True)

# Main shield/globe mark: scalable vector, no embedded text.
mark = """<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp"
    android:viewportWidth="108" android:viewportHeight="108">
    <path android:fillColor="#102536" android:pathData="M54,4 C69,13 83,16 96,19 L96,51 C96,75 78,94 54,104 C30,94 12,75 12,51 L12,19 C25,16 39,13 54,4 Z"/>
    <path android:fillColor="#00000000" android:strokeColor="#48D8F0" android:strokeWidth="4" android:pathData="M54,12 C68,20 79,22 88,25 L88,51 C88,70 74,86 54,95 C34,86 20,70 20,51 L20,25 C29,22 40,20 54,12 Z"/>
    <path android:fillColor="#00000000" android:strokeColor="#21B6D7" android:strokeWidth="3" android:pathData="M32,53 C32,40 42,30 54,30 C66,30 76,40 76,53 C76,66 66,76 54,76 C42,76 32,66 32,53 Z"/>
    <path android:fillColor="#00000000" android:strokeColor="#48D8F0" android:strokeWidth="2.5" android:pathData="M54,30 C44,40 44,66 54,76 M54,30 C64,40 64,66 54,76 M34,46 L74,46 M34,60 L74,60"/>
    <path android:fillColor="#54E0B0" android:pathData="M53,43 L72,50 L54,63 L57,54 L46,51 Z"/>
</vector>
"""
(res / "drawable" / "click2ray_mark.xml").write_text(mark, encoding="utf-8")
(res / "drawable" / "click2ray_notification.xml").write_text("""<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24">
    <path android:fillColor="#FFFFFFFF" android:pathData="M12,1.5 L21,5 V11.2 C21,16.3 17.3,20.4 12,22.5 C6.7,20.4 3,16.3 3,11.2 V5 Z"/>
    <path android:fillColor="#FF102536" android:pathData="M12,4 L18,6.3 V11 C18,14.4 15.7,17.4 12,19 C8.3,17.4 6,14.4 6,11 V6.3 Z"/>
    <path android:fillColor="#FFFFFFFF" android:pathData="M11,7 L17,10 L11,15 L12,11.7 L8,10.7 Z"/>
</vector>
""", encoding="utf-8")
(res / "drawable" / "ic_click2ray_tile.xml").write_text(mark, encoding="utf-8")
(res / "values").mkdir(parents=True, exist_ok=True)
(res / "values" / "click2ray_brand.xml").write_text("""<resources>
    <color name="click2ray_brand_background">#07111D</color>
</resources>
""", encoding="utf-8")
(res / "mipmap-anydpi-v26" / "ic_launcher.xml").write_text("""<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/click2ray_brand_background"/>
    <foreground android:drawable="@drawable/click2ray_mark"/>
</adaptive-icon>
""", encoding="utf-8")
(res / "mipmap-anydpi" / "ic_launcher.xml").write_text(mark, encoding="utf-8")

manifest = root / "AndroidManifest.xml"
source = manifest.read_text(encoding="utf-8")
notification_permission = '    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>'
if "android.permission.POST_NOTIFICATIONS" not in source:
    source = source.replace("<application", notification_permission + "\n    <application", 1)
# Aether is shipped as an executable ELF inside jniLibs; extraction is required
# so ProcessBuilder can launch it from ApplicationInfo.nativeLibraryDir.
if 'android:extractNativeLibs="false"' in source:
    source = source.replace('android:extractNativeLibs="false"', 'android:extractNativeLibs="true"', 1)
elif 'android:extractNativeLibs=' not in source:
    source = source.replace("<application", '<application android:extractNativeLibs="true"', 1)
source = re.sub(r'android:icon="@mipmap/ic_launcher"', 'android:icon="@mipmap/ic_launcher"', source)
service = """        <service
            android:name=".Click2RayQuickSettingsTile"
            android:label="Click2Ray"
            android:icon="@drawable/ic_click2ray_tile"
            android:permission="android.permission.BIND_QUICK_SETTINGS_TILE"
            android:exported="true">
            <intent-filter>
                <action android:name="android.service.quicksettings.action.QS_TILE" />
            </intent-filter>
        </service>
"""
if "Click2RayQuickSettingsTile" not in source:
    source = source.replace("</application>", service + "    </application>", 1)
manifest.write_text(source, encoding="utf-8")

# Aether is an executable packaged under jniLibs, so force legacy extraction.
gradle_candidates = [
    Path("android/app/build.gradle.kts"),
    Path("android/app/build.gradle"),
]
gradle_file = next((path for path in gradle_candidates if path.exists()), None)
if gradle_file is None:
    raise SystemExit("Could not locate android/app Gradle build file.")
gradle_source = gradle_file.read_text(encoding="utf-8")
if re.search(r"useLegacyPackaging\s*=\s*false", gradle_source):
    gradle_source = re.sub(
        r"useLegacyPackaging\s*=\s*false",
        "useLegacyPackaging = true",
        gradle_source,
        count=1,
    )
elif "useLegacyPackaging" not in gradle_source:
    gradle_source, count = re.subn(
        r"(android\s*\{)",
        lambda match: match.group(1) + """
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }
""",
        gradle_source,
        count=1,
    )
    if count != 1:
        raise SystemExit("Could not configure native library extraction for Aether.")
gradle_file.write_text(gradle_source, encoding="utf-8")

matches = list(Path("android/app/src/main/kotlin").rglob("MainActivity.kt"))
if len(matches) != 1:
    raise SystemExit(f"Expected one MainActivity.kt, found {len(matches)}")
activity = matches[0]
package = re.search(r'^package\s+([\w.]+)', activity.read_text(encoding="utf-8"), re.M)
if not package:
    raise SystemExit("Cannot detect Android Kotlin package")
tile = activity.parent / "Click2RayQuickSettingsTile.kt"
tile.write_text(f"""package {package.group(1)}

import android.app.PendingIntent
import android.content.Intent
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.widget.Toast

/**
 * Quick Settings shortcut. Android requires the user to add this tile manually.
 * It opens Click2Ray; it deliberately does not pretend to toggle VPN state.
 */
class Click2RayQuickSettingsTile : TileService() {{
    override fun onStartListening() {{
        super.onStartListening()
        qsTile?.apply {{
            label = "Click2Ray"
            state = Tile.STATE_INACTIVE
            updateTile()
        }}
    }}

    override fun onClick() {{
        super.onClick()
        val launch = packageManager.getLaunchIntentForPackage(packageName)
        if (launch == null) {{
            Toast.makeText(this, "Click2Ray در دسترس نیست", Toast.LENGTH_SHORT).show()
            return
        }}
        launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0)
        val pending = PendingIntent.getActivity(this, 0, launch, flags)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {{
            startActivityAndCollapse(pending)
        }} else {{
            startActivityAndCollapse(launch)
        }}
    }}
}}
""", encoding="utf-8")
print("Installed Click2Ray adaptive launcher icon, monochrome notification glyph, and Quick Settings launch tile.")
