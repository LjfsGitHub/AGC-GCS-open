import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 电池实时数据展示卡片
/// 展示电池电压、电流、剩余电量，参考竞品橙色大数风格
class BatteryRealtimeCard extends StatelessWidget {
  final double? batteryVoltage; // 电压 (V)
  final double? current; // 电流 (A)
  final int? batteryRemaining; // 剩余电量 (%)
  final bool isLoading;

  const BatteryRealtimeCard({
    super.key,
    this.batteryVoltage,
    this.current,
    this.batteryRemaining,
    this.isLoading = false,
  });

  String _t(BuildContext context,
        {required String zh, required String en}) =>
    AppText.pick(context, zh: zh, en: en);

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: glass.panelBackground,
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: glass.panelBorder.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 标题
          Row(
            children: [
              Icon(
                Icons.show_chart,
                color: Colors.orange,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(
                _t(context, zh: '实时数据', en: 'Realtime'),
                style: TextStyle(
                  color: glass.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (isLoading) ...[
                const SizedBox(width: 8),
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: glass.textSecondary,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),

          // 三列数据展示
          Row(
            children: [
              // 电池电压
              Expanded(
                child: _buildDataItem(
                  context: context,
                  label: _t(context, zh: '电池电压', en: 'Battery voltage'),
                  value: batteryVoltage,
                  unit: 'V',
                  icon: Icons.battery_charging_full,
                ),
              ),
              // 电流
              Expanded(
                child: _buildDataItem(
                  context: context,
                  label: _t(context, zh: '电流', en: 'Current'),
                  value: current,
                  unit: 'A',
                  icon: Icons.electric_bolt,
                ),
              ),
              // 剩余电量
              Expanded(
                child: _buildBatteryPercentageItem(
                  context: context,
                  label: _t(context, zh: '剩余电量', en: 'Battery remaining'),
                  percentage: batteryRemaining,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 构建数值型数据项（电压/电流）
  Widget _buildDataItem({
    required BuildContext context,
    required String label,
    required double? value,
    required String unit,
    required IconData icon,
  }) {
    final glass = FrostedGlassTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 标签
        Row(
          children: [
            Icon(
              icon,
              color: glass.textSecondary,
              size: 14,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: glass.textSecondary,
                fontSize: AgcType.bodySmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        // 数值（橙色大数）
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              value != null ? value.toStringAsFixed(2) : '--.--',
              style: TextStyle(
                color: value != null ? Colors.orange : glass.textSecondary,
                fontSize: 20,
                fontWeight: FontWeight.bold,
                fontFeatures: const [FontFeature.tabularFigures()], // 等宽数字，防止抖动
              ),
            ),
            const SizedBox(width: 4),
            Text(
              unit.toUpperCase(),
              style: TextStyle(
                color: glass.textSecondary,
                fontSize: AgcType.bodySmall,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// 构建电量百分比项（带进度条）
  Widget _buildBatteryPercentageItem({
    required BuildContext context,
    required String label,
    required int? percentage,
  }) {
    final glass = FrostedGlassTheme.of(context);

    // 计算进度条颜色
    Color progressColor;
    if (percentage == null) {
      progressColor = glass.textSecondary;
    } else if (percentage > 30) {
      progressColor = Colors.green;
    } else if (percentage > 10) {
      progressColor = Colors.orange;
    } else {
      progressColor = Colors.red;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 标签
        Row(
          children: [
            Icon(
              Icons.battery_full,
              color: glass.textSecondary,
              size: 14,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: glass.textSecondary,
                fontSize: AgcType.bodySmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        // 百分比数值
        Text(
          percentage != null ? '$percentage%' : '--%',
          style: TextStyle(
            color: percentage != null ? progressColor : glass.textSecondary,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        // 进度条
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: percentage != null ? percentage / 100 : 0,
            backgroundColor: glass.dividerColor,
            valueColor: AlwaysStoppedAnimation<Color>(progressColor),
            minHeight: 6,
          ),
        ),
      ],
    );
  }
}
