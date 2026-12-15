#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
NDK=${ANDROID_NDK_ROOT:-${ANDROID_NDK_HOME:-}}
[[ -n "$NDK" && -d "$NDK/toolchains/llvm/prebuilt/linux-x86_64" ]] || {
  echo "Set ANDROID_NDK_ROOT to NDK 26.1.10909125" >&2; exit 1; }
export ANDROID_NDK_HOME="$NDK"
: "${QT_ANDROID_ROOT:?Set QT_ANDROID_ROOT to Qt 6.7.2 android_arm64_v8a}"
: "${QT_HOST_ROOT:?Set QT_HOST_ROOT to Qt 6.7.2 gcc_64}"
for tool in git cmake ninja meson pkg-config re2c gperf gawk python3; do
  command -v "$tool" >/dev/null || { echo "Missing tool: $tool" >&2; exit 1; }
done
QEMU_AARCH64=${QEMU_AARCH64:-qemu-aarch64-static}
command -v "$QEMU_AARCH64" >/dev/null || {
  echo "Missing qemu-aarch64-static (set QEMU_AARCH64)" >&2; exit 1; }

WORK="$ROOT/.build"
EMILUA_REV=8007ff0d7c284e353d32c57d2ea8ae0b83c41b77
QT6_REV=92fc032c42b546ecc486084bcda6d1f0a8bb3b61
VCPKG_REV=db20020a4860fff83f4345c0f67f24eba553b7d7
mkdir -p "$WORK"

checkout() {
  local url=$1 rev=$2 dir=$3
  if [[ ! -d "$dir/.git" ]]; then
    git init -q "$dir"
    git -C "$dir" remote add origin "$url"
  fi
  if [[ $(git -C "$dir" rev-parse HEAD 2>/dev/null || true) != "$rev" ]]; then
    git -C "$dir" -c http.version=HTTP/1.1 fetch -q --depth 1 origin "$rev"
    git -C "$dir" checkout -q --detach FETCH_HEAD
  fi
}

EMILUA="$WORK/emilua"
checkout https://gitlab.com/emilua/emilua.git "$EMILUA_REV" "$EMILUA"
git -C "$EMILUA" reset --hard -q "$EMILUA_REV"
checkout https://gitlab.com/emilua/qt6.git "$QT6_REV" "$WORK/qt6"

# vcpkg supplies matching host and target dependency graphs. The host tools
# run on x86-64; the application and all of its dependencies target ARM64.
VCPKG="$WORK/vcpkg"
checkout https://github.com/microsoft/vcpkg.git "$VCPKG_REV" "$VCPKG"
git -C "$VCPKG" reset --hard -q "$VCPKG_REV"
[[ -x "$VCPKG/vcpkg" ]] || "$VCPKG/bootstrap-vcpkg.sh" -disableMetrics
export VCPKG_DISABLE_METRICS=1
DEPS=(
  boost-algorithm boost-asio boost-beast boost-container boost-context
  boost-core boost-dll boost-endian boost-hana boost-interprocess
  boost-intrusive boost-nowide boost-outcome boost-pool boost-predef
  boost-preprocessor boost-safe-numerics boost-scope-exit boost-smart-ptr
  boost-vmd luajit fmt serd sord cereal openssl libcap
)
"$VCPKG/vcpkg" install "${DEPS[@]}" \
  --triplet arm64-android --host-triplet x64-linux --allow-unsupported
"$VCPKG/vcpkg" install "${DEPS[@]}" \
  --triplet x64-linux --host-triplet x64-linux

PREFIX="$VCPKG/installed/arm64-android"
HOST_PREFIX="$VCPKG/installed/x64-linux"
TOOLCHAIN="$NDK/toolchains/llvm/prebuilt/linux-x86_64"
PKG_CONFIG=$(command -v pkg-config)
QT_PC="$WORK/qt6-pkgconfig"
rm -rf "$QT_PC"
mkdir -p "$QT_PC"
# Qt's Android package has no pkg-config files. Adapt the matching host
# module metadata to Android library names and mkspecs.
for pc in "$QT_HOST_ROOT"/lib/pkgconfig/*.pc; do
  sed -e "s|^prefix=.*|prefix=$QT_ANDROID_ROOT|" \
      -e 's/-l\(Qt6[^ ]*\)/-l\1_arm64-v8a/g' \
      -e 's|/linux-g++|/android-clang|g' \
      "$pc" > "$QT_PC/$(basename "$pc")"
done

CROSS="$WORK/android-arm64.ini"
NATIVE="$WORK/host.ini"
cat > "$CROSS" <<EOF
[binaries]
c = '$TOOLCHAIN/bin/aarch64-linux-android34-clang'
cpp = '$TOOLCHAIN/bin/aarch64-linux-android34-clang++'
ar = '$TOOLCHAIN/bin/llvm-ar'
ranlib = '$TOOLCHAIN/bin/llvm-ranlib'
strip = '$TOOLCHAIN/bin/llvm-strip'
pkg-config = '$PKG_CONFIG'
exe_wrapper = '$QEMU_AARCH64'

[built-in options]
# Static target tools run under QEMU without an Android rootfs.
c_link_args = ['-static']
cpp_link_args = ['-static']

[properties]
boost_root = '$PREFIX'
pkg_config_libdir = ['$WORK/build-arm64/meson-uninstalled', '$PREFIX/lib/pkgconfig', '$QT_PC']

[host_machine]
system = 'android'
cpu_family = 'aarch64'
cpu = 'aarch64'
endian = 'little'
EOF
cat > "$NATIVE" <<EOF
[built-in options]
cpp_link_args = ['-ldl', '-lm']

[properties]
boost_root = '$HOST_PREFIX'
pkg_config_libdir = ['$HOST_PREFIX/lib/pkgconfig']
EOF

# emilua-genmain and emilua-genmods must run on the build host.
HOST_BUILD="$WORK/build-host"
rm -rf "$HOST_BUILD"
meson setup "$HOST_BUILD" "$EMILUA" --native-file "$NATIVE" \
  --buildtype release -Ddefault_library=shared -Db_pch=false \
  -Denable_manpages=false -Ddisable_color=true -Denable_plugins=false \
  -Denable_tests=false -Denable_file_io=false -Dthread_support_level=1 \
  -Deintr_rtsigno=0
ninja -C "$HOST_BUILD" emilua-genmain0 emilua-genmods0

# Cross-build Emilua with epoll and target-side LuaJIT bytecode generation.
BUILD="$WORK/build-arm64"
rm -rf "$BUILD"
meson setup "$BUILD" "$EMILUA" --cross-file "$CROSS" --native-file "$NATIVE" \
  --buildtype release -Ddefault_library=static -Db_pch=false \
  -Denable_manpages=false -Ddisable_color=true -Denable_plugins=false \
  -Denable_tests=false -Denable_file_io=false -Dthread_support_level=1 \
  -Deintr_rtsigno=0
ninja -C "$BUILD" libemilua.a libemilua-main.a

OUT="$ROOT/out/arm64-v8a"
rm -rf "$OUT"
mkdir -p "$OUT/include" "$OUT/lib/pkgconfig"
cp -R "$EMILUA/include/emilua" "$OUT/include/"
cp "$BUILD/include/emilua/config.h" "$OUT/include/emilua/config.h"
cp "$BUILD/libemilua.a" "$BUILD/libemilua-main.a" "$OUT/lib/"
cp "$BUILD/meson-private/emilua.pc" "$BUILD/meson-private/emilua_main.pc" \
  "$OUT/lib/pkgconfig/"

# Build the pluginless Qt binding with its upstream Meson target.
QT6_BUILD="$WORK/build-qt6-arm64"
rm -rf "$QT6_BUILD"
PATH="$QT_HOST_ROOT/bin:$QT_HOST_ROOT/libexec:$PATH" \
LD_LIBRARY_PATH="$QT_HOST_ROOT/lib:${LD_LIBRARY_PATH:-}" \
meson setup "$QT6_BUILD" "$WORK/qt6" --cross-file "$CROSS" \
  --native-file "$NATIVE" --prefix "$OUT" --buildtype release \
  -Ddefault_library=static -Denable_manpages=false
ninja -C "$QT6_BUILD" libemilua_qt6.a
cp -R "$WORK/qt6/include/emilua_qt" "$OUT/include/"
cp "$QT6_BUILD/libemilua_qt6.a" "$OUT/lib/"
cp "$QT6_BUILD/meson-private/emilua_qt6.pc" "$OUT/lib/pkgconfig/"
echo "Built Emilua and the Qt binding in $OUT"
