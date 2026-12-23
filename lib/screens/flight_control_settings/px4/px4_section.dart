import 'package:flutter/material.dart';
import '../../../theme/agc_tokens.dart';
import '../../../widgets/flight_control/fc_settings_ui.dart';
import 'px4_param_tile.dart';

/// PX4 子分区卡片（对齐 ArduPilot 概况页的 `_OverviewSection`）。
///
/// AP 概况页的视觉核心不是「一行一个参数的大卡片」，而是若干紧凑子分区：
/// 28×28 图标方块 + 小标题 + 右上角状态点 + 内部信息行/磁贴。
/// PX4 页全部改用这个组件，才能与 AP 观感一致。
///
/// 参数编辑仍用 [Px4ParamTile]，但放进这里后密度与 AP 相符。
class Px4Section extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;
  final Color accent;
  final bool? status;

  /// 标题右侧附加内容（例如「已连接」标签）。
  final Widget? trailing;

  /// 内容区上下留白，默认按 AP 概况页的紧凑值。
  final EdgeInsets? padding;

  const Px4Section({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    required this.accent,
    this.status,
    this.trailing,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;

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
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                ),
                child: Icon(icon, color: accent, size: 15),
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
              if (trailing != null) trailing!,
              if (status != null)
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: status! ? AgcStatus.success : AgcStatus.danger,
                  ),
                ),
            ],
          ),
          SizedBox(height: AgcSpacing.sm),
          Padding(
            padding: padding ?? EdgeInsets.zero,
            child: child,
          ),
        ],
      ),
    );
  }
}

/// 键值信息行（AP 概况页里大量使用：左标签 + 右值）。
///
/// 与 [Px4ParamTile] 的区别：这里只读展示，用于概况摘要；
/// 需要编辑的参数用 Px4ParamTile。
class Px4InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final IconData? icon;

  const Px4InfoRow({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: scheme.onSurfaceVariant),
            const SizedBox(width: 5),
          ],
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: AgcType.caption,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: valueColor ?? scheme.onSurface,
                fontSize: AgcType.caption,
                fontWeight: AgcType.semibold,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 分区网格：按内容宽度自动 1/2/3 列，对齐 AP 概况页的排布。
class Px4SectionGrid extends StatelessWidget {
  final List<Widget> children;

  const Px4SectionGrid({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final portrait =
            MediaQuery.orientationOf(context) == Orientation.portrait;
        final cols = FcSettingsUi.columnCountForWidth(w, portrait: portrait);
        const gap = AgcSpacing.md;

        if (cols <= 1 || children.length == 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const SizedBox(height: gap),
                children[i],
              ],
            ],
          );
        }

        final rows = <Widget>[];
        for (var i = 0; i < children.length; i += cols) {
          if (i > 0) rows.add(const SizedBox(height: gap));
          final slice = children.sublist(i, (i + cols).clamp(0, children.length));
          rows.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var j = 0; j < cols; j++) ...[
                  if (j > 0) const SizedBox(width: gap),
                  Expanded(
                    child: j < slice.length ? slice[j] : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        );
      },
    );
  }
}


/// 参数分组描述：一个子分区标题 + 图标 + 强调色 + 参数名清单。
///
/// 由各 PX4 页面声明式列出分组，再用 [Px4SectionList] 统一渲染，
/// 避免每页重复 for/if 骨架。
class Px4GroupSpec {
  final String title;
  final IconData icon;
  final Color accent;
  final List<String> names;

  const Px4GroupSpec({
    required this.title,
    required this.icon,
    required this.accent,
    required this.names,
  });

  bool visibleIn(Map<String, dynamic> params) =>
      names.any((n) => params.keys.any(
            (k) => k.toString().toUpperCase() == n.toUpperCase(),
          ));
}

/// 按声明式分组渲染子分区网格（空组自动跳过）。
class Px4SectionList extends StatelessWidget {
  final List<Px4GroupSpec> groups;
  final Map<String, dynamic> parameters;
  final int mavType;
  final int autopilotType;
  final Future<bool> Function(String, double) setParameterSync;

  const Px4SectionList({
    super.key,
    required this.groups,
    required this.parameters,
    required this.mavType,
    required this.autopilotType,
    required this.setParameterSync,
  });

  @override
  Widget build(BuildContext context) {
    final visible = groups.where((g) => g.visibleIn(parameters)).toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    return Px4SectionGrid(
      children: [
        for (final g in visible)
          Px4Section(
            title: g.title,
            icon: g.icon,
            accent: g.accent,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final n in g.names)
                  Px4ParamTile(
                    paramName: n,
                    parameters: parameters,
                    mavType: mavType,
                    autopilotType: autopilotType,
                    setParameterSync: setParameterSync,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
