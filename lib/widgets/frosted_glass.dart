import 'dart:ui';

import 'package:flutter/material.dart';

import '../config/app_theme.dart';

/// 通用毛玻璃容器。
///
/// 六层叠出「切面玻璃」的观感，缺任何一层都会塌回 2018 年的 glassmorphism：
///   L1 模糊 + 饱和 → L2 染色 → L3 顶部高光 → 内容 → L4 外描边 → L5 上下刀口
/// 参数全部来自 [FrostedGlassTheme]，明暗两套各自成立，这里不做主题分支。
class FrostedGlassContainer extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;
  final Color? backgroundColor;
  final bool showBorder;
  final Color? borderColor;
  final double borderWidth;
  final double? blurSigma;

  /// 覆盖主题饱和度（1.0 = 不处理）
  final double? saturation;

  /// 覆盖主题投影；贴边浮层（底部标签栏、抽屉）传 `const []` 去掉投影
  final List<BoxShadow>? shadow;

  final Clip clipBehavior;

  const FrostedGlassContainer({
    super.key,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.padding,
    this.backgroundColor,
    this.showBorder = true,
    this.borderColor,
    this.borderWidth = 1,
    this.blurSigma,
    this.saturation,
    this.shadow,
    this.clipBehavior = Clip.antiAlias,
  });

  /// 亮度加权饱和度矩阵（Rec.709 系数）。
  static ImageFilter _saturationFilter(double s) {
    final inv = 1.0 - s;
    final r = 0.213 * inv;
    final g = 0.715 * inv;
    final b = 0.072 * inv;
    return ColorFilter.matrix(<double>[
      r + s, g, b, 0, 0, //
      r, g + s, b, 0, 0, //
      r, g, b + s, 0, 0, //
      0, 0, 0, 1, 0, //
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    final sigma = blurSigma ?? glass.blurSigma;
    final sat = saturation ?? glass.saturation;
    final shadows = shadow ?? glass.shadow;
    final tint = backgroundColor ?? glass.panelBackground;
    final stroke = borderColor ?? glass.outerStroke;

    final content =
        padding == null ? child : Padding(padding: padding!, child: child);
    final themedContent = DefaultTextStyle.merge(
      style: TextStyle(color: glass.textPrimary),
      child: IconTheme.merge(
        data: IconThemeData(color: glass.iconColor),
        child: content,
      ),
    );

    // 低性能模式或 σ=0 时彻底跳过 BackdropFilter：
    // 它即使不模糊也会强制一次 saveLayer，白白多一层离屏纹理。
    final blurEnabled = !glass.lowPerformanceMode && sigma > 0.01;

    ImageFilter blurFilter() {
      final blur = ImageFilter.blur(sigmaX: sigma, sigmaY: sigma);
      if (sat <= 1.001) return blur;
      return ImageFilter.compose(outer: _saturationFilter(sat), inner: blur);
    }

    final surface = Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        if (blurEnabled)
          Positioned.fill(
            child: BackdropFilter(
              filter: blurFilter(),
              child: const SizedBox.expand(),
            ),
          ),
        // 染色：暗色是 panel、浅色是白，都靠 theme 给
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tint,
              borderRadius: borderRadius,
            ),
          ),
        ),
        // 顶部高光：一道 118° 的白，只覆盖上 42%
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: borderRadius,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  stops: const <double>[0.0, 0.42, 1.0],
                  colors: <Color>[
                    glass.topHighlight,
                    glass.topHighlight.withValues(alpha: 0),
                    glass.topHighlight.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ),
        themedContent,
        if (showBorder)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: borderRadius,
                  border: Border.all(color: stroke, width: borderWidth),
                ),
              ),
            ),
          ),
        // 上下刀口：玻璃「切开」的感觉全靠这两条 1pt
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: borderWidth,
          child: IgnorePointer(
            child: ColoredBox(color: glass.innerStrokeTop),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: borderWidth,
          child: IgnorePointer(
            child: ColoredBox(color: glass.innerStrokeBottom),
          ),
        ),
      ],
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: shadows,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        clipBehavior: clipBehavior,
        child: surface,
      ),
    );
  }
}

/// 与任务规划嵌入版右侧栏一致：圆角 + 顶底渐变 + [FrostedGlassContainer]（背景模糊 + 半透明面板）。
/// 深色/黑色 UI 下的卡片、侧栏应优先使用本组件，以保证与任务规划界面视觉统一。
class MissionPlanningGlassPanel extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry? padding;
  final Color? backgroundColor;
  final bool showBorder;
  final double borderWidth;

  const MissionPlanningGlassPanel({
    super.key,
    required this.child,
    this.borderRadius = 12,
    this.margin = EdgeInsets.zero,
    this.padding,
    this.backgroundColor,
    this.showBorder = true,
    this.borderWidth = 1,
  });

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);

    // 顶部高光/上下刀口已经由 FrostedGlassContainer 统一绘制，
    // 这里不再套一层渐变 Stack，否则会和新材质叠出过亮的边。
    return Container(
      margin: margin,
      child: FrostedGlassContainer(
        borderRadius: BorderRadius.circular(borderRadius),
        padding: padding,
        backgroundColor: backgroundColor ?? glass.panelBackground,
        showBorder: showBorder,
        borderColor: glass.outerStroke,
        borderWidth: borderWidth,
        child: child,
      ),
    );
  }
}

/// 常用“大面板”毛玻璃（主菜单/设置等）
class FrostedGlassPanel extends StatelessWidget {
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final bool showBorder;
  final double borderWidth;

  const FrostedGlassPanel({
    super.key,
    required this.child,
    this.radius = 12,
    this.padding,
    this.showBorder = false,
    this.borderWidth = 1,
  });

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    return FrostedGlassContainer(
      borderRadius: BorderRadius.circular(radius),
      padding: padding,
      showBorder: showBorder,
      borderColor: glass.panelBorder,
      borderWidth: borderWidth,
      backgroundColor: glass.panelBackground,
      child: child,
    );
  }
}

/// 常用“小控件”毛玻璃（按钮/工具栏等）
class FrostedGlassButtonBackground extends StatelessWidget {
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;

  const FrostedGlassButtonBackground({
    super.key,
    required this.child,
    this.radius = 8,
    this.padding,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);

    final body = FrostedGlassContainer(
      borderRadius: BorderRadius.circular(radius),
      padding: padding,
      backgroundColor: glass.buttonBackground,
      child: child,
    );

    if (onTap == null) return body;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: body,
      ),
    );
  }
}
