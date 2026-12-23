import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/video/rtsp_options.dart';
import '../utils/app_text.dart';

/// ExoPlayer RTSP 视频视图（Android）
/// 使用 AndroidView 嵌入原生 ExoPlayer + RtspMediaSource
class ExoPlayerRtspView extends StatefulWidget {
  final String url;
  final RtspOptions options;
  final double? aspectRatio;
  final VoidCallback? onInitialized;
  final ValueChanged<String>? onError;
  final VoidCallback? onStreamEnded;
  final VoidCallback? onFrame;
  final ValueChanged<Size>? onVideoSizeChanged;

  const ExoPlayerRtspView({
    super.key,
    required this.url,
    required this.options,
    this.aspectRatio,
    this.onInitialized,
    this.onError,
    this.onStreamEnded,
    this.onFrame,
    this.onVideoSizeChanged,
  });

  @override
  State<ExoPlayerRtspView> createState() => _ExoPlayerRtspViewState();
}

class _ExoPlayerRtspViewState extends State<ExoPlayerRtspView> {
  static const MethodChannel _channel =
      MethodChannel('com.agc.groundcontrol/rtsp_exoplayer');

  bool _readyNotified = false;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) {
      _channel.setMethodCallHandler(_onNativeCall);
    }
  }

  Future<dynamic> _onNativeCall(MethodCall call) async {
    switch (call.method) {
      case 'onFrame':
        if (mounted) {
          widget.onFrame?.call();
        }
        return null;
      case 'onVideoSizeChanged':
        final args = call.arguments as Map<dynamic, dynamic>?;
        if (args != null && mounted) {
          final w = args['width'] as int? ?? 0;
          final h = args['height'] as int? ?? 0;
          if (w > 0 && h > 0) {
            widget.onVideoSizeChanged?.call(Size(w.toDouble(), h.toDouble()));
            setState(() {});
            _notifyReadyOnce();
            widget.onFrame?.call();
          }
        }
        return null;
      case 'onStateChanged':
        final state = call.arguments as String?;
        if (state == 'ready' && mounted) {
          _notifyReadyOnce();
        } else if (state == 'ended' && mounted) {
          widget.onStreamEnded?.call();
        }
        return null;
      case 'onError':
        final msg = call.arguments as String? ?? 'Unknown error';
        if (mounted) {
          widget.onError?.call(msg);
        }
        return null;
      default:
        return null;
    }
  }

  void _notifyReadyOnce() {
    if (_readyNotified) return;
    _readyNotified = true;
    widget.onInitialized?.call();
  }

  @override
  void dispose() {
    if (Platform.isAndroid) {
      _channel.setMethodCallHandler(null);
      unawaited(_channel.invokeMethod<void>('stop'));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!Platform.isAndroid) {
      return Center(
        child: Text(
          _t(
              zh: AppText.ui('ExoPlayer 仅支持 Android 平台'),
              en: 'ExoPlayer is only supported on Android'),
        ),
      );
    }
    final params = {
      'url': widget.url,
      'lowLatency': widget.options.lowLatency,
      'forceTcp': widget.options.forceTcp,
      'timeoutSeconds': widget.options.timeoutSeconds,
    };
    return ColoredBox(
      color: Colors.black,
      child: SizedBox.expand(
        child: AndroidView(
          key: ValueKey(
              '${widget.url}_${widget.options.forceTcp}_${widget.options.lowLatency}'),
          viewType: 'rtsp_exoplayer',
          gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{},
          creationParams: params,
          creationParamsCodec: const StandardMessageCodec(),
          layoutDirection: TextDirection.ltr,
          onPlatformViewCreated: (_) {},
        ),
      ),
    );
  }
}
