import 'package:flutter/material.dart';

import '../../theme/agc_tokens.dart';

/// M3 分组卡片：实色 surface + 细边框，无毛玻璃。
class AgcSettingsSection extends StatelessWidget {
  const AgcSettingsSection({
    super.key,
    required this.title,
    required this.children,
    this.accentColor,
    this.subtitle,
  });

  final String title;
  final List<Widget> children;
  final Color? accentColor;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = accentColor ?? scheme.primary;

    return Padding(
      padding: const EdgeInsets.only(bottom: AgcSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding:
                const EdgeInsets.fromLTRB(4, AgcSpacing.sm, 4, AgcSpacing.sm),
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              color: accent,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          Card(
            elevation: 0,
            margin: EdgeInsets.zero,
            // 与首页主卡/教程卡同一套玻璃：白霜底 + 亮边
            // 和 agcGlassCard 同一档透明度，否则分组卡会明显比其它卡更白
            color: Theme.of(context).brightness == Brightness.light
                ? const Color(0x70FFFFFF)
                : Colors.white.withValues(alpha: 0.10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AgcRadius.lg),
              // 浅色用深色发丝边，否则白边压在白卡上看不见，卡片会散成一片
              side: BorderSide(color: agcGlassEdge(context)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: _intersperseDividers(children, scheme.outlineVariant),
            ),
          ),
        ],
      ),
    );
  }

  static List<Widget> _intersperseDividers(
    List<Widget> children,
    Color dividerColor,
  ) {
    if (children.isEmpty) return children;
    final result = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      result.add(children[i]);
      if (i < children.length - 1) {
        result.add(Divider(height: 1, color: dividerColor));
      }
    }
    return result;
  }
}
