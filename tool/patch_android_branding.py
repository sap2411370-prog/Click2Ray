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
    <path android:fillColor="#FF090A0C" android:pathData="M0,0 H108 V108 H0 Z"/>
    <path android:fillColor="#00000000" android:strokeColor="#FFFFC21A"
        android:strokeWidth="13" android:strokeLineCap="square" android:strokeLineJoin="round"
        android:pathData="M78,15 C67,7 54,5 42,9 C19,15 7,33 7,54 C7,76 21,94 42,100 C55,104 69,101 80,94"/>
    <path android:fillColor="#00000000" android:strokeColor="#FFFFFFFF"
        android:strokeWidth="10" android:strokeLineCap="round" android:strokeLineJoin="round"
        android:pathData="M65,35 C58,29 48,28 40,34 C30,41 29,56 36,66 C43,76 56,78 66,70"/>
    <path android:fillColor="#FF080A0D" android:strokeColor="#FFFFC21A" android:strokeWidth="2"
        android:strokeLineJoin="round"
        android:pathData="M48,40 L87,53 L73,61 L85,76 L77,83 L65,67 L56,80 Z"/>
    <path android:fillColor="#FFFFC21A" android:pathData="M44,34 L40,27 L43,25 L47,32 Z M36,45 L28,42 L29,39 L38,42 Z M52,28 L54,20 L57,21 L55,29 Z"/>
</vector>
"""
(res / "drawable" / "click2ray_mark.xml").write_text(mark, encoding="utf-8")
(res / "drawable" / "click2ray_monochrome.xml").write_text("""<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">
    <path android:fillColor="#00000000" android:strokeColor="#FFFFFFFF"
        android:strokeWidth="13" android:strokeLineCap="square" android:strokeLineJoin="round"
        android:pathData="M78,15 C67,7 54,5 42,9 C19,15 7,33 7,54 C7,76 21,94 42,100 C55,104 69,101 80,94"/>
    <path android:fillColor="#00000000" android:strokeColor="#FFFFFFFF"
        android:strokeWidth="10" android:strokeLineCap="round" android:strokeLineJoin="round"
        android:pathData="M65,35 C58,29 48,28 40,34 C30,41 29,56 36,66 C43,76 56,78 66,70"/>
    <path android:fillColor="#FFFFFFFF"
        android:pathData="M48,40 L87,53 L73,61 L85,76 L77,83 L65,67 L56,80 Z"/>
</vector>
""", encoding="utf-8")
(res / "drawable" / "click2ray_notification.xml").write_text("""<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp" android:height="24dp" android:viewportWidth="108" android:viewportHeight="108">
    <path android:fillColor="#00000000" android:pathData="M78,15 C67,7 54,5 42,9 C19,15 7,33 7,54 C7,76 21,94 42,100 C55,104 69,101 80,94"
        android:strokeColor="#FFFFFFFF" android:strokeWidth="13" android:strokeLineCap="square" android:strokeLineJoin="round"/>
    <path android:fillColor="#00000000" android:strokeColor="#FFFFFFFF"
        android:strokeWidth="10" android:strokeLineCap="round" android:strokeLineJoin="round"
        android:pathData="M65,35 C58,29 48,28 40,34 C30,41 29,56 36,66 C43,76 56,78 66,70"/>
    <path android:fillColor="#FFFFFFFF" android:pathData="M48,40 L87,53 L73,61 L85,76 L77,83 L65,67 L56,80 Z"/>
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
    <monochrome android:drawable="@drawable/click2ray_monochrome"/>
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
