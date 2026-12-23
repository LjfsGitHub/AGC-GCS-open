import 'package:flutter/material.dart';

import '../../theme/agc_tokens.dart';

class AgcSegment<T> {
  const AgcSegment({required this.value, required this.label, this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

/// 扁平分段控件（替换各页自写 segmented control）。
class AgcSegmentedControl<T> extends StatelessWidget {
  const AgcSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.accentColor,
  });

  final List<AgcSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = accentColor ?? scheme.primary;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: segments.map((seg) {
          final isSelected = seg.value == selected;
          return Expanded(
            child: Material(
              color: isSelected ? accent : Colors.transparent,
              borderRadius: BorderRadius.circular(AgcRadius.sm),
              child: InkWell(
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                onTap: () => onChanged(seg.value),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (seg.icon != null) ...[
                        Icon(
                          seg.icon,
                          size: 16,
                          color: isSelected
                              ? Colors.white
                              : scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          seg.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: AgcType.label,
                            fontWeight:
                                isSelected ? AgcType.medium : AgcType.regular,
                            color: isSelected ? Colors.white : scheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
