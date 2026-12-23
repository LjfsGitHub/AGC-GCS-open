import 'package:flutter/material.dart';

import '../../config/app_breakpoints.dart';
import '../../theme/agc_tokens.dart';

/// 飞控设置子页统一 UI 基建（section 卡片 / 子区块 / 说明条 / 响应式网格）。
class FcSettingsUi {
  FcSettingsUi._();

  static BoxDecoration sectionDecoration(BuildContext context) =>
      AgcSurface.sectionCard(context);

  static BoxDecoration subSectionDecoration(
    BuildContext context,
    Color accent,
  ) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    return BoxDecoration(
      color: accent.withValues(alpha: isLight ? 0.06 : 0.08),
      borderRadius: BorderRadius.circular(AgcRadius.md),
      border: Border.all(color: accent.withValues(alpha: 0.28)),
    );
  }

  /// 竖屏或内容区偏窄（飞控设置常为侧栏+内容分栏，应用约束宽度而非全屏宽度）。
  static bool isLayoutNarrow(
    BuildContext context, {
    double? maxWidth,
    double breakpoint = 520,
  }) {
    final mq = MediaQuery.of(context);
    if (mq.orientation == Orientation.portrait) return true;
    return (maxWidth ?? mq.size.width) < breakpoint;
  }

  /// 根据内容区宽度计算列数（竖屏强制单列）。
  static int columnCountForWidth(
    double maxWidth, {
    bool portrait = false,
  }) {
    if (portrait || maxWidth < 400) return 1;
    if (maxWidth >= 720) return 3;
    if (maxWidth >= 400) return 2;
    return 1;
  }

  static int columnCountForContext(
    BuildContext context, {
    double? maxWidth,
  }) {
    final mq = MediaQuery.of(context);
    return columnCountForWidth(
      maxWidth ?? mq.size.width,
      portrait: mq.orientation == Orientation.portrait,
    );
  }

  /// PID / 快速设置等参数卡片网格：竖屏最多 2 列，窄内容区最多 2 列。
  static int itemsPerRowForWidth(
    double maxWidth,
    BuildContext context, {
    int maxItems = 4,
  }) {
    final portrait = MediaQuery.orientationOf(context) == Orientation.portrait;
    final narrow = portrait || maxWidth < AppBreakpoints.phone;

    if (narrow) {
      return (maxWidth < 400 ? 1 : 2).clamp(1, maxItems);
    }
    if (maxWidth < 480) return 1;
    if (maxWidth < 600) return 2.clamp(1, maxItems);
    if (maxWidth < 900) return 3.clamp(1, maxItems);
    return maxItems.clamp(1, 4);
  }

  /// @deprecated 优先使用 [isLayoutNarrow]（含竖屏判断）。
  static bool isNarrowWidth(double maxWidth) => maxWidth < 520;
}

/// 飞控设置子页：默认隐藏与侧栏/Tab 重复的 section 大标题以节省高度。
/// 页内子区块需保留标题时传 [FcSettingsSectionCard.showTitle] / [FcSettingsSectionTitle.showTitle] = true。
class FcSettingsUiScope extends InheritedWidget {
  const FcSettingsUiScope({
    super.key,
    required this.hideSectionTitles,
    required super.child,
  });

  final bool hideSectionTitles;

  static bool hideSectionTitlesOf(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<FcSettingsUiScope>()
            ?.hideSectionTitles ??
        false;
  }

  @override
  bool updateShouldNotify(FcSettingsUiScope oldWidget) =>
      hideSectionTitles != oldWidget.hideSectionTitles;
}

/// 外层 section 卡片：AgcSurface.sectionCard + 图标标题 + 内容。
class FcSettingsSectionCard extends StatelessWidget {
  const FcSettingsSectionCard({
    super.key,
    required this.title,
    required this.children,
    this.icon,
    this.accentColor,
    this.subtitle,
    this.padding,
    this.margin,
    this.titleTrailing,
    this.showTitle,
  });

  final String title;
  final List<Widget> children;
  final IconData? icon;
  final Color? accentColor;
  final String? subtitle;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Widget? titleTrailing;

  /// null：跟随 [FcSettingsUiScope]；true/false：显式控制是否显示标题行。
  final bool? showTitle;

  bool _effectiveShowTitle(BuildContext context) {
    if (showTitle != null) return showTitle!;
    return !FcSettingsUiScope.hideSectionTitlesOf(context);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = accentColor ?? scheme.primary;
    final narrow = FcSettingsUi.isLayoutNarrow(context);
    final effectiveShowTitle = _effectiveShowTitle(context);

    return Container(
      width: double.infinity,
      margin: margin ?? const EdgeInsets.only(bottom: AgcSpacing.md),
      padding: padding ??
          EdgeInsets.all(effectiveShowTitle ? AgcSpacing.lg : AgcSpacing.md),
      decoration: FcSettingsUi.sectionDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (effectiveShowTitle) ...[
            FcSettingsSectionTitle(
              title: title,
              icon: icon,
              accentColor: accent,
              subtitle: subtitle,
              compact: narrow,
              trailing: titleTrailing,
              showTitle: true,
            ),
            SizedBox(height: narrow ? AgcSpacing.sm : AgcSpacing.md),
          ] else if (titleTrailing != null) ...[
            Align(
              alignment: Alignment.centerRight,
              child: titleTrailing!,
            ),
            const SizedBox(height: AgcSpacing.sm),
          ],
          ...children,
        ],
      ),
    );
  }
}

/// Section 标题行（图标容器 + 标题 + 可选副标题）。
class FcSettingsSectionTitle extends StatelessWidget {
  const FcSettingsSectionTitle({
    super.key,
    required this.title,
    this.icon,
    this.accentColor,
    this.subtitle,
    this.compact = false,
    this.trailing,
    this.titleFontSize,
    this.showTitle,
  });

  final String title;
  final IconData? icon;
  final Color? accentColor;
  final String? subtitle;
  final bool compact;
  final Widget? trailing;
  final double? titleFontSize;
  final bool? showTitle;

  @override
  Widget build(BuildContext context) {
    final effectiveShowTitle =
        showTitle ?? !FcSettingsUiScope.hideSectionTitlesOf(context);
    if (!effectiveShowTitle) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    final accent = accentColor ?? scheme.primary;
    final boxSize = compact ? 30.0 : 32.0;
    final iconSize = compact ? 16.0 : 18.0;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[
          Container(
            width: boxSize,
            height: boxSize,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AgcRadius.sm),
            ),
            child: Icon(icon, size: iconSize, color: accent),
          ),
          SizedBox(width: compact ? AgcSpacing.sm : 10),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: titleFontSize ?? (compact ? 14 : 16),
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: AgcType.label,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// 嵌套子区块（GCS / AFS / 低位保护等）。
class FcSettingsSubSection extends StatelessWidget {
  const FcSettingsSubSection({
    super.key,
    required this.accent,
    required this.child,
    this.title,
    this.padding,
    this.margin,
  });

  final Color accent;
  final Widget child;
  final String? title;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final narrow = FcSettingsUi.isLayoutNarrow(context);
    return Container(
      width: double.infinity,
      margin: margin,
      padding: padding ?? EdgeInsets.all(narrow ? AgcSpacing.sm : 10),
      decoration: FcSettingsUi.subSectionDecoration(context, accent),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null) ...[
            Text(
              title!,
              style: TextStyle(
                color: accent,
                fontSize: AgcType.label,
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(height: narrow ? 6 : AgcSpacing.sm),
          ],
          child,
        ],
      ),
    );
  }
}

/// 说明 / 警告 / 未连接信息条。
class FcSettingsInfoBanner extends StatelessWidget {
  const FcSettingsInfoBanner({
    super.key,
    required this.message,
    this.icon = Icons.info_outline,
    this.accent,
  });

  final String message;
  final IconData icon;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = accent ?? scheme.onSurfaceVariant;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AgcSpacing.md),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: AgcSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: AgcType.label,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 响应式字段网格（1/2/3 列）。
class FcSettingsResponsiveGrid extends StatelessWidget {
  const FcSettingsResponsiveGrid({
    super.key,
    required this.fields,
    this.maxWidth,
    this.spacing,
    this.runSpacing,
  });

  final List<Widget> fields;
  final double? maxWidth;
  final double? spacing;
  final double? runSpacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = maxWidth ?? constraints.maxWidth;
        final portrait =
            MediaQuery.orientationOf(context) == Orientation.portrait;
        final cols = FcSettingsUi.columnCountForWidth(w, portrait: portrait);
        final gap = spacing ?? (cols >= 3 ? 12.0 : 8.0);
        final rowGap =
            runSpacing ?? (FcSettingsUi.isLayoutNarrow(context, maxWidth: w) ? 6.0 : 8.0);

        if (cols == 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < fields.length; i++) ...[
                if (i > 0) SizedBox(height: rowGap),
                fields[i],
              ],
            ],
          );
        }

        if (cols == 2) {
          final rows = <Widget>[];
          for (var i = 0; i < fields.length; i += 2) {
            if (i > 0) rows.add(SizedBox(height: rowGap));
            rows.add(
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: fields[i]),
                  if (i + 1 < fields.length) ...[
                    SizedBox(width: gap),
                    Expanded(child: fields[i + 1]),
                  ] else
                    const Spacer(),
                ],
              ),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: rows,
          );
        }

        const padH = 12.0;
        final inner = w - padH * 2;
        final itemW = (inner - gap * 2) / 3;
        return Wrap(
          spacing: gap,
          runSpacing: rowGap,
          children: [
            for (final field in fields) SizedBox(width: itemW, child: field),
          ],
        );
      },
    );
  }
}

/// 状态/指标小卡片（对齐 RTK 状态监控）。
class FcSettingsMetricTile extends StatelessWidget {
  const FcSettingsMetricTile({
    super.key,
    required this.label,
    required this.value,
    this.width = 116,
  });

  final String label;
  final String value;
  final double width;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(
        horizontal: AgcSpacing.sm + 2,
        vertical: AgcSpacing.sm,
      ),
      decoration: AgcSurface.inputCard(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: AgcType.caption,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: AgcType.body,
              fontWeight: AgcType.semibold,
            ),
          ),
        ],
      ),
    );
  }
}

/// 仅装饰 + padding 的 section 容器（PID/快速设置大量 Container 包裹场景）。
class FcSettingsSectionContainer extends StatelessWidget {
  const FcSettingsSectionContainer({
    super.key,
    required this.child,
    this.padding,
    this.margin,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: margin ?? const EdgeInsets.only(bottom: AgcSpacing.md),
      padding: padding ?? const EdgeInsets.all(AgcSpacing.lg),
      decoration: FcSettingsUi.sectionDecoration(context),
      child: child,
    );
  }
}

/// 多段主内容：竖屏/窄内容区纵向排列，宽屏横向并排。
class FcSettingsResponsiveRow extends StatelessWidget {
  const FcSettingsResponsiveRow({
    super.key,
    required this.children,
    this.spacing = 12,
    this.runSpacing,
    this.breakpoint = 520,
    this.crossAxisAlignment = CrossAxisAlignment.start,
  });

  final List<Widget> children;
  final double spacing;
  final double? runSpacing;
  final double breakpoint;
  final CrossAxisAlignment crossAxisAlignment;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = FcSettingsUi.isLayoutNarrow(
          context,
          maxWidth: constraints.maxWidth,
          breakpoint: breakpoint,
        );
        final gap = runSpacing ?? spacing;

        if (narrow || children.length <= 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) SizedBox(height: gap),
                children[i],
              ],
            ],
          );
        }

        return Row(
          crossAxisAlignment: crossAxisAlignment,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) SizedBox(width: spacing),
              Expanded(child: children[i]),
            ],
          ],
        );
      },
    );
  }
}

/// 概览页子分区卡片：浅色底 + 细分割线 + 图标标题 + 状态点。
/// 与 [FcSettingsSectionCard] 区别：这是**嵌套在概览设备详情区**的内部卡片，
/// 不带外层 sectionCard 的大描边，视觉更轻。
class FcSettingsOverviewSection extends StatelessWidget {
  const FcSettingsOverviewSection({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.accent,
    this.status,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final Color? accent;
  final bool? status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final accentColor = accent ?? scheme.primary;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AgcSpacing.md),
      decoration: BoxDecoration(
        color: isLight
            ? AgcSurface.carbon(context)
            : AgcSurface.panelElevated(context),
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(
          color: AgcSurface.line(context).withValues(alpha: isLight ? 0.85 : 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                ),
                child: Icon(icon, color: accentColor, size: 15),
              ),
              const SizedBox(width: AgcSpacing.sm),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: AgcType.label,
                    fontWeight: AgcType.semibold,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              if (status != null)
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: status! ? AgcStatus.success : AgcStatus.danger,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AgcSpacing.sm),
            child: Divider(
              height: 1,
              color: AgcSurface.line(context).withValues(alpha: 0.7),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// 概览页信息行：标签 + 值，可选状态色。
class FcSettingsOverviewItem extends StatelessWidget {
  const FcSettingsOverviewItem({
    super.key,
    required this.label,
    required this.value,
    this.isReady,
    this.maxLines = 2,
  });

  final String label;
  final String value;
  final bool? isReady;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Color valueColor;
    if (isReady == null) {
      valueColor = scheme.onSurface;
    } else if (isReady!) {
      valueColor = AgcStatus.success;
    } else {
      valueColor = AgcStatus.warning;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AgcSpacing.xs + 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: AgcType.caption,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              color: valueColor,
              fontSize: AgcType.label,
              fontWeight: isReady == false
                  ? AgcType.semibold
                  : AgcType.medium,
              height: 1.35,
            ),
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
