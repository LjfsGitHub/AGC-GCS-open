import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';

/// 主界面的 Apple 底图。
///
/// MapKit 没有瓦片地址。按瓦片截图会排队、裁切，看起来就是一块一块往外冒。
/// 这里放一整块 [MKMapView]，相机跟 [FlutterMap] 走；标记和手势仍在上面的 Flutter 地图里。
class AppleMapBasemap extends StatefulWidget {
  const AppleMapBasemap({
    super.key,
    required this.controller,
    required this.satellite,
    required this.child,
  });

  final MapController controller;
  final bool satellite;
  final Widget child;

  @override
  State<AppleMapBasemap> createState() => _AppleMapBasemapState();
}

class _AppleMapBasemapState extends State<AppleMapBasemap> {
  static const _viewType = 'agc_apple_map';
  static const _channel = MethodChannel('com.agc.groundcontrol/apple_map_live');

  StreamSubscription<MapEvent>? _subscription;
  bool _pushing = false;
  bool _again = false;

  @override
  void initState() {
    super.initState();
    _subscription = widget.controller.mapEventStream.listen((_) => _push());
    WidgetsBinding.instance.addPostFrameCallback((_) => _push());
  }

  @override
  void didUpdateWidget(covariant AppleMapBasemap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _subscription?.cancel();
      _subscription = widget.controller.mapEventStream.listen((_) => _push());
    }
    if (oldWidget.satellite != widget.satellite ||
        oldWidget.controller != widget.controller) {
      _push();
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _push() async {
    if (!mounted) return;
    if (_pushing) {
      _again = true;
      return;
    }
    _pushing = true;
    try {
      final bounds = widget.controller.camera.visibleBounds;
      await _channel.invokeMethod<void>('setRegion', {
        'north': bounds.north,
        'south': bounds.south,
        'west': bounds.west,
        'east': bounds.east,
        'satellite': widget.satellite,
      });
    } catch (_) {}
    _pushing = false;
    if (_again && mounted) {
      _again = false;
      _push();
    }
  }

  @override
  Widget build(BuildContext context) {
    final supported = !kIsWeb && (Platform.isMacOS || Platform.isIOS);
    return Stack(
      fit: StackFit.expand,
      children: [
        if (supported)
          IgnorePointer(
            child: Platform.isMacOS
                ? AppKitView(
                    viewType: _viewType,
                    creationParams: {'satellite': widget.satellite},
                    creationParamsCodec: const StandardMessageCodec(),
                    onPlatformViewCreated: (_) => _push(),
                  )
                : UiKitView(
                    viewType: _viewType,
                    creationParams: {'satellite': widget.satellite},
                    creationParamsCodec: const StandardMessageCodec(),
                    onPlatformViewCreated: (_) => _push(),
                  ),
          ),
        widget.child,
      ],
    );
  }
}
