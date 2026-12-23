import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/telemetry_provider.dart';

/// 参数加载：环形进度，中心显示百分比（与 [TelemetryProvider] 全量/子页拉参进度同步）
class ParameterLoadCircularIndicator extends StatelessWidget {
  const ParameterLoadCircularIndicator({
    super.key,
    this.size = 96,
    this.strokeWidth = 5,
    this.color,
    this.trackColor,
  });

  final double size;
  final double strokeWidth;
  final Color? color;
  final Color? trackColor;

  @override
  Widget build(BuildContext context) {
    return Selector<TelemetryProvider, (bool, double)>(
      selector: (_, p) {
        // BLE 与 4G 数传一样走「子页按名拉参」；只有 isLoadingParameters 时才有全量进度，
        // 否则环形会一直是假 0%，所以这里按链路把子页进度也接进来。
        final screenLoading =
            p.isFcScreenManifestParamLink && p.isLoadingFcScreenParameters;
        final loading = p.isLoadingParameters || screenLoading;
        final progress = p.isLoadingParameters
            ? p.parameterLoadProgress
            : (screenLoading ? p.fcScreenParamLoadProgress : 0.0);
        return (loading, progress);
      },
      shouldRebuild: (a, b) {
        if (a.$1 != b.$1) return true;
        if (a.$1 || b.$1) {
          return (a.$2 * 100).floor() != (b.$2 * 100).floor();
        }
        return false;
      },
      builder: (context, tuple, _) {
        final loading = tuple.$1;
        final progress = tuple.$2.clamp(0.0, 1.0);
        // 从当前值逼近目标。不能每次都从 0 开始，否则进度一更新
        // 圆环就跳回 0%，文件其实在往下读，界面却一直显示 0%。
        return ApproachingProgress(
          target: progress,
          builder: (context, animated) =>
              _buildRing(context, loading, animated, progress),
        );
      },
    );
  }

  Widget _buildRing(
    BuildContext context,
    bool loading,
    double animated,
    double target,
  ) {
        final progress = animated.clamp(0.0, 1.0);
        final theme = Theme.of(context);
        final c = color ?? theme.colorScheme.primary;
        final track = trackColor ??
            theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55);
        final hasValue = loading && (progress > 0 || target > 0);
        final label = hasValue ? '${(progress * 100).round()}%' : '0%';

        return SizedBox(
          width: size,
          height: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: size,
                height: size,
                child: hasValue
                    ? CircularProgressIndicator(
                        value: progress,
                        strokeWidth: strokeWidth,
                        backgroundColor: track,
                        color: c,
                      )
                    : loading
                        ? CircularProgressIndicator(
                            strokeWidth: strokeWidth,
                            backgroundColor: track,
                            color: c,
                          )
                        : CircularProgressIndicator(
                            value: 0,
                            strokeWidth: strokeWidth,
                            backgroundColor: track,
                            color: c.withValues(alpha: 0.35),
                          ),
              ),
              Text(
                label,
                style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurface,
                    ) ??
                    TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurface,
                    ),
              ),
            ],
          ),
        );
  }
}

/// 进度条从上次的值滑向 [target]，父组件重建时不会退回 0。
class ApproachingProgress extends StatefulWidget {
  const ApproachingProgress({
    super.key,
    required this.target,
    required this.builder,
    this.duration = const Duration(milliseconds: 450),
  });

  final double target;
  final Duration duration;
  final Widget Function(BuildContext context, double value) builder;

  @override
  State<ApproachingProgress> createState() => _ApproachingProgressState();
}

class _ApproachingProgressState extends State<ApproachingProgress> {
  double _begin = 0;

  @override
  void didUpdateWidget(ApproachingProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target != widget.target) {
      _begin = oldWidget.target;
    }
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: _begin, end: widget.target),
      duration: widget.duration,
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => widget.builder(context, value),
    );
  }
}

/// 飞控设置子页通用：环形参数进度 + 下方说明文案
class FlightControlParameterLoadingColumn extends StatelessWidget {
  const FlightControlParameterLoadingColumn({
    super.key,
    required this.message,
    this.loadingMessage,
    this.ringSize = 96,
    this.showRing = true,
    this.messageColor,
  });

  /// 非加载态文案（如无参数数据）
  final String message;

  /// 加载中文案；省略时与 [message] 相同
  final String? loadingMessage;
  final double ringSize;

  /// 为 false 时仅显示文案（例如已连接但暂无参数且未在拉参）
  final bool showRing;
  final Color? messageColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondary =
        messageColor ?? theme.colorScheme.onSurface.withValues(alpha: 0.65);
    return Selector<TelemetryProvider, bool>(
      selector: (_, p) => p.isFcParamsLoadingForUi,
      builder: (context, providerLoading, _) {
        final effectiveShowRing = showRing || providerLoading;
        final effectiveMessage =
            providerLoading && loadingMessage != null ? loadingMessage! : message;
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (effectiveShowRing)
              ParameterLoadCircularIndicator(size: ringSize)
            else
              Icon(
                Icons.tune,
                size: 56,
                color: secondary.withValues(alpha: 0.55),
              ),
            const SizedBox(height: 16),
            Text(
              effectiveMessage,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: secondary,
                fontSize: 14,
              ),
            ),
          ],
        );
      },
    );
  }
}
