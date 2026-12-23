import 'package:flutter/material.dart';

import '../../theme/agc_tokens.dart';

/// 统一表单行的左侧图标 badge（与 AgcSettingsTile 一致）。
class _LeadingBadge extends StatelessWidget {
  const _LeadingBadge({required this.icon, required this.accent});

  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AgcPalette.badgeBackground(accent),
        borderRadius: BorderRadius.circular(AgcRadius.badge),
      ),
      child: Icon(icon, size: 22, color: accent),
    );
  }
}

class _TitleBlock extends StatelessWidget {
  const _TitleBlock({required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context)
              .textTheme
              .bodyLarge
              ?.copyWith(color: scheme.onSurface),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(
            subtitle!,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}

/// 开关行：标题/副标题 + 右侧 Switch。
class AgcSwitchTile extends StatelessWidget {
  const AgcSwitchTile({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.icon,
    this.accentColor,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? accentColor;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = accentColor ?? scheme.primary;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AgcSpacing.lg,
            vertical: AgcSpacing.md,
          ),
          child: Row(
            children: [
              if (icon != null) ...[
                _LeadingBadge(icon: icon!, accent: accent),
                const SizedBox(width: AgcSpacing.md),
              ],
              Expanded(child: _TitleBlock(title: title, subtitle: subtitle)),
              // 挡住外层 InkWell，避免点开关时 onTap + onChanged 各走一次。
              GestureDetector(
                onTap: () {},
                child: Switch(value: value, onChanged: onChanged),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 滑块行：标题 + 当前值，下方整行滑块。
class AgcSliderTile extends StatelessWidget {
  const AgcSliderTile({
    super.key,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.divisions,
    this.valueLabel,
    this.icon,
    this.accentColor,
  });

  final String title;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final String? valueLabel;
  final IconData? icon;
  final Color? accentColor;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = accentColor ?? scheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AgcSpacing.lg,
        vertical: AgcSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                _LeadingBadge(icon: icon!, accent: accent),
                const SizedBox(width: AgcSpacing.md),
              ],
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context)
                      .textTheme
                      .bodyLarge
                      ?.copyWith(color: scheme.onSurface),
                ),
              ),
              Text(
                valueLabel ?? value.toStringAsFixed(0),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: accent,
                      fontWeight: AgcType.medium,
                    ),
              ),
            ],
          ),
          Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            activeColor: accent,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

/// 步进行：标题 + [-] 值 [+]。
class AgcStepperTile extends StatelessWidget {
  const AgcStepperTile({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.min,
    this.max,
    this.step = 1,
    this.unit,
    this.icon,
    this.accentColor,
  });

  final String title;
  final String? subtitle;
  final int value;
  final int? min;
  final int? max;
  final int step;
  final String? unit;
  final IconData? icon;
  final Color? accentColor;
  final ValueChanged<int>? onChanged;

  bool get _canDec => min == null || value - step >= min!;
  bool get _canInc => max == null || value + step <= max!;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = accentColor ?? scheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AgcSpacing.lg,
        vertical: AgcSpacing.sm,
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            _LeadingBadge(icon: icon!, accent: accent),
            const SizedBox(width: AgcSpacing.md),
          ],
          Expanded(child: _TitleBlock(title: title, subtitle: subtitle)),
          IconButton(
            icon: const Icon(Icons.remove_circle_outline),
            color: accent,
            onPressed: (onChanged != null && _canDec)
                ? () => onChanged!(value - step)
                : null,
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44),
            child: Text(
              unit == null ? '$value' : '$value $unit',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    fontWeight: AgcType.medium,
                    color: scheme.onSurface,
                  ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add_circle_outline),
            color: accent,
            onPressed: (onChanged != null && _canInc)
                ? () => onChanged!(value + step)
                : null,
          ),
        ],
      ),
    );
  }
}

/// 下拉行：标题/副标题 + 右侧当前值 + 下拉箭头，点击弹出选项。
class AgcDropdownTile<T> extends StatelessWidget {
  const AgcDropdownTile({
    super.key,
    required this.title,
    required this.value,
    required this.items,
    required this.onChanged,
    this.subtitle,
    this.icon,
    this.accentColor,
    this.valueLabel,
  });

  final String title;
  final String? subtitle;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final IconData? icon;
  final Color? accentColor;

  /// 自定义当前值展示文本（不传则用 DropdownButton 自身渲染）。
  final String? valueLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = accentColor ?? scheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AgcSpacing.lg,
        vertical: AgcSpacing.sm,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // DropdownButton 默认按「最长选项」撑开，遇到 `COM21 (AET-U7)` 这种
          // 长设备名会把左侧标题挤到 0 宽（"端口"只剩一个字）并整体溢出。
          // 这里给它一个上限（不超过可用宽度的 52%），并把选中值省略号化。
          final maxDropdownWidth = (constraints.maxWidth * 0.52).clamp(
            96.0,
            double.infinity,
          );
          return Row(
            children: [
              if (icon != null) ...[
                _LeadingBadge(icon: icon!, accent: accent),
                const SizedBox(width: AgcSpacing.md),
              ],
              Expanded(child: _TitleBlock(title: title, subtitle: subtitle)),
              const SizedBox(width: AgcSpacing.sm),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxDropdownWidth),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<T>(
                    value: value,
                    items: items,
                    onChanged: onChanged,
                    // 填满约束宽度后，选中值才会按 ellipsis 截断而不是撑破行
                    isExpanded: true,
                    isDense: true,
                    borderRadius: BorderRadius.circular(AgcRadius.md),
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(color: scheme.onSurface),
                    // 选中态单独渲染：右对齐 + 单行省略；展开的菜单仍显示全称
                    selectedItemBuilder: (context) => <Widget>[
                      for (final item in items)
                        Align(
                          alignment: Alignment.centerRight,
                          child: _ellipsizeTileValue(item.child),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// 把选项里显式的 Text 复制成「单行省略」版本，其它 widget 原样返回。
  static Widget _ellipsizeTileValue(Widget child) {
    if (child is Text) {
      return Text(
        child.data ?? '',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.right,
        style: child.style,
      );
    }
    return child;
  }
}
