cmake_minimum_required(VERSION 3.14)
project(runner LANGUAGES CXX)

# Classic Bluetooth (SPP) 配置
# 默认启用 SPP 蓝牙搜索（已修复 winsock 冲突）
# 如需禁用，设置 AGC_DISABLE_CLASSIC_BT=ON
if(NOT DEFINED AGC_DISABLE_CLASSIC_BT)
  set(AGC_DISABLE_CLASSIC_BT OFF)
endif()

if(DEFINED AGC_PLUGIN_REGISTRANT_CC AND NOT AGC_PLUGIN_REGISTRANT_CC STREQUAL "")
  set(_AGC_PLUGIN_REGISTRANT_CC "${AGC_PLUGIN_REGISTRANT_CC}")
else()
  set(_AGC_PLUGIN_REGISTRANT_CC "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc")
endif()

set(RUNNER_SOURCES
  "flutter_window.cpp"
  "main.cpp"
  "utils.cpp"
  "win32_window.cpp"
  "dfu_handler.cpp"
  "bluetooth_handler.cpp"
  "rtsp_gstreamer_handler.cpp"
  "physical_joystick_handler.cpp"
  "physical_joystick_haptic_handler.cpp"
  "physical_joystick_profile_registry.cpp"
  "virtual_serial_bridge_handler.cpp"
  "tts_sapi_handler.cpp"
  "tts_player_handler.cpp"
  "openipc_handler.cpp"
  "${_AGC_PLUGIN_REGISTRANT_CC}"
  "Runner.rc"
  "runner.exe.manifest"
)
if(NOT AGC_DISABLE_CLASSIC_BT)
  list(APPEND RUNNER_SOURCES "classic_bluetooth_handler.cpp")
endif()

add_executable(${BINARY_NAME} WIN32 ${RUNNER_SOURCES})

# Optional GStreamer (MSVC x64 dev)：设置环境变量 GSTREAMER_1_0_ROOT_MSVC_X86_64 后重新 CMake 配置以启用低延迟视频
if(DEFINED ENV{GSTREAMER_1_0_ROOT_MSVC_X86_64})
  set(AGC_GSTREAMER_ROOT "$ENV{GSTREAMER_1_0_ROOT_MSVC_X86_64}")
elseif(DEFINED ENV{GSTREAMER_1_0_ROOT_MSVC_X86})
  set(AGC_GSTREAMER_ROOT "$ENV{GSTREAMER_1_0_ROOT_MSVC_X86}")
else()
  set(AGC_GSTREAMER_ROOT "")
endif()
if(AGC_GSTREAMER_ROOT AND EXISTS "${AGC_GSTREAMER_ROOT}/include/gstreamer-1.0/gst/gst.h")
  target_compile_definitions(${BINARY_NAME} PRIVATE AGC_HAVE_GSTREAMER=1)
  target_include_directories(${BINARY_NAME} PRIVATE
    "${AGC_GSTREAMER_ROOT}/include/gstreamer-1.0"
    "${AGC_GSTREAMER_ROOT}/include/glib-2.0"
    "${AGC_GSTREAMER_ROOT}/lib/glib-2.0/include")
  if(EXISTS "${AGC_GSTREAMER_ROOT}/lib/gstreamer-1.0/include")
    target_include_directories(${BINARY_NAME} PRIVATE
      "${AGC_GSTREAMER_ROOT}/lib/gstreamer-1.0/include")
  endif()
  target_link_directories(${BINARY_NAME} PRIVATE "${AGC_GSTREAMER_ROOT}/lib")
  target_link_libraries(${BINARY_NAME} PRIVATE
    gstreamer-1.0
    gstbase-1.0
    gstvideo-1.0
    gstapp-1.0
    gstpbutils-1.0
    gobject-2.0
    glib-2.0
    intl)
  # 将 GStreamer runtime 打包到应用目录（无需用户额外安装系统级 GStreamer）
  set(AGC_GSTREAMER_RUNTIME_BIN_DIR "${AGC_GSTREAMER_ROOT}/bin")
  set(AGC_GSTREAMER_RUNTIME_PLUGIN_DIR "${AGC_GSTREAMER_ROOT}/lib/gstreamer-1.0")
  set(AGC_GSTREAMER_STAGE_SCRIPT "${CMAKE_SOURCE_DIR}/../scripts/stage_gstreamer_windows_release.ps1")
  if(NOT EXISTS "${AGC_GSTREAMER_STAGE_SCRIPT}")
    set(AGC_GSTREAMER_STAGE_SCRIPT "${CMAKE_CURRENT_SOURCE_DIR}/../../scripts/stage_gstreamer_windows_release.ps1")
  endif()
  if(EXISTS "${AGC_GSTREAMER_RUNTIME_BIN_DIR}" AND EXISTS "${AGC_GSTREAMER_STAGE_SCRIPT}")
    add_custom_command(TARGET ${BINARY_NAME} POST_BUILD
      COMMAND powershell -NoProfile -ExecutionPolicy Bypass -File
              "${AGC_GSTREAMER_STAGE_SCRIPT}"
              -DestDir "$<TARGET_FILE_DIR:${BINARY_NAME}>"
              -GstRoot "${AGC_GSTREAMER_ROOT}"
      COMMENT "Staging slim GStreamer runtime (DLLs only, no .a/.exe duplicate bin)"
    )
  elseif(EXISTS "${AGC_GSTREAMER_RUNTIME_BIN_DIR}")
    message(WARNING "stage_gstreamer_windows_release.ps1 missing; GStreamer bundle may be oversized")
  endif()
  message(STATUS "GStreamer enabled for Windows runner: ${AGC_GSTREAMER_ROOT}")
else()
  message(STATUS "GStreamer not found (optional). Set GSTREAMER_1_0_ROOT_MSVC_X86_64 to enable Windows native RTSP.")
endif()

if(AGC_DISABLE_CLASSIC_BT)
  target_compile_definitions(${BINARY_NAME} PRIVATE AGC_DISABLE_CLASSIC_BT=1)
  message(STATUS "Classic Bluetooth (SPP) disabled. Set AGC_DISABLE_CLASSIC_BT=OFF to enable.")
else()
  target_compile_definitions(${BINARY_NAME} PRIVATE AGC_CLASSIC_BT_ENABLED=1)
endif()

# Apply the standard set of build settings. This can be removed for applications
# that need different build settings.
apply_standard_settings(${BINARY_NAME})

# Disable encoding warnings for files with UTF-8 characters
target_compile_options(${BINARY_NAME} PRIVATE /utf-8)

# Add preprocessor definitions for the build version.
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION=\"${FLUTTER_VERSION}\"")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MAJOR=${FLUTTER_VERSION_MAJOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MINOR=${FLUTTER_VERSION_MINOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_PATCH=${FLUTTER_VERSION_PATCH}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_BUILD=${FLUTTER_VERSION_BUILD}")
target_compile_definitions(${BINARY_NAME} PRIVATE "$<$<CONFIG:Release>:AGC_DISABLE_LOGS=1>")

# Disable Windows macros that collide with C++ standard library functions.
# Note: WIN32_LEAN_AND_MEAN, NOMINMAX, and _WINSOCKAPI_ are already defined
# globally in the parent CMakeLists.txt, but we ensure they're set here too
target_compile_definitions(${BINARY_NAME} PRIVATE 
  "NOMINMAX"
  "WIN32_LEAN_AND_MEAN"
  "_WINSOCKAPI_"
)

# Add dependency libraries and include directories. Add any application-specific
# dependencies here.
target_link_libraries(${BINARY_NAME} PRIVATE flutter flutter_wrapper_app)
if(AGC_HAVE_OPENIPC_WFB AND TARGET agc_wfb_ng)
  target_compile_definitions(${BINARY_NAME} PRIVATE
    AGC_HAVE_OPENIPC_WFB=1
    WFBNG_WINDOWS=1
    _CRT_SECURE_NO_WARNINGS
    _WINSOCK_DEPRECATED_NO_WARNINGS)
  target_link_libraries(${BINARY_NAME} PRIVATE agc_wfb_ng)
  if(HAVE_LIBUSB)
    # openipc_handler uses libusb directly when WFB-NG is enabled.
    target_compile_definitions(${BINARY_NAME} PRIVATE HAVE_LIBUSB)
  endif()
  message(STATUS "OpenIPC WFB-NG enabled for Windows runner")
endif()
target_link_libraries(${BINARY_NAME} PRIVATE "dwmapi.lib")
# WinRT libraries for flutter_tts plugin
target_link_libraries(${BINARY_NAME} PRIVATE "windowsapp.lib" "runtimeobject.lib")
# Shell32 library for CommandLineToArgvW function
target_link_libraries(${BINARY_NAME} PRIVATE "shell32.lib")
# Filesystem library for UTF-8 path support on Windows
if(MSVC)
  # MSVC automatically links filesystem with C++17
else()
  target_link_libraries(${BINARY_NAME} PRIVATE stdc++fs)
endif()
target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")
# Patched registrant may live under CMAKE_BINARY_DIR; header stays in flutter/.
target_include_directories(${BINARY_NAME} PRIVATE "${FLUTTER_MANAGED_DIR}")

# Option to disable libusb (avoids winsock vs winsock2 conflict with classic Bluetooth on Windows)
# Build with: cmake -DAGC_DISABLE_LIBUSB=ON ... or flutter build windows (uses this by default for Windows exe)
if(NOT DEFINED AGC_DISABLE_LIBUSB)
  # 默认开启 DFU（需要 libusb）。如需关闭再显式设置 AGC_DISABLE_LIBUSB=ON。
  set(AGC_DISABLE_LIBUSB OFF)
endif()

# Find libusb for DFU support (skip if disabled)
if(AGC_DISABLE_LIBUSB)
  target_compile_definitions(${BINARY_NAME} PRIVATE DFU_STUB_MODE)
  message(STATUS "libusb disabled (AGC_DISABLE_LIBUSB=ON). DFU uses stub. Set AGC_DISABLE_LIBUSB=OFF to enable.")
else()
find_package(PkgConfig QUIET)
if(PkgConfig_FOUND)
  pkg_check_modules(LIBUSB QUIET libusb-1.0)
  if(LIBUSB_FOUND)
    target_include_directories(${BINARY_NAME} PRIVATE ${LIBUSB_INCLUDE_DIRS})
    target_link_libraries(${BINARY_NAME} PRIVATE ${LIBUSB_LIBRARIES})
    target_compile_options(${BINARY_NAME} PRIVATE ${LIBUSB_CFLAGS_OTHER})
    target_compile_definitions(${BINARY_NAME} PRIVATE HAVE_LIBUSB)
    message(STATUS "Found libusb via pkg-config")
  else()
    # Try to find libusb manually (for Windows, typically installed via vcpkg)
    find_path(LIBUSB_INCLUDE_DIR libusb-1.0/libusb.h
      PATHS
      ${CMAKE_SOURCE_DIR}/third_party/libusb/include
      ${CMAKE_SOURCE_DIR}/../third_party/libusb/include
      "C:/vcpkg/installed/x64-windows/include"
      "C:/vcpkg/installed/x86-windows/include"
    )
    find_library(LIBUSB_LIBRARY
      NAMES usb-1.0 libusb-1.0
      PATHS
      ${CMAKE_SOURCE_DIR}/third_party/libusb/lib
      ${CMAKE_SOURCE_DIR}/../third_party/libusb/lib
      "C:/vcpkg/installed/x64-windows/lib"
      "C:/vcpkg/installed/x86-windows/lib"
    )
    if(LIBUSB_INCLUDE_DIR AND LIBUSB_LIBRARY)
      target_include_directories(${BINARY_NAME} PRIVATE ${LIBUSB_INCLUDE_DIR})
      target_link_libraries(${BINARY_NAME} PRIVATE ${LIBUSB_LIBRARY})
      target_compile_definitions(${BINARY_NAME} PRIVATE HAVE_LIBUSB)
      message(STATUS "Found libusb manually: ${LIBUSB_LIBRARY}")
    else()
      message(WARNING "libusb not found. DFU functionality will not work. Install libusb via vcpkg or package manager.")
      # Define stub implementation when libusb is not available
      target_compile_definitions(${BINARY_NAME} PRIVATE DFU_STUB_MODE)
    endif()
  endif()
else()
  # Try manual find if pkg-config not available
  find_path(LIBUSB_INCLUDE_DIR libusb-1.0/libusb.h
    PATHS
    ${CMAKE_SOURCE_DIR}/third_party/libusb/include
    ${CMAKE_SOURCE_DIR}/../third_party/libusb/include
    "C:/vcpkg/installed/x64-windows/include"
  )
  find_library(LIBUSB_LIBRARY
    NAMES usb-1.0 libusb-1.0
    PATHS
    ${CMAKE_SOURCE_DIR}/third_party/libusb/lib
    ${CMAKE_SOURCE_DIR}/../third_party/libusb/lib
    "C:/vcpkg/installed/x64-windows/lib"
  )
  if(LIBUSB_INCLUDE_DIR AND LIBUSB_LIBRARY)
    target_include_directories(${BINARY_NAME} PRIVATE ${LIBUSB_INCLUDE_DIR})
    target_link_libraries(${BINARY_NAME} PRIVATE ${LIBUSB_LIBRARY})
    target_compile_definitions(${BINARY_NAME} PRIVATE HAVE_LIBUSB)
    message(STATUS "Found libusb manually: ${LIBUSB_LIBRARY}")
  else()
    message(WARNING "libusb not found. DFU functionality will not work. Install libusb via vcpkg or package manager.")
    # Define stub implementation when libusb is not available
    target_compile_definitions(${BINARY_NAME} PRIVATE DFU_STUB_MODE)
  endif()
endif()

# Ensure bundled libusb DLL is next to the exe (required at runtime when linking libusb-1.0.lib)
set(AGC_BUNDLED_LIBUSB_DLL "${CMAKE_SOURCE_DIR}/third_party/libusb/dll/libusb-1.0.dll")
if(EXISTS "${AGC_BUNDLED_LIBUSB_DLL}")
  add_custom_command(TARGET ${BINARY_NAME} POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "${AGC_BUNDLED_LIBUSB_DLL}"
            "$<TARGET_FILE_DIR:${BINARY_NAME}>"
    COMMENT "Copying bundled libusb-1.0.dll next to executable"
  )
  install(FILES "${AGC_BUNDLED_LIBUSB_DLL}"
    DESTINATION "${CMAKE_INSTALL_PREFIX}"
    COMPONENT Runtime
  )
endif()
endif()

# Bundle VC++ runtime DLLs for machines without Redistributable (local deployment)
# Microsoft permits application-local deployment of these DLLs
if(WIN32)
  set(VC_RUNTIME_DLLS "vcruntime140.dll" "vcruntime140_1.dll" "msvcp140.dll")
  foreach(DLL_NAME ${VC_RUNTIME_DLLS})
    set(SYS_DLL "C:/Windows/System32/${DLL_NAME}")
    if(EXISTS "${SYS_DLL}")
      add_custom_command(TARGET ${BINARY_NAME} POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E copy_if_different "${SYS_DLL}" "$<TARGET_FILE_DIR:${BINARY_NAME}>"
        COMMENT "Copying ${DLL_NAME} for local deployment")
    else()
      message(STATUS "VC++ ${DLL_NAME} not found at ${SYS_DLL}, skipping (user may need VC++ Redistributable)")
    endif()
  endforeach()
endif()

# Run the Flutter tool portions of the build. This must not be removed.
add_dependencies(${BINARY_NAME} flutter_assemble)
