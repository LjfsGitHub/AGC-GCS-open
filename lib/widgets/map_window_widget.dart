import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 地图窗口状态
enum MapWindowState {
  normal, // 正常显示
  minimized, // Minimize
  fullscreen, // 全屏
}

/// 地图窗口组件
class MapWindowWidget extends StatefulWidget {
  final MapController mapController;
  final List<Widget> mapLayers;
  final List<Polyline>? polylines;
  final List<Marker>? markers;
  /// 飞机位置标记，绘制在 [mapOverlay] 之上以免被航点遮挡
  final List<Marker>? aircraftMarkers;
  final MapOptions mapOptions;
  final ValueChanged<bool>? onFullscreenChanged; // 全屏状态变化回调
  final ValueChanged<bool>? onMinimizedChanged; // Minimize状态变化回调
  final MapWindowState? initialState; // 初始窗口状态
  /// 视频全屏时地图为小窗：与主视频窗口交换全屏布局
  final VoidCallback? onSwapWithVideo;
  /// 航点/HOME/航线等任务规划图层（与主地图 [FlutterMap] 一致，置于最上层以便点击）
  final Widget? mapOverlay;
  /// 任务规划航点拖动/航线中点插入：与主地图外包 [Listener] 一致
  final void Function(PointerDownEvent)? onPointerDown;
  final void Function(PointerMoveEvent)? onPointerMove;
  final void Function(PointerUpEvent)? onPointerUp;
  final void Function(PointerHoverEvent)? onPointerHover;

  const MapWindowWidget({
    super.key,
    required this.mapController,
    required this.mapLayers,
    this.polylines,
    this.markers,
    this.aircraftMarkers,
    required this.mapOptions,
    this.onFullscreenChanged,
    this.onMinimizedChanged,
    this.initialState,
    this.onSwapWithVideo,
    this.mapOverlay,
    this.onPointerDown,
    this.onPointerMove,
    this.onPointerUp,
    this.onPointerHover,
  });

  @override
  State<MapWindowWidget> createState() => _MapWindowWidgetState();
}

class _MapWindowWidgetState extends State<MapWindowWidget> {
  late MapWindowState _windowState;
  bool _mapContentMounted = false;
  int _deferMapMountFrames = 0;

  @override
  void initState() {
    super.initState();
    // 使用传入的初始状态，如果没有则默认为全屏
    _windowState = widget.initialState ?? MapWindowState.fullscreen;
    if (_windowState != MapWindowState.minimized) {
      _scheduleDeferredMapMount();
    }
  }

  void _scheduleDeferredMapMount() {
    _mapContentMounted = false;
    _deferMapMountFrames = 0;
    WidgetsBinding.instance.addPostFrameCallback(_onDeferredMapMountFrame);
  }

  void _onDeferredMapMountFrame(Duration _) {
    if (!mounted || _windowState == MapWindowState.minimized) return;
    _deferMapMountFrames++;
    if (_deferMapMountFrames < 2) {
      WidgetsBinding.instance.addPostFrameCallback(_onDeferredMapMountFrame);
      return;
    }
    setState(() => _mapContentMounted = true);
  }

  // 窗口位置和大小
  Offset _position =
      const Offset(8, 8); // 左下角位置，x=距离左边8px，y=距离底部8px（与视频窗口相同位置，但会显示在上层）
  Size _size = const Size(200, 150); // 默认大小（缩小一半：400x300 -> 200x150）
  final Size _minSize = const Size(200, 150); // 最小大小

  Size _maxSizeForScreen(Size screenSize) =>
      Size(screenSize.width * 0.9, screenSize.height * 0.9);

  // 拖动相关
  bool _isDragging = false;
  Offset _dragStartPosition = Offset.zero;
  Offset _dragStartOffset = Offset.zero;

  // 缩放相关（等比例缩放）
  bool _isResizing = false;
  bool _isProportionalResizing = false; // 是否等比例缩放
  Offset _resizeStartPosition = Offset.zero;
  Size _resizeStartSize = Size.zero;
  String _resizeEdge = ''; // 'nw', 'ne', 'sw', 'se', 'n', 's', 'e', 'w'

  List<Widget> _buildFlutterMapChildren() {
    return [
      ...widget.mapLayers,
      if (widget.polylines != null && widget.polylines!.isNotEmpty)
        PolylineLayer(
          polylines: widget.polylines!,
        ),
      if (widget.markers != null && widget.markers!.isNotEmpty)
        MarkerLayer(
          markers: widget.markers!,
        ),
      // 任务航点/HOME 置于返航点等标记之上，便于点击航点
      if (widget.mapOverlay != null) widget.mapOverlay!,
      if (widget.aircraftMarkers != null && widget.aircraftMarkers!.isNotEmpty)
        MarkerLayer(
          markers: widget.aircraftMarkers!,
        ),
    ];
  }

  Widget _wrapMissionPointerListener(Widget child) {
    if (widget.onPointerDown == null &&
        widget.onPointerMove == null &&
        widget.onPointerUp == null &&
        widget.onPointerHover == null) {
      return child;
    }
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: widget.onPointerDown,
      onPointerMove: widget.onPointerMove,
      onPointerUp: widget.onPointerUp,
      onPointerHover: widget.onPointerHover,
      child: child,
    );
  }

  Widget _buildFlutterMap() {
    final map = FlutterMap(
      mapController: widget.mapController,
      options: widget.mapOptions,
      children: _buildFlutterMapChildren(),
    );
    return _wrapMissionPointerListener(map);
  }

  Widget _buildMapSurface() {
    if (!_mapContentMounted) {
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
    return _buildFlutterMap();
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;

    if (_windowState == MapWindowState.minimized) {
      // Minimize状态：显示贴边按钮
      return Positioned(
        left: 20,
        bottom: 20,
        child: GestureDetector(
          onTap: () {
            setState(() {
              _windowState = MapWindowState.normal;
            });
            _scheduleDeferredMapMount();
            widget.onMinimizedChanged?.call(false);
          },
          child: Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: Colors.green.withOpacity(0.8),
              borderRadius: BorderRadius.circular(AgcRadius.sm),
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: const Icon(
              Icons.map,
              color: Colors.white,
              size: 32,
            ),
          ),
        ),
      );
    }

    if (_windowState == MapWindowState.fullscreen) {
      return Positioned.fill(
        child: Container(
          color: Colors.black,
          child: Stack(
            children: [
              Positioned.fill(
                child: _buildMapSurface(),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Container(
                  height: 50,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withOpacity(0.7),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.minimize,
                            color: Colors.white, size: 20),
                        onPressed: () {
                          setState(() {
                            _windowState = MapWindowState.minimized;
                            _mapContentMounted = false;
                          });
                          widget.onMinimizedChanged?.call(true);
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.fullscreen_exit,
                            color: Colors.white, size: 20),
                        onPressed: () {
                          setState(() {
                            _windowState = MapWindowState.normal;
                          });
                          widget.onFullscreenChanged?.call(false);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // 正常状态：显示可拖动和缩放的窗口
    // 使用底部距离（_position.dy表示距离底部的像素数）
    final maxSize = _maxSizeForScreen(screenSize);
    return Positioned(
      left: _position.dx,
      bottom: _position.dy,
      child: Container(
        width: _size.width,
        height: _size.height,
        decoration: BoxDecoration(
          color: Colors.black,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.5),
              blurRadius: 10,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Stack(
          children: [
            // 地图内容（边缘仍可拖拽缩放）
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.deferToChild,
                onPointerDown: (event) {
                  if (event.localPosition.dy < 50) return;
                  if (!_isProportionalResizing) {
                    _checkResizeEdge(event.localPosition);
                    if (_isResizing) {
                      _resizeStartPosition = event.position;
                      _resizeStartSize = _size;
                    }
                  }
                },
                onPointerMove: (event) {
                  if (_isResizing && !_isProportionalResizing) {
                    final delta = event.position - _resizeStartPosition;
                    _updateResize(delta, maxSize);
                  }
                },
                onPointerUp: (_) {
                  _isResizing = false;
                  _isProportionalResizing = false;
                },
                onPointerCancel: (_) {
                  _isResizing = false;
                  _isProportionalResizing = false;
                },
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: _buildMapSurface(),
                ),
              ),
            ),

            // 顶部控制栏
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                height: 50,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withOpacity(0.7),
                      Colors.transparent,
                    ],
                  ),
                ),
                child: Row(
                  children: [
                    if (widget.onSwapWithVideo != null)
                      IconButton(
                        icon: const Icon(Icons.swap_horiz,
                            color: Colors.white, size: 20),
                        tooltip: AppText.tr('与视频切换', 'Switch with video'),
                        onPressed: widget.onSwapWithVideo,
                      ),
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onPanStart: (details) {
                          _isDragging = true;
                          _dragStartPosition = details.globalPosition;
                          _dragStartOffset = _position;
                        },
                        onPanUpdate: (details) {
                          if (!_isDragging) return;
                          final delta =
                              details.globalPosition - _dragStartPosition;
                          setState(() {
                            final newX = (_dragStartOffset.dx + delta.dx)
                                .clamp(0.0, screenSize.width - _size.width);
                            final newY = (_dragStartOffset.dy - delta.dy)
                                .clamp(0.0, screenSize.height - _size.height);
                            _position = Offset(newX, newY);
                          });
                        },
                        onPanEnd: (_) => _isDragging = false,
                        onPanCancel: () => _isDragging = false,
                        child: Tooltip(
                          message: AppText.tr('拖动地图小窗', 'Drag the mini map'),
                          child: Center(
                            child: Icon(
                              Icons.drag_indicator,
                              color: Colors.white70,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.minimize,
                          color: Colors.white, size: 20),
                      onPressed: () {
                        setState(() {
                          _windowState = MapWindowState.minimized;
                          _mapContentMounted = false;
                        });
                        widget.onMinimizedChanged?.call(true);
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.fullscreen,
                          color: Colors.white, size: 20),
                      onPressed: () {
                        setState(() {
                          _windowState = MapWindowState.fullscreen;
                        });
                        widget.onFullscreenChanged?.call(true);
                      },
                    ),
                  ],
                ),
              ),
            ),

            // 右下角等比例缩放
            Positioned(
              right: 0,
              bottom: 0,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: (details) {
                  _isProportionalResizing = true;
                  _resizeStartPosition = details.globalPosition;
                  _resizeStartSize = _size;
                },
                onPanUpdate: (details) {
                  if (!_isProportionalResizing) return;
                  final delta = details.globalPosition - _resizeStartPosition;
                  final avgDelta = (delta.dx - delta.dy) / 2;
                  final scale = 1.0 + avgDelta / 100.0;
                  setState(() {
                    final newWidth = (_resizeStartSize.width * scale)
                        .clamp(_minSize.width, maxSize.width);
                    final newHeight = (_resizeStartSize.height * scale)
                        .clamp(_minSize.height, maxSize.height);
                    _size = Size(newWidth, newHeight);
                  });
                },
                onPanEnd: (_) => _isProportionalResizing = false,
                onPanCancel: () => _isProportionalResizing = false,
                child: Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.aspect_ratio,
                    color: Colors.white70,
                    size: 20,
                  ),
                ),
              ),
            ),

            if (_isResizing && !_isProportionalResizing)
              ..._buildResizeEdges(),
          ],
        ),
      ),
    );
  }

  /// 检查是否点击在缩放边缘
  void _checkResizeEdge(Offset localPosition) {
    const edgeSize = 10.0;
    final width = _size.width;
    final height = _size.height;

    final isNearLeft = localPosition.dx < edgeSize;
    final isNearRight = localPosition.dx > width - edgeSize;
    final isNearTop = localPosition.dy < edgeSize;
    final isNearBottom = localPosition.dy > height - edgeSize;

    if (isNearTop && isNearLeft) {
      _resizeEdge = 'nw';
      _isResizing = true;
    } else if (isNearTop && isNearRight) {
      _resizeEdge = 'ne';
      _isResizing = true;
    } else if (isNearBottom && isNearLeft) {
      _resizeEdge = 'sw';
      _isResizing = true;
    } else if (isNearBottom && isNearRight) {
      _resizeEdge = 'se';
      _isResizing = true;
    } else if (isNearTop) {
      _resizeEdge = 'n';
      _isResizing = true;
    } else if (isNearBottom) {
      _resizeEdge = 's';
      _isResizing = true;
    } else if (isNearLeft) {
      _resizeEdge = 'w';
      _isResizing = true;
    } else if (isNearRight) {
      _resizeEdge = 'e';
      _isResizing = true;
    }
  }

  /// 更新缩放
  void _updateResize(Offset delta, Size maxSize) {
    final screenSize = MediaQuery.of(context).size;
    setState(() {
      double newWidth = _resizeStartSize.width;
      double newHeight = _resizeStartSize.height;
      double newX = _position.dx;
      double newY = _position.dy;

      switch (_resizeEdge) {
        case 'nw':
          newWidth = (_resizeStartSize.width - delta.dx)
              .clamp(_minSize.width, maxSize.width);
          newHeight = (_resizeStartSize.height + delta.dy)
              .clamp(_minSize.height, maxSize.height);
          newX =
              (_position.dx + delta.dx).clamp(0.0, screenSize.width - newWidth);
          newY = (_position.dy - delta.dy)
              .clamp(0.0, screenSize.height - newHeight);
          break;
        case 'ne':
          newWidth = (_resizeStartSize.width + delta.dx)
              .clamp(_minSize.width, maxSize.width);
          newHeight = (_resizeStartSize.height + delta.dy)
              .clamp(_minSize.height, maxSize.height);
          newY = (_position.dy - delta.dy)
              .clamp(0.0, screenSize.height - newHeight);
          break;
        case 'sw':
          newWidth = (_resizeStartSize.width - delta.dx)
              .clamp(_minSize.width, maxSize.width);
          newHeight = (_resizeStartSize.height - delta.dy)
              .clamp(_minSize.height, maxSize.height);
          newX =
              (_position.dx + delta.dx).clamp(0.0, screenSize.width - newWidth);
          break;
        case 'se':
          newWidth = (_resizeStartSize.width + delta.dx)
              .clamp(_minSize.width, maxSize.width);
          newHeight = (_resizeStartSize.height - delta.dy)
              .clamp(_minSize.height, maxSize.height);
          break;
        case 'n':
          newHeight = (_resizeStartSize.height + delta.dy)
              .clamp(_minSize.height, maxSize.height);
          newY = (_position.dy - delta.dy)
              .clamp(0.0, screenSize.height - newHeight);
          break;
        case 's':
          newHeight = (_resizeStartSize.height - delta.dy)
              .clamp(_minSize.height, maxSize.height);
          break;
        case 'w':
          newWidth = (_resizeStartSize.width - delta.dx)
              .clamp(_minSize.width, maxSize.width);
          newX =
              (_position.dx + delta.dx).clamp(0.0, screenSize.width - newWidth);
          break;
        case 'e':
          newWidth = (_resizeStartSize.width + delta.dx)
              .clamp(_minSize.width, maxSize.width);
          break;
      }

      _size = Size(newWidth, newHeight);
      _position = Offset(newX, newY);
    });
  }

  /// 构建缩放边缘指示器
  List<Widget> _buildResizeEdges() {
    return [
      // 四个角的指示器
      Positioned(
        top: -2,
        left: -2,
        child: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: Colors.blue,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 1),
          ),
        ),
      ),
      Positioned(
        top: -2,
        right: -2,
        child: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: Colors.blue,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 1),
          ),
        ),
      ),
      Positioned(
        bottom: -2,
        left: -2,
        child: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: Colors.blue,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 1),
          ),
        ),
      ),
      Positioned(
        bottom: -2,
        right: -2,
        child: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: Colors.blue,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 1),
          ),
        ),
      ),
    ];
  }
}
