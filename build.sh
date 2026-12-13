#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
bash "$ROOT/native/build.sh"

: "${QT_ANDROID_ROOT:?Set QT_ANDROID_ROOT to Qt 6.7.2 android_arm64_v8a}"
: "${QT_HOST_ROOT:?Set QT_HOST_ROOT to Qt 6.7.2 gcc_64}"
: "${ANDROID_SDK_ROOT:?Set ANDROID_SDK_ROOT}"
export ANDROID_NDK_ROOT=${ANDROID_NDK_ROOT:-${ANDROID_NDK_HOME:-}}
export LD_LIBRARY_PATH="$QT_HOST_ROOT/lib:${LD_LIBRARY_PATH:-}"

# Qt 6.7 picks the newest installed SDK; keep this build pinned to API 34.
REAL_SDK=$ANDROID_SDK_ROOT
QT_SDK="$ROOT/build/android-sdk"
mkdir -p "$QT_SDK/platforms" "$QT_SDK/build-tools" "$QT_SDK/ndk"
ln -sfn "$REAL_SDK/platforms/android-34" "$QT_SDK/platforms/android-34"
ln -sfn "$REAL_SDK/build-tools/34.0.0" "$QT_SDK/build-tools/34.0.0"
ln -sfn "$REAL_SDK/platform-tools" "$QT_SDK/platform-tools"
ln -sfn "$ANDROID_NDK_ROOT" "$QT_SDK/ndk/26.1.10909125"
export ANDROID_SDK_ROOT="$QT_SDK"

cmake -S "$ROOT" -B "$ROOT/build/android" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$QT_ANDROID_ROOT/lib/cmake/Qt6/qt.toolchain.cmake" \
  -DQT_HOST_PATH="$QT_HOST_ROOT" \
  -DANDROID_ABI=arm64-v8a \
  -DANDROID_PLATFORM=android-34 \
  -DANDROID_SDK_ROOT="$ANDROID_SDK_ROOT" \
  -DANDROID_NDK_ROOT="$ANDROID_NDK_ROOT" \
  -DCMAKE_BUILD_TYPE=Debug
cmake --build "$ROOT/build/android" --target apk

echo "APK: $ROOT/build/android/android-build/build/outputs/apk/debug/android-build-debug.apk"
