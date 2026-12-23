import 'dart:async';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../services/mavlink_inspector_service.dart';
import '../utils/app_text.dart';

/// 单图最多 6 条曲线，15Hz 刷新。
class MavlinkInspectorChart extends StatefulWidget {
  final MavlinkInspectorService service;
  final int chartIndex;
  final int timeWindowSec;

  const MavlinkInspectorChart({
    super.key,
    required this.service,
    required this.chartIndex,
    required this.timeWindowSec,
  });

  @override
  State<MavlinkInspectorChart> createState() => _MavlinkInspectorChartState();
}

class _MavlinkInspectorChartState extends State<MavlinkInspectorChart> {
  Timer? _timer;
  static const _colors = [
    Colors.blue,
    Colors.orange,
    Colors.green,
    Colors.red,
    Colors.purple,
    Colors.teal,
  ];

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 66), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  double _chartHeight(BoxConstraints constraints) {
    if (constraints.maxHeight.isFinite && constraints.maxHeight > 0) {
      return constraints.maxHeight;
    }
    return 180;
  }

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = _chartHeight(constraints);
        return _buildChart(context, glass, height);
      },
    );
  }

  Widget _buildChart(BuildContext context, FrostedGlassTheme glass, double height) {
    final msg = widget.service.selectedMessage;
    if (msg == null) {
      return Container(
        height: height,
        alignment: Alignment.center,
        child: Text('—', style: TextStyle(color: glass.textSecondary)),
      );
    }

    final now = DateTime.now().millisecondsSinceEpoch.toDouble();
    final minX = now - widget.timeWindowSec * 1000;
    final series = <LineChartBarData>[];
    var colorIdx = 0;
    for (final f in msg.fields) {
      final usePlot1 = widget.chartIndex == 1 && f.plot1;
      final usePlot2 = widget.chartIndex == 2 && f.plot2;
      if (!usePlot1 && !usePlot2) continue;
      final data = widget.chartIndex == 1 ? f.plot1Data : f.plot2Data;
      if (data.isEmpty) continue;
      final spots = data
          .where((p) => p.xMs >= minX)
          .map((p) => FlSpot(p.xMs, p.y))
          .toList();
      if (spots.isEmpty) continue;
      series.add(LineChartBarData(
        spots: spots,
        isCurved: false,
        barWidth: 1.5,
        dotData: const FlDotData(show: false),
        color: _colors[colorIdx % _colors.length],
      ));
      colorIdx++;
      if (colorIdx >= 6) break;
    }

    if (series.isEmpty) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            '${AppText.ui('勾选字段「绘制')}${widget.chartIndex}${'」'}',
            style: TextStyle(color: glass.textSecondary, fontSize: 11),
          ),
        ),
      );
    }

    return SizedBox(
      height: height,
      child: ClipRect(
        child: LineChart(
          LineChartData(
            minX: minX,
            maxX: now,
            clipData: const FlClipData.all(),
            gridData: FlGridData(
            show: true,
            drawVerticalLine: true,
            getDrawingHorizontalLine: (_) =>
                FlLine(color: glass.panelBorder.withValues(alpha: 0.2), strokeWidth: 1),
          ),
          titlesData: const FlTitlesData(show: false),
          borderData: FlBorderData(show: false),
          lineBarsData: series,
        ),
        duration: Duration.zero,
        ),
      ),
    );
  }
}
