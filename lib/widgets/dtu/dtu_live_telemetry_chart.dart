import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../providers/dtu_tracking_provider.dart';
import '../../utils/app_text.dart';

/// 实时多曲线图（海拔 / 时速 / 电池 / 信号等，60s 窗口）。
class DtuLiveTelemetryChart extends StatelessWidget {
  final DtuTrackingProvider provider;
  final bool sparseMode;
  final bool compact;

  const DtuLiveTelemetryChart({
    super.key,
    required this.provider,
    this.sparseMode = false,
    this.compact = false,
  });

  static final _series = [
    _SeriesDef(AppText.ui('海拔'), Colors.blue, _ValueKind.altitude),
    _SeriesDef(AppText.ui('时速'), Colors.green, _ValueKind.speed),
    _SeriesDef(AppText.ui('电池'), Colors.amber, _ValueKind.battery),
    _SeriesDef(AppText.ui('信号'), Colors.purple, _ValueKind.signal),
  ];

  @override
  Widget build(BuildContext context) {
    final samples = provider.recentSamples;
    final chartH = compact ? 72.0 : 160.0;
    final legendSize = compact ? 7.0 : 11.0;
    final dotSize = compact ? 5.0 : 10.0;
    if (samples.length < 2) {
      return SizedBox(
        height: chartH,
        child: Center(
          child: Text(
            sparseMode ? '定位模式：数据更新较慢…' : AppText.ui('等待遥测数据…'),
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: compact ? 9 : 13,
            ),
          ),
        ),
      );
    }

    final now = DateTime.now();
    final windowMinT = now
        .subtract(Duration(seconds: provider.chartWindowSec))
        .millisecondsSinceEpoch
        .toDouble();
    final nowX = now.millisecondsSinceEpoch.toDouble();

    final visible = samples
        .where((s) => s.at.millisecondsSinceEpoch >= windowMinT)
        .toList();
    if (visible.length < 2) {
      return SizedBox(
        height: chartH,
        child: Center(
          child: Text(
            sparseMode ? '定位模式：数据更新较慢…' : AppText.ui('等待遥测数据…'),
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: compact ? 9 : 13,
            ),
          ),
        ),
      );
    }

    var minX = visible
        .map((s) => s.at.millisecondsSinceEpoch.toDouble())
        .reduce(math.min);
    var maxX = visible
        .map((s) => s.at.millisecondsSinceEpoch.toDouble())
        .reduce(math.max);
    maxX = math.max(maxX, nowX);

    // 稀疏采样时按实际数据跨度铺满宽度，避免曲线挤在右侧。
    const minSpanMs = 6000.0;
    var span = maxX - minX;
    if (span < minSpanMs) {
      final mid = (minX + maxX) / 2;
      minX = mid - minSpanMs / 2;
      maxX = mid + minSpanMs / 2;
      span = minSpanMs;
    } else {
      final margin = span * 0.03;
      minX -= margin;
      maxX += margin;
      span = maxX - minX;
    }

    // 数据已覆盖整窗时仍用 60s 滚动窗口。
    final windowSpan = nowX - windowMinT;
    if (span >= windowSpan * 0.85) {
      minX = windowMinT;
      maxX = nowX;
    }

    final leftMax = math.max(
      100.0,
      visible
          .map((s) => s.altitudeM)
          .fold<double>(0, (a, b) => math.max(a, b)),
    );
    final rightMax = math.max(
      100.0,
      visible.map((s) => s.speedKmh).fold<double>(0, (a, b) => math.max(a, b)),
    );

    final bars = <LineChartBarData>[];
    for (final def in _series) {
      final spots = <FlSpot>[];
      for (final s in visible) {
        final x = s.at.millisecondsSinceEpoch.toDouble();
        final y = def.kind.value(s);
        final scaled = (def.kind == _ValueKind.speed
            ? y / rightMax * leftMax
            : y.clamp(0, leftMax)).toDouble();
        spots.add(FlSpot(x, scaled.toDouble()));
      }
      if (spots.length < 2) continue;
      bars.add(LineChartBarData(
        spots: spots,
        isCurved: true,
        barWidth: compact ? 1.4 : 1.8,
        dotData: const FlDotData(show: false),
        color: def.color.withValues(alpha: 0.85),
        belowBarData: def.kind == _ValueKind.altitude
            ? BarAreaData(
                show: true,
                color: def.color.withValues(alpha: 0.12),
              )
            : BarAreaData(show: false),
      ));
    }

    if (bars.isEmpty) {
      return SizedBox(height: chartH);
    }

    final textColor = Theme.of(context).colorScheme.onSurface;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: _series
              .map(
                (s) => Expanded(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: dotSize,
                        height: dotSize,
                        decoration: BoxDecoration(
                          color: s.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      SizedBox(width: compact ? 1 : 4),
                      Flexible(
                        child: Text(
                          s.label,
                          style: TextStyle(
                            fontSize: legendSize,
                            color: textColor,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
        ),
        SizedBox(height: compact ? 1 : 8),
        SizedBox(
          height: chartH,
          width: double.infinity,
          child: LineChart(
            LineChartData(
              minX: minX,
              maxX: maxX,
              minY: 0,
              maxY: leftMax * 1.1,
              clipData: FlClipData.all(),
              gridData: FlGridData(
                show: !compact,
                drawVerticalLine: false,
                horizontalInterval: leftMax / 5,
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: compact ? 18 : 36,
                    interval: leftMax / 5,
                    getTitlesWidget: (v, _) {
                      final speed =
                          (v / leftMax * rightMax).clamp(0, rightMax);
                      return Text(
                        speed.toStringAsFixed(0),
                        style: TextStyle(
                          fontSize: compact ? 6 : 9,
                          color: textColor,
                        ),
                      );
                    },
                  ),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: compact ? 16 : 32,
                    interval: leftMax / 5,
                    getTitlesWidget: (v, _) => Text(
                      v.toStringAsFixed(0),
                      style: TextStyle(
                        fontSize: compact ? 6 : 9,
                        color: textColor,
                      ),
                    ),
                  ),
                ),
                bottomTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
              ),
              borderData: FlBorderData(show: false),
              lineBarsData: bars,
              lineTouchData: const LineTouchData(enabled: false),
            ),
          ),
        ),
      ],
    );
  }
}

enum _ValueKind {
  altitude,
  speed,
  battery,
  signal;

  double value(DtuTelemetrySample s) {
    switch (this) {
      case _ValueKind.altitude:
        return s.altitudeM;
      case _ValueKind.speed:
        return s.speedKmh;
      case _ValueKind.battery:
        return s.batteryPct;
      case _ValueKind.signal:
        return s.signalPct;
    }
  }
}

class _SeriesDef {
  final String label;
  final Color color;
  final _ValueKind kind;

  const _SeriesDef(this.label, this.color, this.kind);
}
