import 'package:flutter/material.dart';

import '../../services/overview_health_evaluator.dart';
import '../../theme/agc_tokens.dart';

/// 概况健康状态图例（正常 / 故障 / 未启用）。
class AgcHealthStatusLegend extends StatelessWidget {
  const AgcHealthStatusLegend({
    super.key,
    required this.okLabel,
    required this.faultLabel,
    required this.disabledLabel,
  });

  final String okLabel;
  final String faultLabel;
  final String disabledLabel;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _LegendDot(color: AgcStatus.success, label: okLabel),
        const SizedBox(width: 10),
        _LegendDot(color: AgcStatus.danger, label: faultLabel),
        const SizedBox(width: 10),
        _LegendDot(color: AgcStatus.neutral, label: disabledLabel),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

/// 概况页健康状态芯片（附图1风格）。
class AgcHealthStatusChip extends StatelessWidget {
  const AgcHealthStatusChip({
    super.key,
    required this.item,
    this.onTap,
  });

  final OverviewHealthItem item;
  final VoidCallback? onTap;

  Color _colorForLevel(OverviewHealthLevel level) {
    switch (level) {
      case OverviewHealthLevel.ok:
        return AgcStatus.success;
      case OverviewHealthLevel.fault:
        return AgcStatus.danger;
      case OverviewHealthLevel.disabled:
        return AgcStatus.neutral;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _colorForLevel(item.level);
    final showInfo = item.level == OverviewHealthLevel.fault &&
        (item.detail != null && item.detail!.isNotEmpty);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AgcRadius.badge),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(AgcRadius.badge),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(
                item.label,
                style: TextStyle(
                  color: color,
                  fontSize: AgcType.bodySmall,
                  fontWeight: AgcType.medium,
                ),
              ),
              if (showInfo) ...[
                const SizedBox(width: 4),
                Icon(
                  Icons.info_outline,
                  size: 14,
                  color: color,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
