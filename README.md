# Emilua Qt Android Notes

A small Android notes application written for **Emilua programmers**. The interface is **QML**, the application logic is **Lua**, and Emilua's own `qt6` module connects them. There is no handwritten Java, Android widget code, or WebView.

## Application structure

- `main.qml` — a Qt Quick `ApplicationWindow`, text field, add button, and a small note `ListView`. Long-pressing any row emits its index through `removeNote(int)`. It supplies a private storage path with `StandardPaths`.
- `lua/init.lua` — loads `qrc:/EmiluaNotes/main.qml`, receives add/remove signals, reads/appends/truncates `notes.txt` with `fs.open`, `fs.file_size`, pipe streams, `stream.read_all`, and `stream.write_all`, and updates the QML `notes` property. Removing deletes the selected line by index, so duplicate note text is handled correctly. Signal handlers spawn fibers as recommended by Emilua's Qt documentation.
- `CMakeLists.txt` — builds QML resources, generates `launcher.cpp` with `emilua-genmain` and `mods.cpp` with `emilua-genmods`, and links the upstream-built static Qt binding into the Android shared library. `emilua-genmods` consumes the binding's generated pkg-config metadata.
- `native/build.sh` — installs the pinned vcpkg dependency set for x86-64 host tools and ARM64 Android, builds `emilua-genmain` and `emilua-genmods`, and cross-builds the pinned upstream Emilua 0.12.4 and `libemilua_qt6` revisions with manpages disabled. CMake is the project's only application build system; Meson is invoked only for the upstream Emilua and Qt binding targets.
- `android/AndroidManifest.xml` — Qt's stock manifest template plus `allowNativeHeapPointerTagging="false"`, which LuaJIT needs when Android's tagged native heap pointers exceed its 47-bit pointer range.

Qt generates the Android `QtActivity` and Gradle project. The application logic is only Lua and QML; the custom manifest is overlaid on Qt's generated Android package.

## Requirements

- Linux x86_64 and JDK 17.
- Android SDK Platform 34, Build-Tools 34.0.0, Platform Tools, and NDK **26.1.10909125**.
- Qt **6.7.2** for `gcc_64` and `android_arm64_v8a`, including Qt Quick. The host installation also needs ICU.
- Git, CMake 3.22+, Ninja, Meson 1.3+, pkg-config, re2c, gperf, GNU AWK, Python 3, and `qemu-aarch64-static` for target-side build tools.

One way to install the pinned Qt and Android packages is:

```sh
python3 -m pip install --user aqtinstall meson
aqt install-qt linux desktop 6.7.2 linux_gcc_64 -O "$HOME/Qt" \
  --archives icu qtbase qtdeclarative qttools
aqt install-qt linux android 6.7.2 android_arm64_v8a -O "$HOME/Qt" \
  --archives icu qtbase qtdeclarative qttools
sdkmanager "platform-tools" "platforms;android-34" \
  "build-tools;34.0.0" "ndk;26.1.10909125"
```

On Debian/Ubuntu, the other host tools can be installed with:

```sh
sudo apt install git cmake ninja-build pkg-config re2c gperf gawk qemu-user-static
```

## Build

```sh
export QT_HOST_ROOT="$HOME/Qt/6.7.2/gcc_64"
export QT_ANDROID_ROOT="$HOME/Qt/6.7.2/android_arm64_v8a"
export ANDROID_SDK_ROOT="$HOME/Android/Sdk"
export ANDROID_NDK_ROOT="$ANDROID_SDK_ROOT/ndk/26.1.10909125"
export JAVA_HOME="/path/to/jdk-17"

bash build.sh
```

The first build bootstraps vcpkg and downloads and compiles the native dependency graph, so it takes time. Later builds reuse `native/.build/`. Target-side Emilua tools run under QEMU; set `QEMU_AARCH64` if your emulator has a different path. The script creates an SDK view under `build/android-sdk` to keep Qt's deployment step pinned to API 34 without changing your global SDK.

Install the resulting ARM64 debug APK on an Android 14/API 34+ device:

```sh
adb install -r build/android/android-build/build/outputs/apk/debug/android-build-debug.apk
```

## CI builds and releases

The GitHub Actions workflow in `.github/workflows/android.yml` builds the ARM64 debug APK for pushes to `master`, pull requests, and manual runs. Each successful run uploads the APK and its SHA-256 checksum as the `emilua-qt-android-notes-debug` workflow artifact, retained for 30 days. Qt installations and vcpkg downloads/installed packages are cached between runs.

Pushing a tag matching `v*` also publishes the APK and checksum to the corresponding GitHub Release. Re-running the workflow updates an existing release's assets with `--clobber`. The release job alone receives `contents: write` through GitHub's token; no signing secrets are required because the workflow publishes the debug APK, not a production-signed release.

## Scope and verification

This is intentionally only an ARM64 example with add, display, and long-press deletion of individual notes. Editing note text, sync, release signing, and other ABIs are out of scope. Qt's manifest template includes its standard permissions; review them before publishing.

The host generators and simplified native runtime were built successfully. `emilua-genmain` produced a launcher that passes a C++ syntax check, and every runtime Lua module was generated by ARM `luabcxxd` under QEMU. Lua syntax and QML lint checks pass. Root QML properties are written through `qml.object`; `qml.property` is read-only. As in Emilua's Qt Hello example, the script returns after `show()` while the registered callbacks keep the application alive.

On-device diagnosis established that Bionic's tagged native heap pointers made LuaJIT's 47-bit `checkptrGC()` validation reject its initial VM state allocation, so `lua_newstate()` returned null and Emilua exited with status 1. This check also applies to GC64 builds; GC64 does not permit tagged pointers. Disabling native heap pointer tagging for this process allowed startup to complete through `show()`. This is an Android-specific compatibility workaround, not evidence of memory exhaustion. The separate 16 KiB page-size warning comes from the pinned Qt 6.7.2 binaries' 4 KiB ELF alignment; resolving it requires a compatible Qt upgrade and is outside this example's scope.

## References

- [Emilua Qt 6 bindings](https://docs.emilua.org/qt6/1.2/ref/qt6.html)
- [Emilua Qt Hello example](https://gitlab.com/emilua/qt6/-/tree/qt6-1.2.x/example/hello)
- [Qt for Android prerequisites](https://doc.qt.io/qt-6.7/android-getting-started.html)

The example is licensed under BSL-1.0. Emilua, Qt, and their dependencies retain their own licenses.
