LOCAL_PATH := $(call my-dir)

include $(CLEAR_VARS)
LOCAL_MODULE           := agc_gst_ndk_shim
LOCAL_SRC_FILES        := dummy.c
LOCAL_SHARED_LIBRARIES := gstreamer_android
LOCAL_LDLIBS           := -llog
include $(BUILD_SHARED_LIBRARY)

ifndef GSTREAMER_ROOT_ANDROID
$(error GSTREAMER_ROOT_ANDROID is not defined)
endif

GSTREAMER_ROOT            := $(GSTREAMER_ROOT_ANDROID)
GSTREAMER_NDK_BUILD_PATH  := $(GSTREAMER_ROOT)/share/gst-android/ndk-build/
# 不打 fontconfig/ssl assets，避免 GStreamer.java 在 init 时复制 assets 失败
GSTREAMER_INCLUDE_FONTS := no
GSTREAMER_INCLUDE_CA_CERTIFICATES := no
# RTSP + USB/UVC 低延迟管线所需插件（与 Windows rtspsrc / dshow 栈对齐的子集）
# Android USB 视频：官方 universal 无 video4linux2，使用 androidmedia 的 ahcsrc（非 v4l2src）
GSTREAMER_PLUGINS         := coreelements tcp rtsp rtp rtpmanager udp soup \
    opengl opensles playback typefindfunctions androidmedia \
    videoconvertscale audioconvert audioresample videoparsersbad mpegtsdemux libav
G_IO_MODULES              :=
GSTREAMER_EXTRA_DEPS      := gstreamer-video-1.0 gstreamer-rtsp-1.0

include $(GSTREAMER_NDK_BUILD_PATH)/gstreamer-1.0.mk
