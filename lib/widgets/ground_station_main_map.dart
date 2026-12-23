import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../utils/map_tile_interaction_policy.dart';

/// 主界面底层 [FlutterMap]：瓦片与 overlay 同图分层；overlay 外包 [RepaintBoundary]，
/// 减轻 Windows 上 overlay 刷新导致瓦片漏绘，且避免双 Map 共用 [MapController] 时
/// 缩放后瓦片与标记错位（flutter_map 6 仅最后一个 Map 会绑定 controller）。
class GroundStationMainMap extends StatefulWidget {
  const GroundStationMainMap({
    super.key,
    required this.mapController,
    required this.mapOptions,
    required this.tileLayersKey,
    required this.tileLayers,
    required this.overlayListenable,
    required this.overlayBuilder,
  });

  final MapController mapController;
  final MapOptions mapOptions;
  final String tileLayersKey;
  final List<Widget> tileLayers;
  final Listenable overlayListenable;
  final Widget Function(BuildContext context) overlayBuilder;

  /// 用户正在拖拽/缩放时为 true。此期间禁止用 [move] 踢相机，否则会把拖拽抵消掉。
  static bool get userGestureActive =>
      MapTileInteractionPolicy.userGestureActive;

  static set userGestureActive(bool value) {
    MapTileInteractionPolicy.setUserGestureActive(value);
  }

  static int _bootstrapGeneration = 0;

  static void refreshMapTiles(MapController controller) {
    if (userGestureActive) return;
    try {
      final camera = controller.camera;
      controller.move(camera.center, camera.zoom);
    } catch (_) {}
  }

  /// 桌面端首帧瓦片漏绘时轻推一次相机。多次延迟 [move] 会在用户拖地图时把相机拽回去。
  static void bootstrapMapTiles(MapController controller) {
    final generation = ++_bootstrapGeneration;
    refreshMapTiles(controller);
    if (kIsWeb) return;
    try {
      if (Platform.isAndroid || Platform.isIOS) return;
    } catch (_) {
      return;
    }
    Future<void>.delayed(const Duration(milliseconds: 180), () {
      if (generation != _bootstrapGeneration || userGestureActive) return;
      refreshMapTiles(controller);
    });
  }

  @Deprecated('Use refreshMapTiles')
  static void refreshDesktopMapTiles(MapController controller) =>
      refreshMapTiles(controller);

  @Deprecated('Use bootstrapMapTiles')
  static void bootstrapDesktopMapTiles(MapController controller) =>
      bootstrapMapTiles(controller);

  @override
  State<GroundStationMainMap> createState() => _GroundStationMainMapState();
}

class _GroundStationMainMapState extends State<GroundStationMainMap> {
  bool _mapMounted = false;
  int _deferFrames = 0;

  @override
  void initState() {
    super.initState();
    _scheduleDeferredMount();
  }

  void _scheduleDeferredMount() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _deferFrames++;
      if (_deferFrames < 2) {
        _scheduleDeferredMount();
        return;
      }
      setState(() => _mapMounted = true);
      GroundStationMainMap.bootstrapMapTiles(widget.mapController);
    });
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant GroundStationMainMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final layersChanged = oldWidget.tileLayersKey != widget.tileLayersKey;
    if (layersChanged && _mapMounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        GroundStationMainMap.bootstrapMapTiles(widget.mapController);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_mapMounted) {
      return const ColoredBox(
        color: Color(0xFF243040),
        child: Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    final mapKey = ValueKey('gs_map_${widget.tileLayersKey}');

    return FlutterMap(
      key: mapKey,
      mapController: widget.mapController,
      options: widget.mapOptions,
      children: [
        ...widget.tileLayers.map(
          (layer) => RepaintBoundary(child: layer),
        ),
        RepaintBoundary(
          child: ListenableBuilder(
            listenable: widget.overlayListenable,
            builder: (context, _) => widget.overlayBuilder(context),
          ),
        ),
      ],
    );
  }
}
