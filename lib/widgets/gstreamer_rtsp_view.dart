import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/video/gstreamer_runtime_diagnostic.dart';
import '../services/video/rtsp_options.dart';
import '../utils/uvc_video_uri.dart';
import '../utils/app_text.dart';

/// Windows：RGBA 外部纹理；Android：SurfaceTexture + glimagesink（与 Windows 共用 RTSP 管线策略）。
/// 与 QGroundControl 风格 URI 对齐（见 Android NDK 实现）。
class GStreamerRtspView extends StatefulWidget {
  final String url;
  final RtspOptions options;
  final double? aspectRatio;
  final VoidCallback? onInitialized;
  final ValueChanged<String>? onError;
  final ValueChanged<Size>? onVideoSizeChanged;
  final VoidCallback? onFrame;

  const GStreamerRtspView({
    super.key,
    required this.url,
    required this.options,
    this.aspectRatio,
    this.onInitialized,
    this.onError,
    this.onVideoSizeChanged,
    this.onFrame,
  });

  @override
  State<GStreamerRtspView> createState() => _GStreamerRtspViewState();
}

class _GStreamerRtspViewState extends State<GStreamerRtspView> {
  static const MethodChannel _channel =
      MethodChannel('com.agc.groundcontrol/rtsp_gstreamer');

  int? _textureId;
  String? _error;
  bool _starting = true;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  @override
  void initState() {
    super.initState();
    if (Platform.isWindows || Platform.isAndroid) {
      _channel.setMethodCallHandler(_onNativeCall);
      _start();
    }
  }

  @override
  void didUpdateWidget(covariant GStreamerRtspView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed = oldWidget.url != widget.url ||
        oldWidget.options.lowLatency != widget.options.lowLatency ||
        oldWidget.options.forceTcp != widget.options.forceTcp ||
        oldWidget.options.timeoutSeconds != widget.options.timeoutSeconds;
    if (!changed) return;

    if (Platform.isWindows || Platform.isAndroid) {
      unawaited(_channel.invokeMethod('stop'));
      _textureId = null;
      _error = null;
      _starting = true;
      _start();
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
          }
        }
        return null;
      case 'onFrame':
        widget.onFrame?.call();
        return null;
      case 'onPipelineStopped':
        final reason = call.arguments as String? ?? 'pipeline_stopped';
        widget.onError?.call(reason);
        return null;
      default:
        return null;
    }
  }

  Future<void> _start() async {
    if (!Platform.isWindows && !Platform.isAndroid) return;
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      // usb-direct 走 libuvc，不加载 GStreamer。先问 isAvailable 会在未编入
      // ahcsrc 的 APK 上直接返回，采集卡永远开不了。
      final directUvc = UvcVideoUri.isDirectCaptureUrl(widget.url);
      var available = directUvc
          ? true
          : await _channel.invokeMethod<dynamic>('isAvailable');
      if (available != true && Platform.isWindows) {
        final repaired = await GStreamerRuntimeDiagnostic.attemptAutoRepair();
        if (repaired) {
          available = await _channel.invokeMethod<dynamic>('isAvailable');
        }
      }
      if (available != true) {
        final msg = Platform.isWindows
            ? GStreamerRuntimeDiagnostic.formatWindowsUserMessage(
                await GStreamerRuntimeDiagnostic.fetch(force: true),
              )
            : AppText.ui('当前 Android APK 未包含可用的 GStreamer 运行时。\n') +
                AppText.ui('在 android/local.properties 中设置 gstreamer.android.root 并重新构建 release APK。');
        if (mounted) {
          setState(() {
            _starting = false;
            _error = msg;
          });
        }
        widget.onError?.call(msg);
        return;
      }

      final timeoutSec = widget.options.timeoutSeconds.clamp(3, 60);
      final startDeadline = Platform.isAndroid
          ? Duration(seconds: (timeoutSec * 3 + 20).clamp(25, 120))
          : const Duration(seconds: 45);
      final result = await _channel
          .invokeMethod<Map<dynamic, dynamic>>('start', {
        'url': widget.url,
        'lowLatency': widget.options.lowLatency,
        'forceTcp': widget.options.forceTcp,
        'timeoutSeconds': widget.options.timeoutSeconds,
      })
          .timeout(
        startDeadline,
        onTimeout: () {
          throw TimeoutException(
            'GStreamer start timed out (${startDeadline.inSeconds}s)',
          );
        },
      );
      if (result == null) {
        final msg = AppText.ui('start 返回空');
        if (mounted) {
          setState(() {
            _starting = false;
            final _error = msg;
          });
        }
        widget.onError?.call(msg);
        return;
      }
      final tid = result['textureId'];
      final id = tid is int ? tid : (tid is num ? tid.toInt() : null);
      if (!mounted) return;
      if (id == null || id < 0) {
        final msg = AppText.ui('未获得有效的 textureId');
        setState(() {
          _starting = false;
          final _error = msg;
        });
        widget.onError?.call(msg);
        return;
      }
      setState(() {
        _textureId = id;
        _starting = false;
        _error = null;
      });
      widget.onInitialized?.call();
    } on PlatformException catch (e) {
      final msg = e.message ?? e.code;
      if (mounted) {
        setState(() {
          _starting = false;
          _error = msg;
        });
      }
      widget.onError?.call(msg);
    } catch (e) {
      final msg = e.toString();
      if (Platform.isAndroid) {
        try {
          await _channel.invokeMethod<void>('stop');
        } catch (_) {}
      }
      if (mounted) {
        setState(() {
          _starting = false;
          _error = msg;
        });
      }
      widget.onError?.call(msg);
    }
  }

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    if (Platform.isWindows || Platform.isAndroid) {
      unawaited(_channel.invokeMethod('stop'));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!Platform.isWindows && !Platform.isAndroid) {
      return Center(
        child: Text(_t(
            zh: AppText.ui('GStreamer 视图仅支持 Windows / Android'),
            en: 'GStreamer view is only supported on Windows / Android')),
      );
    }
    if (_error != null) {
      return Container(
        color: const Color(0xFF1a1a1a),
        padding: const EdgeInsets.all(16),
        child: Center(
          child: Text(
            _error!,
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey[400], fontSize: 13),
          ),
        ),
      );
    }
    if (_starting || _textureId == null) {
      return Container(
        color: const Color(0xFF1a1a1a),
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    return ColoredBox(
      color: Colors.black,
      child: SizedBox.expand(
        child: Texture(
          textureId: _textureId!,
          filterQuality: FilterQuality.none,
        ),
      ),
    );
  }
}
