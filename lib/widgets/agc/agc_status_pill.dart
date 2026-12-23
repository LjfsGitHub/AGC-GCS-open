import 'package:flutter/material.dart';

import '../../theme/agc_tokens.dart';

/// 连接状态胶囊（信号点 + 文案），用于 Hub 顶栏 / 设备详情 / 连接设置。
class AgcStatusPill extends StatelessWidget {
  const AgcStatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.compact = false,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool compact;

  /// 便捷构造：根据连接态自动选色。
  factory AgcStatusPill.connection({
    required String label,
    required bool connected,
    bool connecting = false,
    bool compact = false,
  }) {
    return AgcStatusPill(
      label: label,
      color: AgcStatus.connection(connected: connected, connecting: connecting),
      icon: connected ? Icons.signal_cellular_alt : Icons.signal_cellular_off,
      compact: compact,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AgcRadius.pill),
        border: Border.all(color: color.withValues(alpha: 0.62)),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.08),
            blurRadius: compact ? 8 : 12,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null)
            Icon(icon, size: compact ? 12 : 14, color: color)
          else
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: compact ? 11 : 12,
              fontWeight: AgcType.medium,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }
}
