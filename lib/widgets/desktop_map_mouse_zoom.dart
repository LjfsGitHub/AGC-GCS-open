import 'dart:math' show Point;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// iMac / Magic Mouse 的滚轮在 macOS 上是触控板式滑动，不是滚轮事件。
/// flutter_map 只把滚轮事件当成缩放，这种滑动不会放大缩小。
/// 双指捏合仍交给地图原有手势。
class DesktopMapMouseZoom extends StatefulWidget {
  const DesktopMapMouseZoom({
    super.key,
    required this.controller,
    required this.child,
    this.enabled = true,
  });

  final MapController controller;
  final Widget child;
  final bool enabled;

  @override
  State<DesktopMapMouseZoom> createState() => _DesktopMapMouseZoomState();
}

class _DesktopMapMouseZoomState extends State<DesktopMapMouseZoom> {
  static const double _zoomPerPixel = 0.01;

  LatLng? _startCenter;
  double? _startZoom;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerPanZoomStart: widget.enabled ? _onStart : null,
      onPointerPanZoomUpdate: widget.enabled ? _onUpdate : null,
      onPointerPanZoomEnd: widget.enabled ? _onEnd : null,
      child: widget.child,
    );
  }

  void _onStart(PointerPanZoomStartEvent event) {
    try {
      final camera = widget.controller.camera;
      _startCenter = camera.center;
      _startZoom = camera.zoom;
    } catch (_) {
      _startCenter = null;
      _startZoom = null;
    }
  }

  void _onUpdate(PointerPanZoomUpdateEvent event) {
    final startCenter = _startCenter;
    final startZoom = _startZoom;
    if (startCenter == null || startZoom == null) return;
    // 捏合缩放留给地图自己处理。
    if ((event.scale - 1).abs() > 0.02) return;
    if (event.pan.dy == 0 && event.panDelta.dy == 0) return;
    try {
      final controller = widget.controller;
      // 地图内部可能已把这次滑动当成拖动，先回到手势开始时的位置再按滚轮缩放。
      controller.move(startCenter, startZoom);
      final camera = controller.camera;
      final newZoom = camera.clampZoom(startZoom - event.pan.dy * _zoomPerPixel);
      final newCenter = camera.focusedZoomCenter(
        Point<double>(event.localPosition.dx, event.localPosition.dy),
        newZoom,
      );
      controller.move(newCenter, newZoom);
    } catch (_) {}
  }

  void _onEnd(PointerPanZoomEndEvent event) {
    _startCenter = null;
    _startZoom = null;
  }
}
