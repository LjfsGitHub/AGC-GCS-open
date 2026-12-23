import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/video/gstreamer_runtime_diagnostic.dart';
import '../services/video/rtsp_options.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 热成像 PIP：独立 GStreamer pipeline / 纹理（与主路 `rtsp_gstreamer` 分离）。
/// Windows 与 Android 共用 channel `rtsp_gstreamer_thermal`。
class ThermalGStreamerRtspView extends StatefulWidget {
  final String url;
  final RtspOptions options;
  final double? aspectRatio;
  final VoidCallback? onInitialized;
  final ValueChanged<String>? onError;
  final ValueChanged<Size>? onVideoSizeChanged;

  const ThermalGStreamerRtspView({
    super.key,
    required this.url,
    required this.options,
    this.aspectRatio,
    this.onInitialized,
    this.onError,
    this.onVideoSizeChanged,
  });

  @override
  State<ThermalGStreamerRtspView> createState() =>
      _ThermalGStreamerRtspViewState();
}

class _ThermalGStreamerRtspViewState extends State<ThermalGStreamerRtspView> {
  static const MethodChannel _channel =
      MethodChannel('com.agc.groundcontrol/rtsp_gstreamer_thermal');

  int? _textureId;
  String? _error;
  bool _starting = true;

  bool get _supportedNative =>
      Platform.isWindows || Platform.isAndroid;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  @override
  void initState() {
    super.initState();
    if (_supportedNative) {
      _channel.setMethodCallHandler(_onNativeCall);
      _start();
    }
  }

  @override
  void didUpdateWidget(covariant ThermalGStreamerRtspView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_supportedNative) return;
    final changed = oldWidget.url != widget.url ||
        oldWidget.options.lowLatency != widget.options.lowLatency ||
        oldWidget.options.forceTcp != widget.options.forceTcp ||
        oldWidget.options.timeoutSeconds != widget.options.timeoutSeconds;
    if (!changed) return;
    unawaited(_channel.invokeMethod('stop'));
    _textureId = null;
    _error = null;
    _starting = true;
    _start();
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
        if (mounted) setState(() {});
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
    if (!_supportedNative) return;
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      var available = await _channel.invokeMethod<dynamic>('isAvailable');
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
            : _t(
                zh: AppText.ui('热成像 GStreamer 不可用（APK 未编入或运行时未就绪）'),
                en: 'Thermal GStreamer unavailable (not compiled or runtime not ready)',
              );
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
      }).timeout(
        startDeadline,
        onTimeout: () {
          throw TimeoutException(
            'Thermal GStreamer start timed out (${startDeadline.inSeconds}s)',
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
    if (_supportedNative) {
      unawaited(_channel.invokeMethod('stop'));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_supportedNative) {
      return Center(
        child: Text(_t(
          zh: AppText.ui('热成像 GStreamer 仅支持 Windows / Android'),
          en: 'Thermal GStreamer view is Windows / Android only',
        )),
      );
    }
    if (_error != null) {
      return Container(
        color: const Color(0xFF1a1a1a),
        padding: const EdgeInsets.all(8),
        child: Center(
          child: Text(
            _error!,
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey[400], fontSize: AgcType.micro),
          ),
        ),
      );
    }
    if (_starting || _textureId == null) {
      return Container(
        color: const Color(0xFF1a1a1a),
        child: Center(
          child: Text(
            _t(zh: '热成像加载中...', en: 'Thermal loading...'),
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
        ),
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
