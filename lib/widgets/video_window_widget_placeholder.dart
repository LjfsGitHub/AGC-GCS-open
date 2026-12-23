// 这是一个占位实现，等待 video_player 依赖安装后替换
// 临时使用，避免编译错误

import 'package:flutter/material.dart';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../services/storage_service.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 视频窗口状态
enum VideoWindowState {
  normal, // 正常显示
  minimized, // Minimize
  fullscreen, // 全屏
}

/// 视频窗口组件（占位版本）
/// TODO: 安装 video_player 依赖后，使用完整实现
class VideoWindowWidget extends StatefulWidget {
  final ValueChanged<bool>? onFullscreenChanged;
  final bool? forceNormalState;
  final bool? forceFullscreenState;

  const VideoWindowWidget({
    super.key,
    this.onFullscreenChanged,
    this.forceNormalState,
    this.forceFullscreenState,
  });

  @override
  State<VideoWindowWidget> createState() => _VideoWindowWidgetState();
}

class _VideoWindowWidgetState extends State<VideoWindowWidget> {
  VideoWindowState _windowState = VideoWindowState.normal;
  final StorageService _storageService = StorageService();

  Offset _position = const Offset(0, 0);
  Size _size = const Size(200, 150);
  Size _minSize = const Size(160, 120);
  Size _maxSize = const Size(800, 600);

  bool _isDragging = false;
  Offset _dragStartPosition = Offset.zero;
  Offset _dragStartOffset = Offset.zero;

  bool _isProportionalResizing = false;
  Offset _resizeStartPosition = Offset.zero;
  Size _resizeStartSize = Size.zero;

  String? _videoSourceType;
  String? _rtspUrl;

  String _tvText({required String zh, required String en}) {
    final isZh = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');
    return isZh ? zh : en;
  }

  @override
  void initState() {
    super.initState();
    _loadVideoSettings();
  }

  Future<void> _loadVideoSettings() async {
    await _storageService.init();
    if (!mounted) return;
    setState(() {
      _videoSourceType = _storageService.getVideoSourceType() ?? 'rtsp';
      _rtspUrl = _storageService.getVideoRtspUrl();
    });
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;

    if (_windowState == VideoWindowState.minimized) {
      return Positioned(
        left: 20,
        bottom: 20,
        child: GestureDetector(
          onTap: () {
            setState(() {
              _windowState = VideoWindowState.normal;
            });
          },
          child: Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: Colors.blue.withOpacity(0.8),
              borderRadius: BorderRadius.circular(AgcRadius.sm),
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: const Icon(Icons.videocam, color: Colors.white, size: 32),
          ),
        ),
      );
    }

    if (_windowState == VideoWindowState.fullscreen) {
      return _buildFullscreenWindow();
    }

    return _buildNormalWindow(screenSize);
  }

  Widget _buildNormalWindow(Size screenSize) {
    return Positioned(
      left: _position.dx,
      bottom: _position.dy,
      child: Material(
        type: MaterialType.transparency,
        child: GestureDetector(
          onPanStart: (details) {
            if (details.localPosition.dy < 50 &&
                details.localPosition.dx < _size.width - 100) {
              _isDragging = true;
              _dragStartPosition = details.globalPosition;
              _dragStartOffset = _position;
            }
          },
          onPanUpdate: (details) {
            if (_isDragging) {
              final delta = details.globalPosition - _dragStartPosition;
              setState(() {
                final newX = (_dragStartOffset.dx + delta.dx)
                    .clamp(0.0, screenSize.width - _size.width);
                final newY = (_dragStartOffset.dy - delta.dy)
                    .clamp(0.0, screenSize.height - _size.height);
                _position = Offset(newX, newY);
              });
            }
          },
          onPanEnd: (_) {
            _isDragging = false;
            _isProportionalResizing = false;
          },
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
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Stack(
                children: [
                  Positioned.fill(child: _buildVideoContent()),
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
                                _windowState = VideoWindowState.minimized;
                              });
                            },
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.fullscreen,
                                color: Colors.white, size: 20),
                            onPressed: () {
                              setState(() {
                                _windowState = VideoWindowState.fullscreen;
                              });
                              widget.onFullscreenChanged?.call(true);
                            },
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFullscreenWindow() {
    return Positioned.fill(
      child: Container(
        color: Colors.black,
        child: Stack(
          children: [
            Positioned.fill(child: _buildVideoContent()),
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
                      icon: const Icon(Icons.fullscreen_exit,
                          color: Colors.white),
                      onPressed: () {
                        setState(() {
                          _windowState = VideoWindowState.normal;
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

  Widget _buildVideoContent() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.surface,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.videocam_off, color: scheme.onSurfaceVariant, size: 48),
            const SizedBox(height: 16),
            Text(
              _tvText(zh: AppText.tr('视频播放器未安装', 'Video player not installed'), en: 'Video player is not installed'),
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            Text(
              _tvText(
                  zh: AppText.ui('请运行：flutter pub get'), en: 'Please run: flutter pub get'),
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: AgcType.bodySmall),
            ),
            const SizedBox(height: 8),
            Text(
              '${_tvText(zh: AppText.tr('视频流地址', 'Video stream URL'), en: 'RTSP')}: $_rtspUrl',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: AgcType.micro),
            ),
          ],
        ),
      ),
    );
  }
}
