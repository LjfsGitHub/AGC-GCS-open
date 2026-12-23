// 占位实现：已从手机 APK 移除 flutter_vlc_player（libvlc.so ~120MB）。
// 仅保留类型签名，供尚未删净的桌面/遗留路径编译；Android/iOS 不应再实例化。
import 'package:flutter/widgets.dart';

enum HwAcc { auto, disabled, full, decoding }

class VlcAdvancedOptions {
  const VlcAdvancedOptions(this.options);
  final List<String> options;
  static String networkCaching(int ms) => '--network-caching=$ms';
}

class VlcSubtitleOptions {
  const VlcSubtitleOptions(this.options);
  final List<String> options;
}

class VlcHttpOptions {
  const VlcHttpOptions(this.options);
  final List<String> options;
}

class VlcRtpOptions {
  const VlcRtpOptions(this.options);
  final List<String> options;
}

class VlcVideoOptions {
  const VlcVideoOptions(this.options);
  final List<String> options;
  static String dropLateFrames(bool v) => '--drop-late-frames';
  static String skipFrames(bool v) => '--skip-frames';
}

class VlcPlayerOptions {
  const VlcPlayerOptions({
    this.advanced,
    this.subtitle,
    this.http,
    this.rtp,
    this.video,
  });
  final VlcAdvancedOptions? advanced;
  final VlcSubtitleOptions? subtitle;
  final VlcHttpOptions? http;
  final VlcRtpOptions? rtp;
  final VlcVideoOptions? video;
}

class VlcPlayerValue {
  const VlcPlayerValue({
    this.isInitialized = false,
    this.aspectRatio = 16 / 9,
    this.hasError = false,
    this.errorDescription = '',
    this.isPlaying = false,
  });
  final bool isInitialized;
  final double aspectRatio;
  final bool hasError;
  final String errorDescription;
  final bool isPlaying;
}

class VlcPlayerController {
  VlcPlayerController.network(
    String url, {
    HwAcc hwAcc = HwAcc.auto,
    VlcPlayerOptions? options,
    bool autoPlay = true,
    bool autoInitialize = true,
  });

  final ValueNotifier<VlcPlayerValue> _value =
      ValueNotifier(const VlcPlayerValue());

  VlcPlayerValue get value => _value.value;

  void addOnInitListener(VoidCallback listener) {}
  void addListener(VoidCallback listener) {}
  void removeListener(VoidCallback listener) {}

  Future<void> dispose() async {}
  Future<void> startRecording(String path) async {}
  Future<void> stopRecording() async {}
}

class VlcPlayer extends StatelessWidget {
  const VlcPlayer({
    super.key,
    required this.controller,
    this.aspectRatio = 16 / 9,
    this.placeholder,
  });

  final VlcPlayerController controller;
  final double aspectRatio;
  final Widget? placeholder;

  @override
  Widget build(BuildContext context) {
    return placeholder ?? const SizedBox.shrink();
  }
}
