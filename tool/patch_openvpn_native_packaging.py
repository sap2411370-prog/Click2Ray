#!/usr/bin/env python3
"""Enable extraction of OpenVPN's bundled native engine on Android release APKs."""
from pathlib import Path

candidates = [Path("android/app/build.gradle"), Path("android/app/build.gradle.kts")]
gradle = next((p for p in candidates if p.is_file()), None)
if gradle is None:
    raise SystemExit("Generated Android app Gradle file was not found.")

source = gradle.read_text(encoding="utf-8")
if "useLegacyPackaging" in source:
    if "useLegacyPackaging = true" not in source:
        raise SystemExit("useLegacyPackaging exists but is not enabled; refusing to guess.")
    print(f"OpenVPN native-library extraction already enabled in {gradle}.")
    raise SystemExit(0)

# Find the generated top-level android { ... } block and its matching brace.
marker = "android"
start = source.find(marker)
while start >= 0:
    before_ok = start == 0 or not (source[start - 1].isalnum() or source[start - 1] == "_")
    after = start + len(marker)
    while after < len(source) and source[after].isspace():
        after += 1
    if before_ok and after < len(source) and source[after] == "{":
        break
    start = source.find(marker, start + len(marker))
if start < 0:
    raise SystemExit("Could not locate the Android Gradle configuration block.")

open_brace = source.find("{", start)
depth = 0
close_brace = None
for i in range(open_brace, len(source)):
    if source[i] == "{":
        depth += 1
    elif source[i] == "}":
        depth -= 1
        if depth == 0:
            close_brace = i
            break
if close_brace is None:
    raise SystemExit("Android Gradle block has unbalanced braces.")

addition = """
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }
"""
updated = source[:close_brace] + addition + source[close_brace:]
gradle.write_text(updated, encoding="utf-8")
verified = gradle.read_text(encoding="utf-8")
if "useLegacyPackaging = true" not in verified:
    raise SystemExit("Failed to verify OpenVPN native-library extraction setting.")
print(f"Enabled and verified useLegacyPackaging = true in {gradle}.")
