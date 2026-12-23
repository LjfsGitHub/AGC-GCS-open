import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../services/video/rtsp_options.dart';

/// iOS / macOS RTSP：libmpv 原生解码（AVPlayer 无法稳定播放 RTSP）。
class MediaKitRtspView extends StatefulWidget {
  const MediaKitRtspView({
    super.key,
    required this.url,
    required this.options,
    this.aspectRatio,
    this.onInitialized,
    this.onError,
    this.onVideoSizeChanged,
  });

  final String url;
  final RtspOptions options;
  final double? aspectRatio;
  final VoidCallback? onInitialized;
  final void Function(String message)? onError;
  final void Function(int width, int height)? onVideoSizeChanged;

  @override
  State<MediaKitRtspView> createState() => _MediaKitRtspViewState();
}

class _MediaKitRtspViewState extends State<MediaKitRtspView> {
  late final Player _player;
  late final VideoController _controller;
  StreamSubscription<String>? _errorSub;
  StreamSubscription<int?>? _widthSub;
  bool _initialized = false;
  static bool _mediaKitInitialized = false;

  String get _logTag =>
      Platform.isIOS ? '[iOS MPV]' : '[macOS MPV]';

  static void _ensureMediaKitOnce() {
    if (_mediaKitInitialized) return;
    MediaKit.ensureInitialized();
    _mediaKitInitialized = true;
  }

  @override
  void initState() {
    super.initState();
    _ensureMediaKitOnce();
    _player = Player(
      configuration: const PlayerConfiguration(title: 'AGC RTSP'),
    );
    _controller = VideoController(_player);
    _errorSub = _player.stream.error.listen((message) {
      if (message.isEmpty) return;
      debugPrint('❌ $_logTag $message');
      widget.onError?.call(message);
    });
    _widthSub = _player.stream.width.listen((w) {
      final h = _player.state.height;
      if (w != null && h != null && w > 0 && h > 0) {
        widget.onVideoSizeChanged?.call(w, h);
      }
    });
    unawaited(_openStream());
  }

  Future<void> _applyMpvOptions() async {
    final platform = _player.platform;
    if (platform is! NativePlayer) return;
    final native = platform as dynamic;
    if (widget.options.forceTcp) {
      await native.setProperty('rtsp-transport', 'tcp');
    }
    if (widget.options.lowLatency) {
      await native.setProperty('cache', 'no');
      await native.setProperty('untimed', 'yes');
      await native.setProperty('profile', 'low-latency');
    }
    final timeoutSec = widget.options.timeoutSeconds.clamp(3, 60);
    await native.setProperty('network-timeout', '$timeoutSec');
  }

  Future<void> _openStream() async {
    try {
      await _applyMpvOptions();
      await _player.open(Media(widget.url), play: true);
      if (!mounted || _initialized) return;
      _initialized = true;
      widget.onInitialized?.call();
    } catch (e) {
      widget.onError?.call(e.toString());
    }
  }

  @override
  void didUpdateWidget(covariant MediaKitRtspView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url ||
        oldWidget.options.forceTcp != widget.options.forceTcp ||
        oldWidget.options.lowLatency != widget.options.lowLatency) {
      _initialized = false;
      unawaited(_player.stop().then((_) => _openStream()));
    }
  }

  @override
  void dispose() {
    _errorSub?.cancel();
    _widthSub?.cancel();
    unawaited(_player.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: widget.aspectRatio ?? 16 / 9,
      child: Video(
        controller: _controller,
        controls: NoVideoControls,
        fill: Colors.black,
      ),
    );
  }
}
