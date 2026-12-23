import 'package:flutter/material.dart';

import '../../theme/agc_tokens.dart';

/// 分组标题头（彩色小方块 + 标题），用于非 Card 包裹的分组场景。
class AgcSectionHeader extends StatelessWidget {
  const AgcSectionHeader({
    super.key,
    required this.title,
    this.accentColor,
    this.trailing,
  });

  final String title;
  final Color? accentColor;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = accentColor ?? scheme.primary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, AgcSpacing.sm, 4, AgcSpacing.sm),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: AgcSpacing.sm),
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: accent,
                    fontWeight: AgcType.medium,
                  ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
