import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../models/mission.dart';
import '../models/mission_item.dart';
import '../config/app_theme.dart';
import '../utils/mission_i18n.dart';
import 'frosted_glass.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 任务高度确认对话框
/// 显示所有航点的高度折线图，让用户确认后再上传
class MissionAltitudeConfirmDialog extends StatelessWidget {
  final Mission mission;
  final double homeAltitude;

  const MissionAltitudeConfirmDialog({
    super.key,
    required this.mission,
    this.homeAltitude = 0.0,
  });

  /// 判断是否为导航命令（需要显示高度的命令）
  bool _isNavigationCommand(int command) {
    return command == 16 || // MAV_CMD_NAV_WAYPOINT
        command == 17 || // MAV_CMD_NAV_LOITER_UNLIM
        command == 18 || // MAV_CMD_NAV_LOITER_TURNS
        command == 19 || // MAV_CMD_NAV_LOITER_TIME
        command == 21 || // MAV_CMD_NAV_LAND
        command == 22 || // MAV_CMD_NAV_TAKEOFF
        command == 82; // MAV_CMD_NAV_SPLINE_WAYPOINT
  }

  /// 获取所有需要显示高度的航点
  List<MissionItem> _getWaypointsWithAltitude() {
    return mission.items
        .where((item) => item.seq > 0 && _isNavigationCommand(item.command))
        .toList()
      ..sort((a, b) => a.seq.compareTo(b.seq));
  }

  Widget _buildDialogSurface(
    BuildContext context, {
    required Widget child,
    double radius = 12,
    EdgeInsetsGeometry? padding,
    bool showBorder = false,
  }) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    if (isLight) {
      return Container(
        padding: padding,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(radius),
          border: showBorder
              ? Border.all(
                  color: Colors.black.withValues(alpha: 0.08), width: 1)
              : null,
        ),
        child: child,
      );
    }
    return FrostedGlassPanel(
      radius: radius,
      showBorder: showBorder,
      padding: padding,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final loc = l10n.localeName;
    String m(String zh, String en) => missionL(zh, en, loc);
    final glass = FrostedGlassTheme.of(context);
    final waypoints = _getWaypointsWithAltitude();
    final screenHeight = MediaQuery.of(context).size.height;
    final screenWidth = MediaQuery.of(context).size.width;

    if (waypoints.isEmpty) {
      return Dialog(
        backgroundColor: Colors.transparent,
        child: SizedBox(
          width: (screenWidth * 0.9).clamp(280.0, 520.0),
          child: _buildDialogSurface(
            context,
            radius: AgcRadius.md,
            showBorder: true,
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '⚠️ ${l10n.noWaypointData}',
                  style: TextStyle(
                      color: glass.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Text(
                  m(AppText.ui('任务中没有可显示高度的航点。'), 'No waypoints with altitude are available in this mission.'),
                  style: TextStyle(color: glass.textSecondary, fontSize: 14),
                ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(l10n.cancel,
                      style: TextStyle(color: glass.textPrimary)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // 计算高度范围（安全处理，避免空列表异常）
    final altitudes = waypoints.map((wp) => wp.altitude).toList();
    double minAlt = 0.0;
    double maxAlt = 0.0;
    if (altitudes.isNotEmpty) {
      minAlt = altitudes.reduce((a, b) => a < b ? a : b);
      maxAlt = altitudes.reduce((a, b) => a > b ? a : b);
    }
    final altRange = maxAlt - minAlt;
    // 如果所有航点高度相同（高度差为0），设置一个最小范围，避免图表区间为0导致错误
    final chartMin =
        (altRange > 0 ? minAlt - (altRange * 0.1).clamp(0, 50) : minAlt - 5.0);
    final chartMax =
        (altRange > 0 ? maxAlt + (altRange * 0.1).clamp(0, 50) : maxAlt + 5.0);

    // 根据屏幕高度动态调整对话框高度
    final maxDialogHeight = screenHeight * 0.85;
    final chartHeight = (screenHeight * 0.3).clamp(150.0, 250.0);

    return Dialog(
      backgroundColor: Colors.transparent,
      child: SizedBox(
        width: screenWidth * 0.9,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 600,
            maxHeight: maxDialogHeight,
          ),
          child: _buildDialogSurface(
            context,
            radius: AgcRadius.md,
            showBorder: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 标题栏
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                  decoration: BoxDecoration(
                    color: glass.buttonBackground,
                    border: Border(
                      bottom: BorderSide(
                          color: glass.panelBorder.withValues(alpha: 0.3)),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.height, color: glass.iconColor, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          m(AppText.ui('航点高度确认'), 'Waypoint Altitude Confirmation'),
                          style: TextStyle(
                            color: glass.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        icon:
                            Icon(Icons.close, color: glass.iconColor, size: 20),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => Navigator.of(context).pop(false),
                      ),
                    ],
                  ),
                ),

                // 可滚动内容区域
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // 提示文字
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text(
                            '${l10n.missionAltitudeConfirmHint}\n${m('请确认所有航点高度是否正确。', 'Please confirm all waypoint altitudes are correct.')}',
                            style: TextStyle(
                                color: glass.textSecondary, fontSize: AgcType.bodySmall),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // 统计信息（紧凑布局）
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                vertical: 8, horizontal: 12),
                            decoration: BoxDecoration(
                              color: glass.controlBackground
                                  .withValues(alpha: 0.7),
                              borderRadius: BorderRadius.circular(AgcRadius.sm),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                _buildStatItem(context, m(AppText.ui('数量'), 'Count'),
                                    waypoints.length.toString()),
                                _buildStatItem(context, m(AppText.ui('最低'), 'Min'),
                                    '${minAlt.toStringAsFixed(0)}m'),
                                _buildStatItem(context, m(AppText.ui('最高'), 'Max'),
                                    '${maxAlt.toStringAsFixed(0)}m'),
                                _buildStatItem(context, m(AppText.ui('范围'), 'Range'),
                                    '${(maxAlt - minAlt).toStringAsFixed(0)}m'),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // 折线图（固定高度，更紧凑）
                        SizedBox(
                          height: chartHeight,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: glass.controlBackground
                                    .withValues(alpha: 0.6),
                                borderRadius: BorderRadius.circular(AgcRadius.sm),
                              ),
                              child: LineChart(
                                LineChartData(
                                  gridData: FlGridData(
                                    show: true,
                                    drawVerticalLine: false,
                                    horizontalInterval:
                                        ((chartMax - chartMin) / 4).clamp(1.0,
                                            double.infinity), // 确保不为0，最小值1.0
                                    getDrawingHorizontalLine: (value) {
                                      return FlLine(
                                        color: glass.panelBorder
                                            .withValues(alpha: 0.3),
                                        strokeWidth: 1,
                                      );
                                    },
                                  ),
                                  titlesData: FlTitlesData(
                                    show: true,
                                    rightTitles: const AxisTitles(
                                      sideTitles: SideTitles(showTitles: false),
                                    ),
                                    topTitles: const AxisTitles(
                                      sideTitles: SideTitles(showTitles: false),
                                    ),
                                    bottomTitles: AxisTitles(
                                      sideTitles: SideTitles(
                                        showTitles: true,
                                        reservedSize: 20,
                                        getTitlesWidget: (value, meta) {
                                          final index = value.toInt();
                                          if (index >= 0 &&
                                              index < waypoints.length) {
                                            return Padding(
                                              padding: const EdgeInsets.only(
                                                  top: 4.0),
                                              child: Text(
                                                '${waypoints[index].seq}',
                                                style: TextStyle(
                                                  color: glass.textSecondary,
                                                  fontSize: 9,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            );
                                          }
                                          return const Text('');
                                        },
                                      ),
                                    ),
                                    leftTitles: AxisTitles(
                                      sideTitles: SideTitles(
                                        showTitles: true,
                                        reservedSize: 35,
                                        interval: ((chartMax - chartMin) / 4)
                                            .clamp(
                                                1.0,
                                                double
                                                    .infinity), // 确保不为0，最小值1.0
                                        getTitlesWidget: (value, meta) {
                                          return Text(
                                            value.toStringAsFixed(0),
                                            style: TextStyle(
                                              color: glass.textSecondary,
                                              fontSize: 9,
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                  borderData: FlBorderData(
                                    show: true,
                                    border: Border.all(
                                        color: glass.panelBorder
                                            .withValues(alpha: 0.4)),
                                  ),
                                  minX: 0,
                                  maxX: (waypoints.length - 1).toDouble(),
                                  minY: chartMin,
                                  maxY: chartMax,
                                  lineBarsData: [
                                    LineChartBarData(
                                      spots: waypoints
                                          .asMap()
                                          .entries
                                          .map((entry) {
                                        return FlSpot(entry.key.toDouble(),
                                            entry.value.altitude);
                                      }).toList(),
                                      isCurved: false,
                                      color: Colors.blue,
                                      barWidth: 2,
                                      isStrokeCapRound: true,
                                      dotData: FlDotData(
                                        show: true,
                                        getDotPainter:
                                            (spot, percent, barData, index) {
                                          return FlDotCirclePainter(
                                            radius: 3,
                                            color: Colors.blue,
                                            strokeWidth: 1.5,
                                            strokeColor: glass.panelBorder,
                                          );
                                        },
                                      ),
                                      belowBarData: BarAreaData(
                                        show: true,
                                        color:
                                            Colors.blue.withValues(alpha: 0.1),
                                      ),
                                    ),
                                  ],
                                  lineTouchData: LineTouchData(
                                    touchTooltipData: LineTouchTooltipData(
                                      tooltipBgColor: glass.controlBackground,
                                      getTooltipItems:
                                          (List<LineBarSpot> touchedSpots) {
                                        return touchedSpots
                                            .map((LineBarSpot touchedSpot) {
                                          final index = touchedSpot.x.toInt();
                                          if (index >= 0 &&
                                              index < waypoints.length) {
                                            final wp = waypoints[index];
                                            return LineTooltipItem(
                                              'WP${wp.seq}: ${wp.altitude.toStringAsFixed(1)}m',
                                              TextStyle(
                                                color: glass.textPrimary,
                                                fontWeight: FontWeight.bold,
                                                fontSize: AgcType.bodySmall,
                                              ),
                                            );
                                          }
                                          return null;
                                        }).toList();
                                      },
                                    ),
                                    enabled: true,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ),
                  ),
                ),

                // 按钮
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: Text(l10n.cancel,
                            style: TextStyle(color: glass.textSecondary)),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () => Navigator.of(context).pop(true),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blue,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 10,
                          ),
                        ),
                        child: Text(m(AppText.tr('确认上传', 'Confirm upload'), 'Confirm Upload'),
                            style: const TextStyle(fontSize: 14)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatItem(BuildContext context, String label, String value) {
    final glass = FrostedGlassTheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: AgcType.micro,
            color: glass.textSecondary.withValues(alpha: 0.8),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: AgcType.bodySmall,
            fontWeight: FontWeight.bold,
            color: Colors.blue,
          ),
        ),
      ],
    );
  }
}
