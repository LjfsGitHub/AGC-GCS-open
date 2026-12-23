# Project-level configuration.
cmake_minimum_required(VERSION 3.14)

# Use Flutter-detected generator (VS 2019 or VS 2022). Do not force VS 2022
# so that machines with only VS 2019 can build without CMake cache mismatch.

project(agc_flutter LANGUAGES CXX)

# Setup NuGet path before plugins are loaded
# This ensures flutter_tts and other plugins can find NuGet.exe
get_filename_component(PROJECT_ROOT_DIR "${CMAKE_CURRENT_SOURCE_DIR}" DIRECTORY)
set(LOCAL_NUGET_PATH "${PROJECT_ROOT_DIR}/tools/nuget.exe")
if(EXISTS "${LOCAL_NUGET_PATH}")
    # Add tools directory to CMAKE_PROGRAM_PATH so find_program can locate NuGet
    get_filename_component(TOOLS_DIR "${LOCAL_NUGET_PATH}" DIRECTORY)
    list(PREPEND CMAKE_PROGRAM_PATH "${TOOLS_DIR}")
    # Also add to PATH environment variable for execute_process
    set(ENV{PATH} "${TOOLS_DIR};$ENV{PATH}")
    message(STATUS "Found local NuGet.exe at: ${LOCAL_NUGET_PATH}")
    message(STATUS "Added ${TOOLS_DIR} to CMAKE_PROGRAM_PATH for NuGet lookup")
else()
    message(WARNING "Local NuGet.exe not found at ${LOCAL_NUGET_PATH}. Plugins may fail to build.")
    message(STATUS "Please ensure NuGet.exe is available in PATH or in tools/ directory.")
endif()

# The name of the executable created for the application. Change this to change
# the on-disk name of your application.
set(BINARY_NAME "agc_flutter")

# Explicitly opt in to modern CMake behaviors to avoid warnings with recent
# versions of CMake.
cmake_policy(VERSION 3.14...3.25)

# Define build configuration option.
get_property(IS_MULTICONFIG GLOBAL PROPERTY GENERATOR_IS_MULTI_CONFIG)
if(IS_MULTICONFIG)
  set(CMAKE_CONFIGURATION_TYPES "Debug;Profile;Release"
    CACHE STRING "" FORCE)
else()
  if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
    set(CMAKE_BUILD_TYPE "Debug" CACHE
      STRING "Flutter build mode" FORCE)
    set_property(CACHE CMAKE_BUILD_TYPE PROPERTY STRINGS
      "Debug" "Profile" "Release")
  endif()
endif()
# Define settings for the Profile build mode.
set(CMAKE_EXE_LINKER_FLAGS_PROFILE "${CMAKE_EXE_LINKER_FLAGS_RELEASE}")
set(CMAKE_SHARED_LINKER_FLAGS_PROFILE "${CMAKE_SHARED_LINKER_FLAGS_RELEASE}")
set(CMAKE_C_FLAGS_PROFILE "${CMAKE_C_FLAGS_RELEASE}")
set(CMAKE_CXX_FLAGS_PROFILE "${CMAKE_CXX_FLAGS_RELEASE}")

# Suppress LNK4099 warnings (missing PDB files for third-party libraries like glfw3)
# This is harmless - third-party precompiled libraries often don't include debug symbols
set(CMAKE_EXE_LINKER_FLAGS "${CMAKE_EXE_LINKER_FLAGS} /ignore:4099")
set(CMAKE_SHARED_LINKER_FLAGS "${CMAKE_SHARED_LINKER_FLAGS} /ignore:4099")
set(CMAKE_MODULE_LINKER_FLAGS "${CMAKE_MODULE_LINKER_FLAGS} /ignore:4099")

# Use Unicode for all projects.
add_definitions(-DUNICODE -D_UNICODE)

# Fix Windows SDK header compatibility issues
# Note: We don't define WIN32_LEAN_AND_MEAN globally because some plugins
# need APIs that are excluded by it (ShellExecuteW, timeval, FILE_DEVICE_UNKNOWN, etc.)
# Instead, we define it per-target in APPLY_STANDARD_SETTINGS, but allow plugins
# to override it if needed.
add_definitions(-DNOMINMAX)
# Prevent windows.h from including winsock.h (use winsock2.h instead)
add_definitions(-D_WINSOCKAPI_)

# MSVC: /FS — 多文件并行编译时避免多个 CL 同时写同一 vc*.pdb（connectivity_plus 等插件易触发 C1041）
# /INCREMENTAL:NO — 避免链接器 IncrBuildImage 阶段 LNK1000 内部错误（geolocator_windows 等插件常见）
if(MSVC)
  add_compile_options(/FS)
  foreach(_link_flag_var
      CMAKE_EXE_LINKER_FLAGS
      CMAKE_SHARED_LINKER_FLAGS
      CMAKE_MODULE_LINKER_FLAGS)
    set(${_link_flag_var} "${${_link_flag_var}} /INCREMENTAL:NO")
  endforeach()
endif()

# Compilation settings that should be applied to most targets.
#
# Be cautious about adding new options here, as plugins use this function by
# default. In most cases, you should add new options to specific targets instead
# of modifying this function.
function(APPLY_STANDARD_SETTINGS TARGET)
  target_compile_features(${TARGET} PUBLIC cxx_std_17)
  target_compile_options(${TARGET} PRIVATE /W4 /WX /utf-8 /wd"4100" /wd"4702" /wd"4505" /wd"4005" /wd"4819")
  target_compile_options(${TARGET} PRIVATE /EHsc)
  target_compile_definitions(${TARGET} PRIVATE "_HAS_EXCEPTIONS=0")
  target_compile_definitions(${TARGET} PRIVATE "$<$<CONFIG:Debug>:_DEBUG>")
  # Ensure Windows SDK header compatibility
  # Check if this is a plugin target (plugins may need APIs excluded by WIN32_LEAN_AND_MEAN)
  string(FIND "${TARGET}" "_plugin" IS_PLUGIN)
  if(IS_PLUGIN EQUAL -1)
    # Not a plugin, apply WIN32_LEAN_AND_MEAN
    target_compile_definitions(${TARGET} PRIVATE "WIN32_LEAN_AND_MEAN")
  else()
    # Plugin target - link necessary libraries for common plugin needs
    target_link_libraries(${TARGET} PRIVATE "shell32.lib" "ws2_32.lib")
    # Special handling for flutter_libserialport plugin to ensure timeval is available
    # timeval is defined in winsock2.h on Windows
    # Force include winsock2.h for the plugin to ensure timeval is available
    # Match both the plugin target and any libserialport sub-targets
    if("${TARGET}" MATCHES "libserialport")
      # Force include winsock2.h before any other headers to ensure timeval is defined
      # /FI forces inclusion of the header file before compilation
      target_compile_options(${TARGET} PRIVATE /FI"winsock2.h")
    endif()
  endif()
  target_compile_definitions(${TARGET} PRIVATE "NOMINMAX" "_WINSOCKAPI_")
endfunction()

# Flutter library and tool build rules.
set(FLUTTER_MANAGED_DIR "${CMAKE_CURRENT_SOURCE_DIR}/flutter")
add_subdirectory(${FLUTTER_MANAGED_DIR})

# Patch plugin registrant into build dir (IDE may lock the Flutter-managed source).
set(_REG_SRC "${CMAKE_CURRENT_SOURCE_DIR}/flutter/generated_plugin_registrant.cc")
set(_REG_PATCH "${CMAKE_BINARY_DIR}/agc_patched_plugin_registrant.cc")
execute_process(
  COMMAND powershell -NoProfile -ExecutionPolicy Bypass
          -File "${PROJECT_ROOT_DIR}/tool/patch_windows_plugin_registrant.ps1"
          -SourcePath "${_REG_SRC}"
          -OutputPath "${_REG_PATCH}"
  WORKING_DIRECTORY "${PROJECT_ROOT_DIR}"
  RESULT_VARIABLE AGC_PATCH_PLUGIN_REGISTRANT_RC
)
if(NOT AGC_PATCH_PLUGIN_REGISTRANT_RC EQUAL "0")
  message(FATAL_ERROR "patch_windows_plugin_registrant.ps1 failed with code ${AGC_PATCH_PLUGIN_REGISTRANT_RC}")
endif()
set(AGC_PLUGIN_REGISTRANT_CC "${_REG_PATCH}" CACHE INTERNAL "")

# Application build; see runner/CMakeLists.txt.
add_subdirectory("wfbng")
add_subdirectory("runner")

# Generated plugin build rules, which manage building the plugins and adding
# them to the application.

# Seed media_kit Windows native lib archives from tools/ to avoid GitHub download.
set(_MEDIA_KIT_WIN_CACHE "${PROJECT_ROOT_DIR}/tools/media_kit_windows")
if(EXISTS "${_MEDIA_KIT_WIN_CACHE}")
  foreach(_mk_archive IN ITEMS
      "mpv-dev-x86_64-20230924-git-652a1dd.7z"
      "ANGLE.7z")
    set(_mk_src "${_MEDIA_KIT_WIN_CACHE}/${_mk_archive}")
    set(_mk_dst "${CMAKE_BINARY_DIR}/${_mk_archive}")
    if(EXISTS "${_mk_src}" AND NOT EXISTS "${_mk_dst}")
      file(COPY "${_mk_src}" DESTINATION "${CMAKE_BINARY_DIR}")
      message(STATUS "Seeded media_kit Windows archive: ${_mk_archive}")
    endif()
  endforeach()
endif()

include(flutter/generated_plugins.cmake)

# Post-process plugin targets to fix Windows-specific issues
# Fix timeval struct issue for flutter_libserialport plugin
# timeval is defined in winsock2.h on Windows, but the plugin code may not include it properly
if(TARGET flutter_libserialport_plugin)
  # Force include winsock2.h for the plugin target
  target_compile_options(flutter_libserialport_plugin PRIVATE /FI"winsock2.h")
endif()
# Also check for the libserialport library target (serialport)
if(TARGET serialport)
  target_compile_options(serialport PRIVATE /FI"winsock2.h")
endif()

# webview_windows plugin uses WIL headers that expect SOCKET/closesocket to exist.
# Our global `_WINSOCKAPI_` define prevents `windows.h` from pulling winsock.h,
# so force winsock2.h to be included first for this plugin.
if(TARGET webview_windows_plugin)
  target_compile_options(webview_windows_plugin PRIVATE /FI"${CMAKE_CURRENT_SOURCE_DIR}/runner/force_winsock2.h")
endif()


# === Installation ===
# Support files are copied into place next to the executable, so that it can
# run in place. This is done instead of making a separate bundle (as on Linux)
# so that building and running from within Visual Studio will work.
set(BUILD_BUNDLE_DIR "$<TARGET_FILE_DIR:${BINARY_NAME}>")
# Make the "install" step default, as it's required to run.
set(CMAKE_VS_INCLUDE_INSTALL_TO_DEFAULT_BUILD 1)
# Always install next to the exe. A cached "C:/Program Files/agc_flutter"
# prefix silently ships an incomplete Release folder to Inno Setup.
set(CMAKE_INSTALL_PREFIX "${BUILD_BUNDLE_DIR}" CACHE PATH "..." FORCE)

set(INSTALL_BUNDLE_DATA_DIR "${CMAKE_INSTALL_PREFIX}/data")
set(INSTALL_BUNDLE_LIB_DIR "${CMAKE_INSTALL_PREFIX}")

install(TARGETS ${BINARY_NAME} RUNTIME DESTINATION "${CMAKE_INSTALL_PREFIX}"
  COMPONENT Runtime)

install(FILES "${FLUTTER_ICU_DATA_FILE}" DESTINATION "${INSTALL_BUNDLE_DATA_DIR}"
  COMPONENT Runtime)

install(FILES "${FLUTTER_LIBRARY}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
  COMPONENT Runtime)

if(PLUGIN_BUNDLED_LIBRARIES)
  install(FILES "${PLUGIN_BUNDLED_LIBRARIES}"
    DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
    COMPONENT Runtime)
endif()

# Copy the native assets provided by the build.dart from all packages.
# 部分构建/调试流程不会生成该目录；缺失时跳过 install，避免 MSB3073（INSTALL 失败）
set(NATIVE_ASSETS_DIR "${PROJECT_BUILD_DIR}native_assets/windows/")
if(EXISTS "${NATIVE_ASSETS_DIR}")
  install(DIRECTORY "${NATIVE_ASSETS_DIR}"
     DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
     COMPONENT Runtime)
endif()

# Fully re-copy the assets directory on each build to avoid having stale files
# from a previous install.
set(FLUTTER_ASSET_DIR_NAME "flutter_assets")
install(CODE "
  file(REMOVE_RECURSE \"${INSTALL_BUNDLE_DATA_DIR}/${FLUTTER_ASSET_DIR_NAME}\")
  " COMPONENT Runtime)
install(DIRECTORY "${PROJECT_BUILD_DIR}/${FLUTTER_ASSET_DIR_NAME}"
  DESTINATION "${INSTALL_BUNDLE_DATA_DIR}" COMPONENT Runtime)

# Install the AOT library on non-Debug builds only.
install(FILES "${AOT_LIBRARY}" DESTINATION "${INSTALL_BUNDLE_DATA_DIR}"
  CONFIGURATIONS Profile;Release
  COMPONENT Runtime)
