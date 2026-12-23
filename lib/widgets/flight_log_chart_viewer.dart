import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../models/flight_log_entry.dart';
import '../models/flight_log_parameter_config.dart';
import '../theme/agc_tokens.dart';

/// 飞行日志折线图查看器
/// 全屏（或路由内）显示选中参数的时间序列折线图
class FlightLogChartViewer extends StatelessWidget {
  final List<FlightLogEntry> entries;
  final Set<String> chartParameterIds;

  const FlightLogChartViewer({
    super.key,
    required this.entries,
    required this.chartParameterIds,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (entries.isEmpty || chartParameterIds.isEmpty) {
      return Material(
        color: scheme.surface,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              chartParameterIds.isEmpty
                  ? 'Please select parameters to display'
                  : 'No data available',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
        ),
      );
    }

    // 提取图表数据
    final chartData = _extractChartData(entries, chartParameterIds);
    if (chartData.isEmpty) {
      return Material(
        color: scheme.surface,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('No data available',
                style: TextStyle(color: scheme.onSurfaceVariant)),
          ),
        ),
      );
    }

    // 计算时间范围（秒）
    final maxTime = entries.isNotEmpty
        ? (entries.last.timestamp - entries.first.timestamp) / 1000.0
        : 0.0;

    // 计算Y轴范围
    final yRange = _calculateYRange(chartData);

    return Material(
      color: scheme.surface,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 标题栏
              Row(
                children: [
                  Text(
                    'Parameter Chart',
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: Icon(Icons.close, color: scheme.onSurface),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // 图例
              _buildLegend(context, chartData.keys.toList()),
              const SizedBox(height: 16),
              // 折线图
              Expanded(
                child: LineChart(
                  LineChartData(
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      horizontalInterval: (yRange.max - yRange.min) / 5,
                      getDrawingHorizontalLine: (value) {
                        return FlLine(
                          color: scheme.outlineVariant,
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
                          reservedSize: 30,
                          interval: maxTime / 5,
                          getTitlesWidget: (value, meta) {
                            return Text(
                              '${value.toStringAsFixed(0)}s',
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: AgcType.micro,
                              ),
                            );
                          },
                        ),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 50,
                          interval: (yRange.max - yRange.min) / 5,
                          getTitlesWidget: (value, meta) {
                            return Text(
                              value.toStringAsFixed(1),
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: AgcType.micro,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    borderData: FlBorderData(
                      show: true,
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    minX: 0,
                    maxX: maxTime,
                    minY: yRange.min,
                    maxY: yRange.max,
                    lineBarsData: chartData.entries
                        .map((entry) {
                          final param =
                              FlightLogParameterConfig.getParameterById(
                                  entry.key);
                          if (param == null) return null;

                          return LineChartBarData(
                            spots: entry.value,
                            isCurved: false,
                            color: param.chartColor,
                            barWidth: 2,
                            isStrokeCapRound: true,
                            dotData: const FlDotData(show: false),
                            belowBarData: BarAreaData(
                              show: false,
                            ),
                          );
                        })
                        .whereType<LineChartBarData>()
                        .toList(),
                    lineTouchData: LineTouchData(
                      touchTooltipData: LineTouchTooltipData(
                        getTooltipItems: (List<LineBarSpot> touchedSpots) {
                          return touchedSpots
                              .map((LineBarSpot touchedSpot) {
                                final param =
                                    FlightLogParameterConfig.getParameterById(
                                  chartData.keys
                                      .elementAt(touchedSpot.barIndex),
                                );
                                if (param == null) return null;

                                return LineTooltipItem(
                                  '${param.name}: ${touchedSpot.y.toStringAsFixed(2)}${param.unit != null ? ' ${param.unit}' : ''}\nTime: ${touchedSpot.x.toStringAsFixed(1)}s',
                                  TextStyle(
                                    color: scheme.onSurface,
                                    fontSize: AgcType.bodySmall,
                                    fontWeight: FontWeight.bold,
                                  ),
                                );
                              })
                              .whereType<LineTooltipItem>()
                              .toList();
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 提取图表数据
  Map<String, List<FlSpot>> _extractChartData(
    List<FlightLogEntry> entries,
    Set<String> parameterIds,
  ) {
    if (entries.isEmpty) return {};

    final firstTimestamp = entries.first.timestamp;
    final Map<String, List<FlSpot>> result = {};

    for (final paramId in parameterIds) {
      final param = FlightLogParameterConfig.getParameterById(paramId);
      if (param == null || param.id == 'flightMode') continue; // 飞行模式不能用于图表

      final spots = <FlSpot>[];
      for (final entry in entries) {
        // 用户已勾选「图表」则绘制完整时间序列；不再按 checkAvailable 丢点
        //（否则 IMU/本地坐标等在 0 附近会被整条曲线判空）
        final timeSeconds = (entry.timestamp - firstTimestamp) / 1000.0;
        final value = param.getValue(entry);
        spots.add(FlSpot(timeSeconds, value));
      }

      if (spots.isNotEmpty) {
        result[paramId] = spots;
      }
    }

    return result;
  }

  /// 计算Y轴范围
  ({double min, double max}) _calculateYRange(
      Map<String, List<FlSpot>> chartData) {
    if (chartData.isEmpty) return (min: 0.0, max: 100.0);

    double min = double.infinity;
    double max = double.negativeInfinity;

    for (final spots in chartData.values) {
      for (final spot in spots) {
        if (spot.y < min) min = spot.y;
        if (spot.y > max) max = spot.y;
      }
    }

    // 添加一些边距
    final range = max - min;
    if (range == 0) {
      return (min: min - 10, max: max + 10);
    }
    return (min: min - range * 0.1, max: max + range * 0.1);
  }

  /// 构建图例
  Widget _buildLegend(BuildContext context, List<String> parameterIds) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: parameterIds.map((paramId) {
        final param = FlightLogParameterConfig.getParameterById(paramId);
        if (param == null) return const SizedBox.shrink();

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: param.chartColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              param.name,
              style: TextStyle(color: scheme.onSurface, fontSize: AgcType.bodySmall),
            ),
          ],
        );
      }).toList(),
    );
  }
}
