import 'package:flutter/material.dart';

import 'agc_glyph.dart';

/// AgcSettingsTile 的 trailing 便捷件：当前值文本 + 右箭头。
class AgcTileValue extends StatelessWidget {
  const AgcTileValue({super.key, required this.value, this.showChevron = true});

  final String value;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
          ),
        ),
        if (showChevron) ...[
          const SizedBox(width: 4),
          AgcGlyphIcon(
              glyph: AgcGlyph.chevron,
              size: 20,
              color: scheme.onSurfaceVariant),
        ],
      ],
    );
  }
}
