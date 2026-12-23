import 'package:flutter/material.dart';

import '../../config/mobile_layout_tokens.dart';

enum ParameterEditorType { number, toggle, options, custom }

class ParameterTile extends StatelessWidget {
  const ParameterTile({
    super.key,
    required this.label,
    this.description,
    this.unit,
    this.dirty = false,
    this.valid = true,
    required this.child,
  });

  final String label;
  final String? description;
  final String? unit;
  final bool dirty;
  final bool valid;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: MobileLayoutTokens.sectionGap),
      padding: const EdgeInsets.all(MobileLayoutTokens.compactPadding),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: valid
              ? theme.colorScheme.outline.withValues(alpha: 0.25)
              : theme.colorScheme.error.withValues(alpha: 0.55),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: MobileLayoutTokens.minHeadlineFontSize,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (unit != null && unit!.isNotEmpty)
                Text(
                  unit!,
                  style: theme.textTheme.bodySmall,
                ),
              if (dirty)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Icon(
                    Icons.fiber_manual_record,
                    size: 10,
                    color: theme.colorScheme.primary,
                  ),
                ),
            ],
          ),
          if (description != null && description!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                description!,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: MobileLayoutTokens.minBodyFontSize,
                ),
              ),
            ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}
