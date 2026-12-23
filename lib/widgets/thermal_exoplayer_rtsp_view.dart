import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/video/rtsp_options.dart';

/// 热成像 PIP 专用 ExoPlayer 视图（独立 PlatformView / MethodChannel，不与主路争用）
class ThermalExoPlayerRtspView extends StatefulWidget {
  final String url;
  final RtspOptions options;
  final double? aspectRatio;
  final VoidCallback? onInitialized;
  final ValueChanged<String>? onError;
  final ValueChanged<Size>? onVideoSizeChanged;

  const ThermalExoPlayerRtspView({
    super.key,
    required this.url,
    required this.options,
    this.aspectRatio,
    this.onInitialized,
    this.onError,
    this.onVideoSizeChanged,
  });

  @override
  State<ThermalExoPlayerRtspView> createState() =>
      _ThermalExoPlayerRtspViewState();
}

class _ThermalExoPlayerRtspViewState extends State<ThermalExoPlayerRtspView> {
  static const MethodChannel _channel =
      MethodChannel('com.agc.groundcontrol/rtsp_exoplayer_thermal');

  int? _viewId;
  bool _readyNotified = false;

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) {
      _channel.setMethodCallHandler(_onNativeCall);
    }
  }

  Future<void> _startOnNativeView(int viewId) async {
    try {
      await _channel.invokeMethod<void>('start', {
        'viewId': viewId,
        'url': widget.url,
        'lowLatency': widget.options.lowLatency,
        'forceTcp': widget.options.forceTcp,
        'timeoutSeconds': widget.options.timeoutSeconds,
      });
    } catch (e) {
      if (mounted) {
        widget.onError?.call(e.toString());
      }
    }
  }

  Future<dynamic> _onNativeCall(MethodCall call) async {
    switch (call.method) {
      case 'onVideoSizeChanged':
        final args = call.arguments as Map<dynamic, dynamic>?;
        if (args != null && mounted) {
          final w = args['width'] as int? ?? 0;
          final h = args['height'] as int? ?? 0;
          if (w > 0 && h > 0) {
            widget.onVideoSizeChanged?.call(Size(w.toDouble(), h.toDouble()));
            setState(() {});
            _notifyReadyOnce();
          }
        }
        return null;
      case 'onStateChanged':
        final state = call.arguments as String?;
        if (state == 'ready' && mounted) {
          _notifyReadyOnce();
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
      final id = _viewId;
      if (id != null) {
        unawaited(_channel.invokeMethod<void>('stop', {'viewId': id}));
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!Platform.isAndroid) {
      return const SizedBox.shrink();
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
          key: ValueKey('thermal_native_${widget.url}'),
          viewType: 'rtsp_exoplayer_thermal',
          gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{},
          creationParams: params,
          creationParamsCodec: const StandardMessageCodec(),
          layoutDirection: TextDirection.ltr,
          onPlatformViewCreated: (id) {
            _viewId = id;
            unawaited(_startOnNativeView(id));
          },
        ),
      ),
    );
  }
}
