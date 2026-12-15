cmake_minimum_required(VERSION 3.22)
project(emilua_notes LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Qml Quick QuickControls2)
qt_standard_project_setup()

set(ROOT "${CMAKE_CURRENT_SOURCE_DIR}")
set(OUT "${ROOT}/native/out/arm64-v8a")
set(VCPKG "${ROOT}/native/.build/vcpkg/installed/arm64-android")
set(QT_PC "${ROOT}/native/.build/qt6-pkgconfig")
if(NOT EXISTS "${OUT}/lib/libemilua-main.a" OR
   NOT EXISTS "${OUT}/lib/libemilua_qt6.a")
    message(FATAL_ERROR "Run bash native/build.sh first")
endif()

# Link the static Qt binding built by its upstream Meson project.
set(EMILUA_QT6_LIBRARY "${OUT}/lib/libemilua_qt6.a")

set(GENMAIN "${ROOT}/native/.build/build-host/emilua-genmain0")
set(GENMODS "${ROOT}/native/.build/build-host/emilua-genmods0")
if(NOT EXISTS "${GENMAIN}" OR NOT EXISTS "${GENMODS}")
    message(FATAL_ERROR "Run bash native/build.sh to build the host generators")
endif()
execute_process(
    COMMAND "${CMAKE_COMMAND}" -E env
        "PKG_CONFIG_LIBDIR=${OUT}/lib/pkgconfig:${VCPKG}/lib/pkgconfig:${QT_PC}"
        "LD_LIBRARY_PATH=${ROOT}/native/.build/build-host:$ENV{LD_LIBRARY_PATH}"
        "${GENMODS}" emilua_qt6
    OUTPUT_FILE "${CMAKE_CURRENT_BINARY_DIR}/mods.cpp"
    COMMAND_ERROR_IS_FATAL ANY
)
set(LAUNCHER "${CMAKE_CURRENT_BINARY_DIR}/launcher.cpp")
set(LAUNCHER_DEPFILE "${CMAKE_CURRENT_BINARY_DIR}/launcher.d")
add_custom_command(
    OUTPUT "${LAUNCHER}"
    COMMAND "${CMAKE_COMMAND}"
        "-DGENMAIN=${GENMAIN}"
        "-DINPUT=${ROOT}/lua"
        "-DOUTPUT=${LAUNCHER}"
        "-DDEPFILE=${LAUNCHER_DEPFILE}"
        "-DLIBRARY_PATH=${ROOT}/native/.build/build-host:$ENV{LD_LIBRARY_PATH}"
        -P "${ROOT}/cmake/RunGenmain.cmake"
    DEPENDS "${GENMAIN}" "${ROOT}/cmake/RunGenmain.cmake"
    DEPFILE "${LAUNCHER_DEPFILE}"
    COMMENT "Generating Emilua launcher"
    VERBATIM
)

set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
    "${GENMODS}" "${OUT}/lib/pkgconfig/emilua_qt6.pc"
)
qt_add_executable(emilua_notes
    "${LAUNCHER}"
    "${CMAKE_CURRENT_BINARY_DIR}/mods.cpp"
)
qt_add_qml_module(emilua_notes
    URI EmiluaNotes VERSION 1.0 RESOURCE_PREFIX "/" QML_FILES main.qml
)
target_include_directories(emilua_notes PRIVATE
    "${OUT}/include" "${VCPKG}/include" "${VCPKG}/include/luajit-2.1")
target_compile_definitions(emilua_notes PRIVATE
    EMILUA_STATIC_BUILD EMILUA_QT_STATIC_BUILD BOOST_DLL_USE_STD_FS
    BOOST_BEAST_USE_STD_STRING_VIEW BOOST_ASIO_DISABLE_CO_AWAIT
    BOOST_ASIO_DISABLE_STD_COROUTINE
)
file(GLOB NATIVE_LIBS "${VCPKG}/lib/*.a")
target_link_libraries(emilua_notes PRIVATE
    "${EMILUA_QT6_LIBRARY}" Qt6::QuickControls2
    "-Wl,--whole-archive" "${OUT}/lib/libemilua.a" "-Wl,--no-whole-archive"
    "-Wl,--start-group" "${OUT}/lib/libemilua-main.a" ${NATIVE_LIBS} "-Wl,--end-group"
)
set_target_properties(emilua_notes PROPERTIES
    QT_ANDROID_MIN_SDK_VERSION 34
    QT_ANDROID_TARGET_SDK_VERSION 34
    QT_ANDROID_PACKAGE_SOURCE_DIR "${ROOT}/android"
)
