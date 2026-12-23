import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/video/rtsp_options.dart';
import '../utils/apple_native_video_platform.dart';

/// iOS / macOS AVFoundation 低延迟 RTSP 视图（PlatformView）。
class IosNativeRtspView extends StatelessWidget {
  const IosNativeRtspView({
    super.key,
    required this.url,
    required this.options,
    this.aspectRatio,
    this.onInitialized,
    this.onError,
  });

  final String url;
  final RtspOptions options;
  final double? aspectRatio;
  final VoidCallback? onInitialized;
  final void Function(String message)? onError;

  @override
  Widget build(BuildContext context) {
    if (!AppleNativeVideoPlatform.isSupported) {
      return Center(
        child: Text(
          Platform.isMacOS
              ? 'Apple native video supports iOS and macOS only.'
              : 'Apple native video supports iOS and macOS only.',
        ),
      );
    }

    final params = {
      'url': url,
      'lowLatency': options.lowLatency,
      'forceTcp': options.forceTcp,
      'timeoutSeconds': options.timeoutSeconds,
    };

    return AspectRatio(
      aspectRatio: aspectRatio ?? 16 / 9,
      child: Platform.isMacOS
          ? AppKitView(
              viewType: AppleNativeVideoPlatform.platformViewType,
              creationParams: params,
              creationParamsCodec: const StandardMessageCodec(),
              onPlatformViewCreated: (_) => onInitialized?.call(),
            )
          : UiKitView(
              viewType: AppleNativeVideoPlatform.platformViewType,
              creationParams: params,
              creationParamsCodec: const StandardMessageCodec(),
              onPlatformViewCreated: (_) => onInitialized?.call(),
            ),
    );
  }
}
