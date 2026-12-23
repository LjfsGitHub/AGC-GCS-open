cmake_minimum_required(VERSION 3.14)

set(AGC_WFBNG_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../../android/app/src/main/cpp/wfbng")

if(NOT EXISTS "${AGC_WFBNG_ROOT}/wfb-ng/src/rx.cpp")
  message(STATUS "OpenIPC WFB-NG sources not found at ${AGC_WFBNG_ROOT}; skipping native stack.")
  return()
endif()

set(AGC_LIBSODIUM_TARGET "")

find_library(AGC_LIBSODIUM_LIB
  NAMES sodium libsodium
  PATHS
    "C:/vcpkg/installed/x64-windows/lib"
    "C:/vcpkg/installed/x64-windows-static/lib"
    "${CMAKE_SOURCE_DIR}/third_party/libsodium/lib"
    "${CMAKE_SOURCE_DIR}/../third_party/libsodium/lib"
)

if(AGC_LIBSODIUM_LIB)
  message(STATUS "Using system/vcpkg libsodium: ${AGC_LIBSODIUM_LIB}")
else()
  set(AGC_LIBSODIUM_CMAKE_DIR
    "${CMAKE_SOURCE_DIR}/../third_party/libsodium-cmake-cfebfd3da486d5a86c644c8b47067e5411c7599c")
  message(STATUS "libsodium not found locally; using vendored libsodium-cmake...")
  include(FetchContent)
  set(SODIUM_DISABLE_TESTS ON CACHE BOOL "" FORCE)
  if(EXISTS "${AGC_LIBSODIUM_CMAKE_DIR}/CMakeLists.txt")
    FetchContent_Declare(
      Sodium
      SOURCE_DIR "${AGC_LIBSODIUM_CMAKE_DIR}"
    )
  else()
    FetchContent_Declare(
      Sodium
      GIT_REPOSITORY https://github.com/robinlinden/libsodium-cmake.git
      GIT_TAG cfebfd3da486d5a86c644c8b47067e5411c7599c
    )
  endif()
  FetchContent_MakeAvailable(Sodium)
  if(TARGET sodium)
    set(AGC_LIBSODIUM_TARGET sodium)
    message(STATUS "Fetched libsodium CMake target: sodium")
  else()
    message(STATUS "libsodium FetchContent failed; Windows OpenIPC WFB-NG disabled.")
    return()
  endif()
endif()

add_library(agc_wfb_ng STATIC
  "${AGC_WFBNG_ROOT}/wfb-ng/src/fec.c"
  "${AGC_WFBNG_ROOT}/wfb-ng/src/rx.cpp"
  "${AGC_WFBNG_ROOT}/wfb-ng/src/wifibroadcast.cpp"
  "${AGC_WFBNG_ROOT}/devourer/hal/Hal8812PwrSeq.c"
  "${AGC_WFBNG_ROOT}/devourer/hal/hal8812a_fw.c"
  "${AGC_WFBNG_ROOT}/devourer/src/EepromManager.cpp"
  "${AGC_WFBNG_ROOT}/devourer/src/FirmwareManager.cpp"
  "${AGC_WFBNG_ROOT}/devourer/src/FrameParser.cpp"
  "${AGC_WFBNG_ROOT}/devourer/src/HalModule.cpp"
  "${AGC_WFBNG_ROOT}/devourer/src/RadioManagementModule.cpp"
  "${AGC_WFBNG_ROOT}/devourer/src/Rtl8812aDevice.cpp"
  "${AGC_WFBNG_ROOT}/devourer/src/RtlUsbAdapter.cpp"
  "${AGC_WFBNG_ROOT}/devourer/src/WiFiDriver.cpp"
  "${CMAKE_CURRENT_SOURCE_DIR}/WfbngLinkWin.cpp"
)

target_compile_definitions(agc_wfb_ng PRIVATE
  WFBNG_WINDOWS=1
  __WFB_RX_SHARED_LIBRARY__
  SODIUM_STATIC=1
  _CRT_SECURE_NO_WARNINGS
)

target_include_directories(agc_wfb_ng PUBLIC
  "${CMAKE_CURRENT_SOURCE_DIR}"
  "${AGC_WFBNG_ROOT}/include"
  "${AGC_WFBNG_ROOT}/spdlog/include"
  "${AGC_WFBNG_ROOT}"
  "${AGC_WFBNG_ROOT}/wfb-ng"
  "${AGC_WFBNG_ROOT}/wfb-ng/src"
  "${AGC_WFBNG_ROOT}/devourer"
  "${AGC_WFBNG_ROOT}/devourer/hal"
  "${AGC_WFBNG_ROOT}/devourer/src")

set_property(TARGET agc_wfb_ng PROPERTY CXX_STANDARD 20)
target_compile_options(agc_wfb_ng PRIVATE /utf-8)
set_source_files_properties(
  "${AGC_WFBNG_ROOT}/devourer/hal/Hal8812PwrSeq.c"
  "${AGC_WFBNG_ROOT}/devourer/hal/hal8812a_fw.c"
  PROPERTIES LANGUAGE C)

if(AGC_LIBSODIUM_TARGET)
  target_link_libraries(agc_wfb_ng PUBLIC ${AGC_LIBSODIUM_TARGET})
else()
  target_link_libraries(agc_wfb_ng PUBLIC ${AGC_LIBSODIUM_LIB})
endif()
target_link_libraries(agc_wfb_ng PUBLIC ws2_32)

# libusb for RTL8812AU (reuse runner search paths)
find_path(AGC_WFBNG_LIBUSB_INCLUDE libusb-1.0/libusb.h
  PATHS
    ${CMAKE_SOURCE_DIR}/third_party/libusb/include
    ${CMAKE_SOURCE_DIR}/../third_party/libusb/include
    "C:/vcpkg/installed/x64-windows/include"
)
find_library(AGC_WFBNG_LIBUSB_LIB
  NAMES usb-1.0 libusb-1.0
  PATHS
    ${CMAKE_SOURCE_DIR}/third_party/libusb/lib
    ${CMAKE_SOURCE_DIR}/../third_party/libusb/lib
    "C:/vcpkg/installed/x64-windows/lib"
)
if(AGC_WFBNG_LIBUSB_INCLUDE AND AGC_WFBNG_LIBUSB_LIB)
  target_include_directories(agc_wfb_ng PRIVATE ${AGC_WFBNG_LIBUSB_INCLUDE})
  target_link_libraries(agc_wfb_ng PUBLIC ${AGC_WFBNG_LIBUSB_LIB})
else()
  message(WARNING "libusb not found for agc_wfb_ng; OpenIPC WFB-NG may fail to link.")
endif()

if(TARGET agc_wfb_ng)
  set(AGC_HAVE_OPENIPC_WFB ON PARENT_SCOPE)
  set(AGC_WFBNG_TARGET agc_wfb_ng PARENT_SCOPE)
endif()
