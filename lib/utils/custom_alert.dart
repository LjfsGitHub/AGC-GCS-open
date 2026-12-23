import 'package:flutter/material.dart';
import 'dart:ui';
import 'dart:async';

import '../config/app_theme.dart';
import '../theme/agc_tokens.dart';

/// 自定义弹窗工具类
/// 用于替代 SnackBar，显示在屏幕底部（距离底部80dp）
class CustomAlert {
  static OverlayEntry? _currentOverlay;
  static Timer? _autoHideTimer;
  static BuildContext? _currentContext;
  static bool _isHiding = false; // 防止重复调用hide
  static bool _enabled = true; // 全局开关：是否启用弹窗显示
  static DateTime? _lastOverlayErrorLogAt;
  static const Duration _overlayErrorLogThrottle = Duration(seconds: 10);

  static void _logOverlayErrorThrottled(String message) {
    final now = DateTime.now();
    if (_lastOverlayErrorLogAt != null &&
        now.difference(_lastOverlayErrorLogAt!) < _overlayErrorLogThrottle) {
      return;
    }
    _lastOverlayErrorLogAt = now;
    debugPrint(message);
  }

  /// 显示自定义弹窗
  /// [context] BuildContext
  /// [message] 消息内容
  /// [color] 颜色（用于选择图标和颜色）
  /// [duration] 显示时长，默认3秒。如果为null，则不会自动消失（需要手动关闭）
  /// [dismissible] 是否显示关闭按钮，默认true（对于"命令执行成功"等消息会自动显示关闭按钮）
  static void show(
    BuildContext context,
    String message, {
    Color color = Colors.blue,
    Duration? duration,
    bool dismissible = true,
  }) {
    // 如果弹窗已全局禁用，直接返回
    if (!_enabled) {
      debugPrint('ℹ️ [CustomAlert] 弹窗已禁用，不显示消息: $message');
      return;
    }

    // 如果已经显示，先移除旧的
    // 重置标志，确保可以正常隐藏旧的弹窗
    _isHiding = false;
    hide();

    // 保存当前context，用于后续检查
    _currentContext = context;

    // 根据颜色选择图标
    IconData? icon;
    Color iconColor;
    if (color == Colors.green) {
      icon = Icons.check_circle;
      iconColor = Colors.green;
    } else if (color == Colors.red) {
      icon = Icons.error_outline;
      iconColor = Colors.red;
    } else if (color == Colors.orange) {
      icon = Icons.warning_amber_rounded;
      iconColor = Colors.orange;
    } else {
      icon = Icons.info_outline;
      iconColor = Colors.blue;
    }

    // 使用语义信号而非字符串内容，避免语言切换后逻辑失效
    final isCommandSuccess = color == Colors.green;
    final showCloseButton = dismissible || isCommandSuccess;

    // 如果消息包含多行，增加显示时间
    final hasMultipleLines = message.contains('\n');
    // 如果duration为null，使用默认值；如果duration为Duration.zero，则不自动关闭
    final displayDuration = duration ??
        (hasMultipleLines
            ? const Duration(seconds: 5) // 多行消息默认5秒
            : const Duration(seconds: 3)); // 单行消息默认3秒
    // 修复：如果duration为null，应该使用默认值并自动隐藏
    // 如果duration为Duration.zero，则不自动隐藏
    final shouldAutoHide = duration == null || (duration.inMicroseconds > 0);

    // 等待下一帧，确保布局完成
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // 检查context是否仍然有效，并且是同一个context
      // 如果_currentContext已经被新的show调用更新，说明这个回调是旧的，应该被取消
      if (_currentContext == null ||
          !_currentContext!.mounted ||
          _currentContext != context) {
        debugPrint('⚠️ [CustomAlert] Context已失效或已变更，取消显示');
        // 如果context已变更，说明有新的show调用，不需要清理_currentContext
        if (_currentContext != context) {
          return; // 新的show调用会处理，这里直接返回
        }
        // 如果context失效，清理
        _currentContext = null;
        return;
      }

      OverlayState? overlay;
      try {
        overlay = Overlay.maybeOf(context, rootOverlay: true) ??
            Overlay.maybeOf(context, rootOverlay: false);
      } catch (e) {
        _logOverlayErrorThrottled('⚠️ [CustomAlert] 无法获取Overlay: $e');
        _currentContext = null;
        return;
      }
      if (overlay == null) {
        _logOverlayErrorThrottled(
            '⚠️ [CustomAlert] 无法获取Overlay: 当前 context 无 Overlay（请用带 MaterialApp 的根 context 或 rootNavigator 弹层）');
        _currentContext = null;
        return;
      }

      // 弹窗显示在底部（距离底部80dp）
      const double alertBottomOffset = 80.0;

      // 仅在获得有效约束后再构建可点击内容，避免 overlay 未完成布局时参与 hit test 导致
      // "Cannot hit test a render box that has never been laid out"（如 _RenderDeferredLayoutBox）
      _currentOverlay = OverlayEntry(
        builder: (context) => LayoutBuilder(
          builder: (context, constraints) {
            if (!constraints.hasBoundedWidth || !constraints.hasBoundedHeight) {
              return const IgnorePointer(child: SizedBox.shrink());
            }
            return Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  bottom: alertBottomOffset,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AgcRadius.md),
                      child: Builder(
                        builder: (ctx) {
                          final glass = FrostedGlassTheme.of(ctx);
                          final low = glass.lowPerformanceMode;
                          final bgColor = low
                              ? glass.panelBackground
                              : Theme.of(ctx)
                                  .colorScheme
                                  .surface
                                  .withValues(alpha: 0.85);
                          final onSurf = low
                              ? glass.textPrimary
                              : Theme.of(ctx).colorScheme.onSurface;
                          final onSurfVar = low
                              ? glass.textSecondary
                              : Theme.of(ctx).colorScheme.onSurfaceVariant;
                          final row = Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                            margin: const EdgeInsets.symmetric(horizontal: 16),
                            constraints: const BoxConstraints(maxWidth: 400),
                            decoration: BoxDecoration(
                              color: bgColor,
                              borderRadius: BorderRadius.circular(AgcRadius.md),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  icon,
                                  color: iconColor,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    message,
                                    style: TextStyle(
                                      color: onSurf,
                                      fontSize: 14,
                                      decoration: TextDecoration.none,
                                    ),
                                    maxLines: hasMultipleLines ? 10 : 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (showCloseButton) ...[
                                  const SizedBox(width: 8),
                                  Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      onTap: () {
                                        if (!_isHiding) {
                                          try {
                                            hide();
                                          } catch (e) {
                                            debugPrint(
                                                '❌ [CustomAlert] 关闭按钮点击失败: $e');
                                            _forceCleanup();
                                          }
                                        }
                                      },
                                      borderRadius: BorderRadius.circular(AgcRadius.sm),
                                      child: MouseRegion(
                                        cursor: SystemMouseCursors.click,
                                        child: Container(
                                          padding: const EdgeInsets.all(8),
                                          constraints: const BoxConstraints(
                                            minWidth: 32,
                                            minHeight: 32,
                                          ),
                                          child: Icon(
                                            Icons.close,
                                            color: onSurfVar,
                                            size: 18,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          );
                          if (low) return row;
                          return BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                            child: row,
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      );

      try {
        overlay.insert(_currentOverlay!);
      } catch (e) {
        debugPrint('❌ [CustomAlert] 插入Overlay失败: $e');
        _currentOverlay = null;
        _currentContext = null;
        return;
      }

      // 保存当前overlay和context的引用，用于Timer验证
      final overlayToCheck = _currentOverlay;
      final contextToCheck = _currentContext;

      // 自动移除（如果应该自动隐藏）
      if (shouldAutoHide) {
        // 取消之前的Timer（如果存在）
        _autoHideTimer?.cancel();
        _autoHideTimer = null;

        _autoHideTimer = Timer(displayDuration, () {
          // 检查overlay是否仍然有效且是当前的overlay
          if (overlayToCheck != null && overlayToCheck == _currentOverlay) {
            // 如果context仍然有效，使用context检查；否则直接尝试隐藏
            if (contextToCheck != null && contextToCheck.mounted) {
              hide();
            } else {
              // Context已失效，但overlay仍然存在，强制清理
              debugPrint('⚠️ [CustomAlert] Timer触发时Context已失效，强制清理Overlay');
              try {
                if (overlayToCheck.mounted) {
                  overlayToCheck.remove();
                }
              } catch (e) {
                debugPrint('⚠️ [CustomAlert] 强制移除Overlay失败: $e');
              }
              _forceCleanup();
            }
          } else {
            debugPrint('⚠️ [CustomAlert] Timer触发时Overlay已失效或已变更，跳过自动隐藏');
            // 如果overlay已变更，清理旧的引用
            if (overlayToCheck != null && overlayToCheck != _currentOverlay) {
              try {
                if (overlayToCheck.mounted) {
                  overlayToCheck.remove();
                }
              } catch (e) {
                // 忽略错误，可能已经被移除了
              }
            }
          }
        });
      }

      // 添加超时强制关闭机制（防止老设备上弹窗永久不消失）
      // 即使shouldAutoHide为false，也要在30秒后强制关闭
      final maxDisplayDuration = shouldAutoHide
          ? displayDuration + const Duration(seconds: 10) // 自动隐藏的，多给10秒缓冲
          : const Duration(seconds: 30); // 不自动隐藏的，30秒后强制关闭

      Timer(maxDisplayDuration, () {
        // 超时强制关闭
        if (overlayToCheck != null && overlayToCheck == _currentOverlay) {
          // 当前overlay：正常关闭流程
          debugPrint(
              '⚠️ [CustomAlert] 超时强制关闭弹窗（${maxDisplayDuration.inSeconds}秒）');
          try {
            if (contextToCheck != null && contextToCheck.mounted) {
              hide();
            } else {
              // Context已失效，直接移除Overlay
              try {
                if (overlayToCheck.mounted) {
                  overlayToCheck.remove();
                }
              } catch (e) {
                debugPrint('⚠️ [CustomAlert] 超时强制移除Overlay失败: $e');
              }
              _forceCleanup();
            }
          } catch (e) {
            debugPrint('❌ [CustomAlert] 超时强制关闭失败: $e');
            _forceCleanup();
          }
        } else if (overlayToCheck != null &&
            overlayToCheck != _currentOverlay) {
          // 旧弹窗残留：清理残留overlay（例如hide失败且重试也未移除的情况）
          debugPrint(
              '⚠️ [CustomAlert] 超时清理残留Overlay（${maxDisplayDuration.inSeconds}秒）');
          try {
            if (overlayToCheck.mounted) {
              overlayToCheck.remove();
            }
            debugPrint('✅ [CustomAlert] 残留Overlay已清理');
          } catch (e) {
            debugPrint('⚠️ [CustomAlert] 清理残留Overlay失败: $e');
            // 忽略错误，可能已经被移除了
          }
          // 不修改 _currentOverlay 和 _autoHideTimer，避免影响新弹窗
        }
      });
    });
  }

  /// 隐藏自定义弹窗
  /// 增加多次尝试机制，提高老设备上的可靠性
  static void hide() {
    // 防止重复调用
    if (_isHiding) {
      return;
    }
    _isHiding = true;

    try {
      // 取消Timer
      _autoHideTimer?.cancel();
      _autoHideTimer = null;

      // 移除Overlay（增加多次尝试机制，提高老设备可靠性）
      if (_currentOverlay != null) {
        final overlayToRemove = _currentOverlay;

        // 第一次尝试移除
        try {
          if (overlayToRemove != null && overlayToRemove.mounted) {
            overlayToRemove.remove();
          }
          debugPrint('✅ [CustomAlert] Overlay已移除');
          // 移除成功后才清空引用，确保超时Timer能识别并兜底
          _currentOverlay = null;
          _currentContext = null;
        } catch (e) {
          debugPrint('⚠️ [CustomAlert] 第一次移除Overlay失败，尝试延迟重试: $e');
          // 移除失败时保留 _currentOverlay，便于超时Timer仍能识别并兜底关闭

          // 如果第一次失败，延迟后再次尝试（老设备可能需要更多时间）
          Future.delayed(const Duration(milliseconds: 100), () {
            try {
              if (overlayToRemove != null) {
                if (overlayToRemove.mounted) {
                  overlayToRemove.remove();
                }
                debugPrint('✅ [CustomAlert] 延迟重试移除Overlay成功');
                // 重试success: 检查是否仍为当前overlay，避免误伤新弹窗
                if (_currentOverlay == overlayToRemove) {
                  _currentOverlay = null;
                  _currentContext = null;
                }
                // 如果已有新弹窗（_currentOverlay != overlayToRemove），不修改状态
              }
            } catch (e2) {
              debugPrint('❌ [CustomAlert] 延迟重试移除Overlay仍然失败: $e2');
              // 重试failed: 只记录日志，不调用 _forceCleanup，避免误伤新弹窗
              // 残留overlay由超时Timer兜底清理（因为 _currentOverlay 未被清空）
            }
          });
        }
      } else {
        // 如果没有overlay，也清空context引用
        _currentContext = null;
      }
    } finally {
      // 确保重置标志，即使出现异常也能恢复
      _isHiding = false;
    }
  }

  /// 强制清理所有状态（用于错误恢复）
  static void _forceCleanup() {
    _isHiding = false;
    _autoHideTimer?.cancel();
    _autoHideTimer = null;
    _currentOverlay = null;
    _currentContext = null;
  }

  /// 显示成功消息
  static void showSuccess(BuildContext context, String message,
      {Duration? duration, bool dismissible = true}) {
    show(context, message,
        color: Colors.green, duration: duration, dismissible: dismissible);
  }

  /// 显示错误消息
  static void showError(BuildContext context, String message,
      {Duration? duration, bool dismissible = true}) {
    show(context, message,
        color: Colors.red, duration: duration, dismissible: dismissible);
  }

  /// 显示警告消息
  static void showWarning(BuildContext context, String message,
      {Duration? duration, bool dismissible = true}) {
    show(context, message,
        color: Colors.orange, duration: duration, dismissible: dismissible);
  }

  /// 显示信息消息
  static void showInfo(BuildContext context, String message,
      {Duration? duration, bool dismissible = true}) {
    show(context, message,
        color: Colors.blue, duration: duration, dismissible: dismissible);
  }
}
