cmake_minimum_required(VERSION 3.22.1)

option(AGC_DISABLE_LOGS "Silence native Android log output" OFF)
if(AGC_DISABLE_LOGS)
  add_compile_options("-include${CMAKE_CURRENT_SOURCE_DIR}/agc_silence_log.h")
  message(STATUS "AGC: native log output disabled (AGC_DISABLE_LOGS=ON)")
endif()

# --- Optional: GStreamer Android (ndk-build libgstreamer_android.so + JNI impl) ---
if(AGC_GSTREAMER_ANDROID)
  if(NOT ANDROID_GSTREAMER_ROOT)
    message(FATAL_ERROR "AGC_GSTREAMER_ANDROID is ON but ANDROID_GSTREAMER_ROOT is empty")
  elseif(NOT EXISTS "${ANDROID_GSTREAMER_ROOT}")
    message(FATAL_ERROR "AGC_GSTREAMER_ANDROID is ON but ANDROID_GSTREAMER_ROOT does not exist: ${ANDROID_GSTREAMER_ROOT}")
  endif()
  file(TO_CMAKE_PATH "${ANDROID_GSTREAMER_ROOT}" _GST_ROOT_NORM)
  if(ANDROID_ABI STREQUAL "arm64-v8a")
    set(_GST_ARCH "arm64")
  elseif(ANDROID_ABI STREQUAL "armeabi-v7a")
    set(_GST_ARCH "armv7")
  else()
    message(FATAL_ERROR "Unsupported ANDROID_ABI for GStreamer: ${ANDROID_ABI}")
  endif()
  set(_GST_ABI "${_GST_ROOT_NORM}/${_GST_ARCH}")
  if(NOT EXISTS "${_GST_ABI}/include/gstreamer-1.0/gst/gst.h")
    message(FATAL_ERROR "Invalid GStreamer tree: missing ${_GST_ABI}/include/gstreamer-1.0/gst/gst.h")
  endif()

  set(_GST_NDK_SO "${CMAKE_CURRENT_SOURCE_DIR}/../../../gstreamer_ndk/libs/${ANDROID_ABI}/libgstreamer_android.so")
  if(NOT EXISTS "${_GST_NDK_SO}")
    message(FATAL_ERROR "Missing ${_GST_NDK_SO}. Run Gradle preBuild (buildGstreamerAndroidNdk) first.")
  endif()

  add_library(gstreamer_android SHARED IMPORTED)
  set_target_properties(gstreamer_android PROPERTIES IMPORTED_LOCATION "${_GST_NDK_SO}")

  add_library(agc_gstreamer_android SHARED
    gstreamer_android/agc_gstreamer_android_impl.cpp
    gstreamer_android/agc_gstreamer_thermal_android_impl.cpp)
  target_compile_definitions(agc_gstreamer_android PRIVATE AGC_GSTREAMER_ANDROID=1)
  target_include_directories(agc_gstreamer_android PRIVATE
    "${_GST_ABI}/include/gstreamer-1.0"
    "${_GST_ABI}/include/glib-2.0"
    "${_GST_ABI}/lib/glib-2.0/include"
  )
  target_link_libraries(agc_gstreamer_android android log EGL GLESv2 gstreamer_android)
  set_property(TARGET agc_gstreamer_android PROPERTY CXX_STANDARD 20)
else()
  add_library(agc_gstreamer_android SHARED gstreamer_android/agc_gstreamer_android_stub.cpp)
  target_link_libraries(agc_gstreamer_android android log)
  set_property(TARGET agc_gstreamer_android PROPERTY CXX_STANDARD 20)
endif()

# VideoNative library
add_library(VideoNative SHARED
        parser/H26XParser.cpp
        parser/ParseRTP.cpp
        UdpReceiver.cpp
        VideoDecoder.cpp
        VideoPlayer.cpp)

target_link_libraries(VideoNative
        android
        mediandk
        log)

set_property(TARGET VideoNative PROPERTY CXX_STANDARD 20)
target_compile_options(VideoNative PRIVATE -fno-omit-frame-pointer)

# WfbngRtl8812 library (as subdirectory)
if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/wfbng/wfb-ng/src/fec.c" AND EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/wfbng/devourer/src/WiFiDriver.cpp")
    add_subdirectory(wfbng)
else()
    message(STATUS "WfbngRtl8812 source files not found, using precompiled library from jniLibs")
endif()
