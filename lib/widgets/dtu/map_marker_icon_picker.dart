import 'package:flutter/material.dart';

import '../../models/map_marker_type.dart';
import '../map_marker_type_icon.dart';
import '../../utils/app_text.dart';
import '../../theme/agc_tokens.dart';

/// 车 / 船 / 固定翼 / 多旋翼 标记选择器。
class MapMarkerIconPicker extends StatelessWidget {
  final MapMarkerType selected;
  final ValueChanged<MapMarkerType> onChanged;
  final bool compact;

  const MapMarkerIconPicker({
    super.key,
    required this.selected,
    required this.onChanged,
    this.compact = false,
  });

  static final _labels = {
    MapMarkerType.fixedWing: AppText.ui('固定翼'),
    MapMarkerType.multirotor: AppText.ui('多旋翼'),
    MapMarkerType.car: AppText.ui('车'),
    MapMarkerType.boat: AppText.ui('船'),
  };

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: MapMarkerType.values.map((t) {
          final active = t == selected;
          return ChoiceChip(
            label: MapMarkerTypeIcon(type: t, size: 22),
            selected: active,
            onSelected: (_) => onChanged(t),
          );
        }).toList(),
      );
    }
    return Row(
      children: MapMarkerType.values.map((t) {
        final active = t == selected;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Material(
              color: active
                  ? Theme.of(context).colorScheme.primaryContainer
                  : Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(AgcRadius.sm),
              child: InkWell(
                onTap: () => onChanged(t),
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Opacity(
                        opacity: active ? 1 : 0.55,
                        child: MapMarkerTypeIcon(type: t, size: 28),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _labels[t] ?? '',
                        style: TextStyle(
                          fontSize: 11,
                          color: active
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
