#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PUB_CACHE="${PUB_CACHE:-$HOME/.pub-cache}"
PLUGIN_ANDROID="$PUB_CACHE/hosted/pub.dev/flutter_v2ray_client-3.5.0/android"
SOURCE_DIR="$ROOT/.build/aether-source"
AETHER_COMMIT="d58f9d568083129ce2c767c85054021eb3ee6a38"
API_LEVEL=29
if [[ -z "${ANDROID_NDK_HOME:-}" || ! -d "$ANDROID_NDK_HOME" ]]; then echo "ANDROID_NDK_HOME must point to an installed Android NDK" >&2; exit 1; fi
command -v cargo >/dev/null 2>&1 || { echo "Rust/Cargo is required" >&2; exit 1; }
command -v go >/dev/null 2>&1 || { echo "Go is required to build the optional Psiphon backend" >&2; exit 1; }
if [[ ! -d "$SOURCE_DIR/.git" ]]; then mkdir -p "$(dirname "$SOURCE_DIR")"; git clone https://github.com/patterniha/Aether.git "$SOURCE_DIR"; fi
git -C "$SOURCE_DIR" fetch --depth 1 origin "$AETHER_COMMIT"
git -C "$SOURCE_DIR" checkout --detach "$AETHER_COMMIT"
CORE_DIR="$SOURCE_DIR/aether"
[[ -f "$CORE_DIR/Cargo.toml" && -f "$CORE_DIR/Cargo.lock" ]] || { echo "Pinned Aether source or Cargo.lock is missing" >&2; exit 1; }
HOST_TAG=""
for candidate in linux-x86_64 linux-arm64; do if [[ -d "$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/$candidate/bin" ]]; then HOST_TAG="$candidate"; break; fi; done
[[ -n "$HOST_TAG" ]] || { echo "NDK LLVM toolchain not found" >&2; exit 1; }
TOOLCHAIN="$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/$HOST_TAG/bin"
LIBCLANG_FILE="$(find "$ANDROID_NDK_HOME" /usr/lib /usr/local/lib -name 'libclang.so*' -print -quit 2>/dev/null || true)"
if [[ -z "$LIBCLANG_FILE" ]]; then
  echo "libclang shared library not found in NDK or system paths" >&2
  exit 1
fi
LIBCLANG_PATH="$(dirname "$LIBCLANG_FILE")"
export LIBCLANG_PATH
command -v cmake >/dev/null 2>&1 || { echo "cmake is required" >&2; exit 1; }
command -v pkg-config >/dev/null 2>&1 || { echo "pkg-config is required" >&2; exit 1; }
SYSROOT="$(cd "$TOOLCHAIN/../sysroot" && pwd)"
triple_for() { case "$1" in armeabi-v7a) echo armv7-linux-androideabi;; arm64-v8a) echo aarch64-linux-android;; x86_64) echo x86_64-linux-android;; *) echo "Unsupported ABI: $1" >&2; exit 1;; esac; }
clang_for() { case "$1" in armeabi-v7a) echo "armv7a-linux-androideabi${API_LEVEL}";; *) echo "$(triple_for "$1")${API_LEVEL}";; esac; }
OUT="$PLUGIN_ANDROID/src/main/jniLibs"
mkdir -p "$OUT"
for abi in armeabi-v7a arm64-v8a x86_64; do
  triple="$(triple_for "$abi")"; clang_target="$(clang_for "$abi")"
  env_triple="$(echo "$triple" | tr 'a-z-' 'A-Z_')"; under_triple="$(echo "$triple" | tr '-' '_')"
  rustup target add "$triple"
  release_dir="$CORE_DIR/target/$triple/release"; stale=0
  for candidate in "$release_dir"/build/boring-sys-*; do
    [[ -d "$candidate/out/build" ]] || continue
    cache="$candidate/out/build/CMakeCache.txt"
    if [[ ! -f "$candidate/out/build/libssl.a" || ! -f "$candidate/out/build/libcrypto.a" || ! -f "$cache" ]]; then stale=1; break; fi
    recorded="$(sed -n 's/^CMAKE_C_COMPILER:[^=]*=//p' "$cache" | head -1)"
    [[ -z "$recorded" || "$recorded" == "$TOOLCHAIN/clang" ]] || stale=1
  done
  if [[ "$stale" == "1" ]]; then rm -rf "$release_dir"/build/boring-sys-* "$release_dir"/.fingerprint/boring-sys-*; fi
  echo "[Aether] building $abi ($triple) at $AETHER_COMMIT"
  env \
    ANDROID_NDK_HOME="$ANDROID_NDK_HOME" ANDROID_NDK_ROOT="$ANDROID_NDK_HOME" \
    "CARGO_TARGET_${env_triple}_LINKER=$TOOLCHAIN/$clang_target-clang" \
    "CARGO_TARGET_${env_triple}_RUSTFLAGS=-C link-arg=-Wl,-z,max-page-size=16384 -C link-arg=-Wl,-z,common-page-size=16384" \
    "CC_${under_triple}=$TOOLCHAIN/clang" "CXX_${under_triple}=$TOOLCHAIN/clang++" \
    "CFLAGS_${under_triple}=--target=$clang_target" "CXXFLAGS_${under_triple}=--target=$clang_target" \
    "AR_${under_triple}=$TOOLCHAIN/llvm-ar" \
    "BINDGEN_EXTRA_CLANG_ARGS_${under_triple}=--target=$clang_target --sysroot=$SYSROOT" \
    "BORING_BSSL_RUST_CPPLIB_${under_triple}=static:-bundle=c++" \
    cargo build --release --locked --manifest-path "$CORE_DIR/Cargo.toml" --target "$triple" --bin aether
  produced="$CORE_DIR/target/$triple/release/aether"
  [[ -s "$produced" ]] || { echo "Aether binary missing for $abi" >&2; exit 1; }
  needed="$("$TOOLCHAIN/llvm-readelf" --dynamic-table "$produced" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p')"
  if grep -qx 'libc++_shared.so' <<< "$needed"; then echo "Unexpected libc++_shared.so dependency for $abi" >&2; exit 1; fi
  mkdir -p "$OUT/$abi"; cp "$produced" "$OUT/$abi/libaether.so"; chmod 755 "$OUT/$abi/libaether.so"
done

# Psiphon is a separate Go executable, not a Rust feature of libaether.so.
# Package it as an Android asset; AetherProcessManager copies it to app-private
# storage and marks it executable before launching Aether in Psiphon-only mode.
PSIPHON_SCRIPT="$SOURCE_DIR/psiphon-build.sh"
[[ -x "$PSIPHON_SCRIPT" ]] || { echo "Pinned Aether psiphon-build.sh is missing or not executable" >&2; exit 1; }
ASSET_ROOT="$ROOT/android/app/src/main/assets/click2ray/psiphon"
mkdir -p "$ASSET_ROOT"
for abi in armeabi-v7a arm64-v8a x86_64; do
  case "$abi" in
    armeabi-v7a) goarch=arm; goarm=7 ;;
    arm64-v8a) goarch=arm64; goarm="" ;;
    x86_64) goarch=amd64; goarm="" ;;
  esac
  target="$ASSET_ROOT/$abi"
  mkdir -p "$target"
  echo "[Psiphon] building Android $abi"
  # Build a static Linux/Android-compatible Go binary: Aether maps Android to linux in its own platform detection.
  bash "$PSIPHON_SCRIPT" linux "$goarch" "$target" "$goarm" "$target/licenses"
  test -s "$target/psiphon-tunnel-core"
  chmod 755 "$target/psiphon-tunnel-core"
done
echo "Aether binaries staged under $OUT"
echo "Psiphon Android executables staged under $ASSET_ROOT"