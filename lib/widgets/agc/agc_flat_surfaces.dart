import 'package:flutter/material.dart';

import '../../theme/agc_tokens.dart';

// 扁平实色面板/容器，作为内容页里 FrostedGlass* 的替代（无毛玻璃模糊）。
// 构造签名与 FrostedGlass 家族保持一致，便于机械替换。
//
// 材质规则（两套并存的前提）：
// - 内容 / 导航 / 表单页 → FrostedGlass*（玻璃）
// - 密集参数、表格、日志 → AgcFlat*（实心）
// - 同一屏只出现一种；实心就是实心，不要再写 0.94 / 0.96 这种
//   "差 4% 不透明"的假玻璃 —— 底色会透上来一点，既不像玻璃也不像实心。

/// 对应 FrostedGlassContainer。
class AgcFlatContainer extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;
  final Color? backgroundColor;
  final bool showBorder;
  final Color? borderColor;
  final double borderWidth;

  /// 仅为与 FrostedGlassContainer 兼容，扁平实现忽略。
  final double? blurSigma;
  final Clip clipBehavior;

  const AgcFlatContainer({
    super.key,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.padding,
    this.backgroundColor,
    this.showBorder = false,
    this.borderColor,
    this.borderWidth = 1,
    this.blurSigma,
    this.clipBehavior = Clip.antiAlias,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final content =
        padding == null ? child : Padding(padding: padding!, child: child);
    return ClipRRect(
      borderRadius: borderRadius,
      clipBehavior: clipBehavior,
      child: Container(
        decoration: BoxDecoration(
          color: backgroundColor ?? scheme.surface,
          borderRadius: borderRadius,
          border: showBorder
              ? Border.all(
                  color: borderColor ?? scheme.outlineVariant,
                  width: borderWidth,
                )
              : null,
        ),
        child: content,
      ),
    );
  }
}

/// 对应 FrostedGlassPanel（大面板）。扁平实色 + 细边框。
class AgcFlatPanel extends StatelessWidget {
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final bool showBorder;
  final double borderWidth;

  /// false = 不填底色、不画边（当整页使用时用）。
  /// 实色 surface 在浅色下就是一块整页白板，路由已经有 AgcPageScaffold 兜底。
  final bool fill;

  const AgcFlatPanel({
    super.key,
    required this.child,
    // 与玻璃卡同档（lg=16）：flat / glass 两类页面在导航里互为兄弟，
    // 12 与 16 来回切换时，圆角差会被读成"两套组件库"。
    this.radius = AgcRadius.lg,
    this.padding,
    this.showBorder = true,
    this.borderWidth = 1,
    this.fill = true,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Material 祖先供 Switch、IconButton 等 Material 组件使用（嵌入侧栏时无 Scaffold）。
    final panel = AgcFlatContainer(
        borderRadius: BorderRadius.circular(radius),
        padding: padding,
        showBorder: false,
        borderColor: scheme.outlineVariant,
        borderWidth: borderWidth,
        // 不再自己填白：底色/描边/投影统一交给 agcGlassCard，
        // 与首页、设置页的卡片是同一套材质，避免"扁平白 vs 玻璃"两套并存。
        backgroundColor: Colors.transparent,
        child: child,
      );

    return Material(
      color: Colors.transparent,
      child: fill
          ? DecoratedBox(
              decoration: agcGlassCard(context, radius: radius),
              child: panel,
            )
          : panel,
    );
  }
}

/// 对应 MissionPlanningGlassPanel（侧栏卡片）。扁平实色。
class AgcFlatMissionPanel extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry? padding;
  final bool showBorder;
  final double borderWidth;

  const AgcFlatMissionPanel({
    super.key,
    required this.child,
    this.borderRadius = AgcRadius.lg,
    this.margin = EdgeInsets.zero,
    this.padding,
    this.showBorder = true,
    this.borderWidth = 1,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      child: AgcFlatContainer(
        borderRadius: BorderRadius.circular(borderRadius),
        padding: padding,
        showBorder: showBorder,
        borderWidth: borderWidth,
        child: child,
      ),
    );
  }
}

/// 对应 FrostedGlassButtonBackground（小控件背景）。
class AgcFlatButton extends StatelessWidget {
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;

  const AgcFlatButton({
    super.key,
    required this.child,
    this.radius = AgcRadius.sm,
    this.padding,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final body = AgcFlatContainer(
      borderRadius: BorderRadius.circular(radius),
      padding: padding,
      showBorder: true,
      borderColor: scheme.outlineVariant.withValues(alpha: 0.75),
      backgroundColor: scheme.surfaceContainerHigh,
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
