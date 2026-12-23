
cmake_minimum_required(VERSION 3.22.1)

project("WfbngRtl8812")

include_directories(include)

# Add spdlog (local copy)
# If spdlog exists locally, use it; otherwise try FetchContent
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/spdlog/include/spdlog/spdlog.h")
    message(STATUS "Using local spdlog")
    include_directories(${CMAKE_CURRENT_SOURCE_DIR}/spdlog/include)
else()
    message(STATUS "spdlog not found locally, trying FetchContent...")
    include(FetchContent)
    FetchContent_Declare(
        spdlog
        GIT_REPOSITORY https://github.com/gabime/spdlog.git
        GIT_TAG v1.13.0
    )
    FetchContent_MakeAvailable(spdlog)
endif()

add_library(wfb-ng STATIC
        ${CMAKE_CURRENT_SOURCE_DIR}/wfb-ng/src/fec.c
        ${CMAKE_CURRENT_SOURCE_DIR}/wfb-ng/src/fec.h
        ${CMAKE_CURRENT_SOURCE_DIR}/wfb-ng/src/ieee80211_radiotap.h
        ${CMAKE_CURRENT_SOURCE_DIR}/wfb-ng/src/radiotap.c
        ${CMAKE_CURRENT_SOURCE_DIR}/wfb-ng/src/rx.cpp
        ${CMAKE_CURRENT_SOURCE_DIR}/wfb-ng/src/rx.hpp
        ${CMAKE_CURRENT_SOURCE_DIR}/wfb-ng/src/wifibroadcast.hpp
        ${CMAKE_CURRENT_SOURCE_DIR}/wfb-ng/src/wifibroadcast.cpp)
set_target_properties(wfb-ng PROPERTIES INTERFACE_INCLUDE_DIRECTORIES ${CMAKE_CURRENT_SOURCE_DIR}/wfb-ng)
target_include_directories(wfb-ng PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/wfb-ng)
target_compile_definitions(wfb-ng PRIVATE __WFB_RX_SHARED_LIBRARY__)

add_library(devourer STATIC
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/hal/Hal8812PhyReg.h
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/hal/Hal8812PwrSeq.c
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/hal/Hal8812PwrSeq.h
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/hal/basic_types.h
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/hal/hal8812a_fw.c
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/hal/hal8812a_fw.h
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/hal/hal_com_reg.h
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/hal/rtl8812a_hal.h
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/hal/rtl8812a_recv.h
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/hal/rtl8812a_spec.h

        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/src/EepromManager.cpp
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/src/EepromManager.h
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/src/Firmware.h
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/src/FirmwareManager.cpp
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/src/FirmwareManager.h
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/src/FrameParser.cpp
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/src/FrameParser.h
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/src/HalModule.cpp
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/src/HalModule.h
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/src/ParsedRadioPacket.cpp
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/src/RadioManagementModule.cpp
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/src/RadioManagementModule.h
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/src/Rtl8812aDevice.cpp
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/src/Rtl8812aDevice.h
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/src/RtlUsbAdapter.cpp
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/src/RtlUsbAdapter.h
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/src/SelectedChannel.h
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/src/WiFiDriver.cpp
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/src/WiFiDriver.h
        ${CMAKE_CURRENT_SOURCE_DIR}/devourer/src/registry_priv.h)
set_target_properties(devourer PROPERTIES INTERFACE_INCLUDE_DIRECTORIES ${CMAKE_CURRENT_SOURCE_DIR}/devourer)
target_include_directories(devourer PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/devourer)
target_include_directories(devourer PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/devourer/hal)
# spdlog is header-only, no need to link when using local copy
if(TARGET spdlog::spdlog_header_only)
    target_link_libraries(devourer PUBLIC spdlog::spdlog_header_only)
endif()
set_property(TARGET devourer PROPERTY CXX_STANDARD 20)

# WFB-NG RTL8812 library
# Use explicit library name to ensure it matches Java loadLibrary call
set(LIBRARY_NAME "WfbngRtl8812")
add_library(${LIBRARY_NAME} SHARED
        RxFrame.h
        RxFrame.cpp
        WfbngLink.cpp)

target_link_libraries(${LIBRARY_NAME}
        devourer
        wfb-ng
        android
        log
        ${CMAKE_CURRENT_SOURCE_DIR}/libs/${ANDROID_ABI}/libusb1.0.so
        ${CMAKE_CURRENT_SOURCE_DIR}/libs/${ANDROID_ABI}/libsodium.so
        ${CMAKE_CURRENT_SOURCE_DIR}/libs/${ANDROID_ABI}/libpcap.a )

set_property(TARGET ${LIBRARY_NAME} PROPERTY CXX_STANDARD 20)
target_compile_options(${LIBRARY_NAME} PRIVATE -fno-omit-frame-pointer)