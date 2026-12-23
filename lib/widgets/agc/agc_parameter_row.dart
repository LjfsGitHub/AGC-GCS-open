import 'package:flutter/material.dart';

import '../../theme/agc_tokens.dart';

/// 扁平参数行：参数名 + 说明 + 当前值/编辑控件 + 单位 + 改动高亮。
///
/// trailing 由调用方传入对应的编辑控件（输入框 / 下拉 / 开关）。
class AgcParameterRow extends StatelessWidget {
  const AgcParameterRow({
    super.key,
    required this.name,
    this.description,
    this.value,
    this.unit,
    this.trailing,
    this.changed = false,
    this.onTap,
  });

  final String name;
  final String? description;

  /// 只读展示值（当未提供 [trailing] 编辑控件时显示）。
  final String? value;
  final String? unit;
  final Widget? trailing;

  /// 是否相对已写入值发生改动（高亮黄色提示）。
  final bool changed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: changed
          ? AgcStatus.warning.withValues(alpha: 0.10)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AgcSpacing.lg,
            vertical: AgcSpacing.sm + 2,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (changed)
                Container(
                  width: 3,
                  height: 32,
                  margin: const EdgeInsets.only(right: AgcSpacing.sm),
                  decoration: BoxDecoration(
                    color: AgcStatus.warning,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: scheme.onSurface,
                            fontWeight: AgcType.medium,
                          ),
                    ),
                    if (description != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        description!,
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AgcSpacing.md),
              if (trailing != null)
                trailing!
              else if (value != null)
                Text(
                  unit == null ? value! : '${value!} $unit',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: scheme.primary,
                        fontWeight: AgcType.medium,
                      ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
