import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../theme/agc_tokens.dart';
import '../providers/vibration_provider.dart';

/// X/Y/Z 柱状图 0–90，阈值 30/60，Clip count（AGC 扁平配色）。
class VibrationAnalyzeScreen extends StatelessWidget {
  const VibrationAnalyzeScreen({super.key});

  static const double barMinimum = 0.0;
  static const double barMaximum = 90.0;
  static const double barMidValue = 30.0;
  static const double barBadValue = 60.0;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;

    return Consumer<VibrationProvider>(
      builder: (context, vib, _) {
        if (!vib.hasData) {
          return Center(
            child: Text(
              loc.vibrationNoData,
              style: TextStyle(color: scheme.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final maxW = constraints.maxWidth;
            final stacked = maxW < 400;
            final barWidth = maxW < 280 ? 40.0 : 56.0;
            final barGap = maxW < 280 ? 8.0 : (maxW < 360 ? 12.0 : 24.0);

            final bars = Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _VibrationBar(label: 'X', value: vib.vibrationX!, barWidth: barWidth),
                SizedBox(width: barGap),
                _VibrationBar(label: 'Y', value: vib.vibrationY!, barWidth: barWidth),
                SizedBox(width: barGap),
                _VibrationBar(label: 'Z', value: vib.vibrationZ!, barWidth: barWidth),
              ],
            );

            final clipSection = Column(
              crossAxisAlignment:
                  stacked ? CrossAxisAlignment.center : CrossAxisAlignment.start,
              children: [
                Text(
                  loc.vibrationClipCount,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                Text('${loc.vibrationAccel1}: ${vib.clipping0}',
                    style: TextStyle(color: scheme.onSurfaceVariant)),
                Text('${loc.vibrationAccel2}: ${vib.clipping1}',
                    style: TextStyle(color: scheme.onSurfaceVariant)),
                Text('${loc.vibrationAccel3}: ${vib.clipping2}',
                    style: TextStyle(color: scheme.onSurfaceVariant)),
              ],
            );

            if (stacked) {
              return SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Center(child: bars),
                    ),
                    const SizedBox(height: 24),
                    clipSection,
                  ],
                ),
              );
            }

            return SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: Center(child: bars)),
                  const SizedBox(width: 24),
                  clipSection,
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _VibrationBar extends StatelessWidget {
  const _VibrationBar({
    required this.label,
    required this.value,
    this.barWidth = 56,
  });

  final String label;
  final double value;
  final double barWidth;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const barHeight = 160.0;
    final clamped = value.clamp(
        VibrationAnalyzeScreen.barMinimum, VibrationAnalyzeScreen.barMaximum);
    final fillRatio = clamped / VibrationAnalyzeScreen.barMaximum;

    double thresholdTop(double threshold) {
      return barHeight * (1.0 - (threshold / VibrationAnalyzeScreen.barMaximum));
    }

    final fillColor = clamped >= VibrationAnalyzeScreen.barBadValue
        ? AgcStatus.danger
        : (clamped >= VibrationAnalyzeScreen.barMidValue
            ? AgcStatus.warning
            : AgcStatus.success);

    return Column(
      children: [
        SizedBox(
          height: barHeight,
          width: barWidth,
          child: Stack(
            children: [
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: FractionallySizedBox(
                    heightFactor: fillRatio,
                    widthFactor: 1,
                    child: ColoredBox(color: fillColor),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: thresholdTop(VibrationAnalyzeScreen.barBadValue),
                child: Container(height: 1, color: AgcStatus.danger),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: thresholdTop(VibrationAnalyzeScreen.barMidValue),
                child: Container(
                  height: 1,
                  color: AgcStatus.warning.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(label,
            style: TextStyle(
                color: scheme.onSurface, fontWeight: FontWeight.bold)),
        Text(
          clamped.toStringAsFixed(1),
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11),
        ),
      ],
    );
  }
}
