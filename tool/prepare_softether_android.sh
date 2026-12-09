#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODULE_DIR="$ROOT/android/softether"
UPSTREAM_URL="https://github.com/hoang-rio/SoftEther-Android-Module.git"
UPSTREAM_COMMIT="7310cb8af751b0ce176615b6d9ed61d8c2d0826d"

command -v git >/dev/null 2>&1 || { echo "git is required" >&2; exit 1; }

mkdir -p "$ROOT/android"
if [[ ! -d "$MODULE_DIR/.git" ]]; then
  if [[ -e "$MODULE_DIR" ]]; then
    echo "Refusing to overwrite non-git directory: $MODULE_DIR" >&2
    exit 1
  fi
  git clone --filter=blob:none --no-checkout "$UPSTREAM_URL" "$MODULE_DIR"
fi

git -C "$MODULE_DIR" fetch --depth 1 origin "$UPSTREAM_COMMIT"
git -C "$MODULE_DIR" checkout --detach "$UPSTREAM_COMMIT"
actual="$(git -C "$MODULE_DIR" rev-parse HEAD)"
[[ "$actual" == "$UPSTREAM_COMMIT" ]] || {
  echo "SoftEther source pin mismatch: expected $UPSTREAM_COMMIT, got $actual" >&2
  exit 1
}

# The current CMake build compiles the module's own softether-core sources.
# SoftEtherVPN_Stable is retained upstream as a protocol reference submodule;
# only the pinned OpenSSL headers are required for this Android build.
git -C "$MODULE_DIR" submodule update --init --depth 1 src/main/cpp/openssl
# OpenSSL's public headers are generated from .in templates at this pinned revision.
bash "$MODULE_DIR/src/main/cpp/build-openssl-android.sh" --headers-only

required=(
  "build.gradle"
  "src/main/AndroidManifest.xml"
  "src/main/java/vn/unlimit/softether/SoftEtherVpnService.kt"
  "src/main/java/vn/unlimit/softether/model/ConnectionConfig.kt"
  "src/main/cpp/CMakeLists.txt"
  "src/main/cpp/openssl/include/openssl/ssl.h"
  "src/main/cpp/softether-core/src/proto/softether_protocol.c"
  "src/main/cpp/jni/softether_jni.c"
  "LICENSE"
)
for file in "${required[@]}"; do
  [[ -s "$MODULE_DIR/$file" ]] || {
    echo "Required pinned SoftEther source is missing: $file" >&2
    exit 1
  }
done

for abi in arm64-v8a armeabi-v7a x86 x86_64; do
  for archive in libssl.a libcrypto.a; do
    [[ -s "$MODULE_DIR/src/main/jniLibs/$abi/$archive" ]] || {
      echo "Missing pinned OpenSSL archive: $abi/$archive" >&2
      exit 1
    }
  done
done

# Bundle the exact upstream license texts into the Flutter app's LICENSES asset.
LICENSE_DIR="$ROOT/LICENSES"
mkdir -p "$LICENSE_DIR"
cp "$MODULE_DIR/LICENSE" "$LICENSE_DIR/SoftEther-Android-Module-Apache-2.0.txt"
OPENSSL_LICENSE="$MODULE_DIR/src/main/cpp/openssl/LICENSE.txt"
[[ -s "$OPENSSL_LICENSE" ]] || {
  echo "Pinned OpenSSL LICENSE.txt is missing" >&2
  exit 1
}
cp "$OPENSSL_LICENSE" "$LICENSE_DIR/OpenSSL-Apache-2.0.txt"

echo "Prepared SoftEther Android module at $MODULE_DIR"
echo "Pinned source: $UPSTREAM_COMMIT"
echo "OpenSSL headers: initialized from the pinned submodule"
echo "Static OpenSSL archives: verified for all four Android ABIs"
