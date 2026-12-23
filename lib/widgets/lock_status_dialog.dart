import 'dart:async';
import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import 'frosted_glass.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 锁定状态对话框（滑动锁定/解锁 UI）
/// 滑到最左/最右：立即发送普通上锁/解锁；保持 5 秒：再发送强制上锁/解锁
class LockStatusDialog extends StatefulWidget {
  final bool isArmed;
  final VoidCallback? onArm;
  final VoidCallback? onDisarm;

  /// 保持 5 秒后发送强制上锁（param2=21196）
  final VoidCallback? onForceDisarm;

  /// 保持 5 秒后发送强制解锁（param2=21196）
  final VoidCallback? onForceArm;

  /// 释放手指时关闭弹窗（未满 5 秒时由调用方 pop）
  final VoidCallback? onClose;

  const LockStatusDialog({
    super.key,
    required this.isArmed,
    this.onArm,
    this.onDisarm,
    this.onForceDisarm,
    this.onForceArm,
    this.onClose,
  });

  @override
  State<LockStatusDialog> createState() => _LockStatusDialogState();
}

class _LockStatusDialogState extends State<LockStatusDialog> {
  double _sliderPosition = 0.0;
  bool _actionInProgress = false;

  /// 保持进度 0.0..1.0，满 5 秒为 1
  double _holdProgress = 0.0;
  Timer? _holdTimer;
  static const Duration _holdDuration = Duration(seconds: 5);
  static const Duration _holdTick = Duration(milliseconds: 100);
  bool _normalDisarmSent = false;
  bool _normalArmSent = false;

  @override
  void initState() {
    super.initState();
    if (widget.isArmed) {
      _sliderPosition = 1.0;
    }
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _holdTimer = null;
    super.dispose();
  }

  void _cancelHold() {
    _holdTimer?.cancel();
    _holdTimer = null;
    if (_holdProgress > 0) {
      setState(() => _holdProgress = 0);
    }
  }

  void _onSliderEnd(double value) {
    if (widget.isArmed) {
      // 已解锁：在左侧
      if (value <= 0.1) {
        if (_holdProgress >= 1.0) {
          // 已触发强制上锁，由 onForceDisarm 里 pop
          return;
        }
        _cancelHold();
        setState(() => _sliderPosition = 1.0);
        widget.onClose?.call();
      } else {
        _cancelHold();
        setState(() => _sliderPosition = 1.0);
      }
    } else {
      // 已锁定：在右侧
      if (value >= 0.9) {
        if (_holdProgress >= 1.0) {
          return;
        }
        _cancelHold();
        setState(() => _sliderPosition = 0.0);
        widget.onClose?.call();
      } else {
        _cancelHold();
        setState(() => _sliderPosition = 0.0);
      }
    }
  }

  void _startHoldCountdown(bool isDisarmSide) {
    if (_holdTimer != null) return;
    final totalTicks = _holdDuration.inMilliseconds / _holdTick.inMilliseconds;
    int ticks = 0;
    _holdTimer = Timer.periodic(_holdTick, (timer) {
      ticks++;
      final progress = (ticks / totalTicks).clamp(0.0, 1.0);
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _holdProgress = progress);
      if (progress >= 1.0) {
        timer.cancel();
        _holdTimer = null;
        setState(() {
          _actionInProgress = true;
          _holdProgress = 0;
        });
        if (isDisarmSide) {
          widget.onForceDisarm?.call();
        } else {
          widget.onForceArm?.call();
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    final bool isArmed = widget.isArmed;
    final bool isChinese =
        Localizations.localeOf(context).languageCode.toLowerCase().startsWith(
              'zh',
            );
    final String actionText = isArmed
        ? (isChinese ? '向左滑动锁定' : 'Slide left to lock')
        : (isChinese ? '滑动到最右边解锁' : 'Slide to the far right to unlock');
    final Color actionColor = isArmed ? Colors.red : const Color(0xFF00BFFF);
    final bool isActionReady =
        isArmed ? _sliderPosition <= 0.1 : _sliderPosition >= 0.9;
    const int holdSeconds = 5;
    final String holdHint = isArmed
        ? (isChinese
            ? '${AppText.ui('保持 ')}${(holdSeconds * (1 - _holdProgress)).ceil()}${AppText.ui(' 秒后强制上锁')}'
            : 'Hold ${(holdSeconds * (1 - _holdProgress)).ceil()}s to force lock')
        : (isChinese
            ? '${AppText.ui('保持 ')}${(holdSeconds * (1 - _holdProgress)).ceil()}${AppText.ui(' 秒后强制解锁')}'
            : 'Hold ${(holdSeconds * (1 - _holdProgress)).ceil()}s to force unlock');

    return FrostedGlassContainer(
      borderRadius: BorderRadius.circular(20),
      showBorder: true,
      borderColor: glass.panelBorder.withValues(alpha: 0.8),
      backgroundColor: glass.buttonBackground,
      child: Container(
        width: 320,
        height: 104,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              isArmed
                  ? (isChinese ? '已解锁' : 'Unlocked')
                  : (isChinese ? '已锁定' : 'Disarmed'),
              style: TextStyle(
                color: glass.textPrimary,
                fontSize: AgcType.bodySmall,
                fontWeight: FontWeight.normal,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            FrostedGlassContainer(
              borderRadius: BorderRadius.circular(24),
              showBorder: true,
              borderColor: glass.panelBorder.withValues(alpha: 0.8),
              backgroundColor: glass.controlBackground,
              child: SizedBox(
                width: 280,
                height: 48,
                child: Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 100),
                    width: isArmed
                        ? (1.0 - _sliderPosition) * 280
                        : _sliderPosition * 280,
                    height: 48,
                    alignment:
                        isArmed ? Alignment.centerRight : Alignment.centerLeft,
                    decoration: BoxDecoration(
                      color: actionColor.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  if (_holdProgress > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        height: 3,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(2),
                          color: glass.controlBackground,
                        ),
                        alignment: Alignment.centerLeft,
                        child: LayoutBuilder(
                          builder: (_, c) => Container(
                            width: c.maxWidth * _holdProgress,
                            height: 3,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(2),
                              color: actionColor,
                            ),
                          ),
                        ),
                      ),
                    ),
                  Center(
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 200),
                      style: TextStyle(
                        color:
                            isActionReady ? Colors.white : glass.textSecondary,
                        fontSize: AgcType.bodySmall,
                        fontWeight: FontWeight.w500,
                      ),
                      child: Text(_holdProgress > 0 ? holdHint : actionText),
                    ),
                  ),
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 100),
                    curve: Curves.easeOut,
                    left: _sliderPosition * (280 - 44),
                    top: 2,
                    child: GestureDetector(
                      onHorizontalDragUpdate: (details) {
                        if (!_actionInProgress) {
                          final delta = details.delta.dx / 280;
                          final newPosition = _sliderPosition + delta;
                          final clamped = newPosition.clamp(0.0, 1.0);
                          setState(() {
                            _sliderPosition = clamped;
                            if (isArmed) {
                              if (clamped <= 0.1) {
                                if (!_normalDisarmSent) {
                                  _normalDisarmSent = true;
                                  widget.onDisarm?.call();
                                }
                                if (widget.onForceDisarm != null) {
                                  _startHoldCountdown(true);
                                }
                              } else {
                                _cancelHold();
                              }
                            } else {
                              if (clamped >= 0.9) {
                                if (!_normalArmSent) {
                                  _normalArmSent = true;
                                  widget.onArm?.call();
                                }
                                if (widget.onForceArm != null) {
                                  _startHoldCountdown(false);
                                }
                              } else {
                                _cancelHold();
                              }
                            }
                          });
                        }
                      },
                      onHorizontalDragEnd: (details) {
                        if (!_actionInProgress) {
                          _onSliderEnd(_sliderPosition);
                        }
                      },
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: isActionReady ? actionColor : Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.3),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Icon(
                          isArmed
                              ? Icons.arrow_back_ios
                              : Icons.arrow_forward_ios,
                          size: 18,
                          color: isActionReady
                              ? Colors.white
                              : glass.textSecondary,
                        ),
                      ),
                    ),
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
}

/// 锁定弹窗路由容器：无过渡动画；背景点击关闭（打开后极短窗口内不响应，避免同一次 tap 误关）。
class LockStatusDialogScaffold extends StatefulWidget {
  const LockStatusDialogScaffold({
    super.key,
    required this.insetPadding,
    required this.dialog,
    required this.onDismiss,
  });

  final EdgeInsets insetPadding;
  final Widget dialog;
  final VoidCallback onDismiss;

  @override
  State<LockStatusDialogScaffold> createState() =>
      _LockStatusDialogScaffoldState();
}

class _LockStatusDialogScaffoldState extends State<LockStatusDialogScaffold> {
  bool _dismissEnabled = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 80), () {
      if (mounted) setState(() => _dismissEnabled = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _dismissEnabled ? widget.onDismiss : null,
          ),
        ),
        Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: widget.insetPadding,
            child: Material(
              type: MaterialType.transparency,
              child: widget.dialog,
            ),
          ),
        ),
      ],
    );
  }
}
