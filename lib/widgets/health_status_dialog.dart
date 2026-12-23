import 'package:flutter/material.dart';
import '../services/ai_assistant/flight_controller_health_service.dart';
import '../services/ai_assistant/health_text_localizer.dart';
import '../models/telemetry_data.dart';
import '../config/app_theme.dart';
import 'frosted_glass.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 健康状态详情对话框
class HealthStatusDialog extends StatelessWidget {
  final TelemetryData telemetryData;

  const HealthStatusDialog({
    super.key,
    required this.telemetryData,
  });

  String _t(BuildContext context,
        {required String zh, required String en}) =>
    AppText.pick(context, zh: zh, en: en);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<HealthStatusReport>(
      future: FlightControllerHealthService.instance
          .performHealthCheck(telemetryData),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(),
          );
        }

        final report = snapshot.data!;
        final glass = FrostedGlassTheme.of(context);

        return Dialog(
          backgroundColor: Colors.transparent,
          child: SizedBox(
            width: MediaQuery.of(context).size.width * 0.9,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 600),
              child: FrostedGlassPanel(
                radius: AgcRadius.md,
                showBorder: true,
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 标题
                    Row(
                      children: [
                        Icon(
                          _getLevelIcon(report.overallLevel),
                          color: _getLevelColor(report.overallLevel),
                          size: 24,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _t(context, zh: '健康状态报告', en: 'Health Status Report'),
                          style: TextStyle(
                            color: _getLevelColor(report.overallLevel),
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: Icon(Icons.close, color: glass.iconColor),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // 统计信息
                    _buildSummaryRow(context, report),
                    const SizedBox(height: 16),

                    Divider(color: glass.panelBorder.withValues(alpha: 0.3)),
                    const SizedBox(height: 16),

                    // 检查结果列表
                    Flexible(
                      child: report.checks.isEmpty
                          ? _buildEmptyState(context)
                          : ListView.builder(
                              shrinkWrap: true,
                              itemCount: report.checks.length,
                              itemBuilder: (context, index) {
                                return _buildCheckResultItem(
                                    context, report.checks[index]);
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSummaryRow(BuildContext context, HealthStatusReport report) {
    final glass = FrostedGlassTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _getLevelColor(report.overallLevel).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: _getLevelColor(report.overallLevel).withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildStatItem(context, _t(context, zh: '总计', en: 'Total'),
              report.checks.length, glass.textPrimary),
          _buildStatItem(context, _t(context, zh: '严重', en: 'Critical'),
              report.errorCount, Colors.red),
          _buildStatItem(context, _t(context, zh: '警告', en: 'Warnings'),
              report.warningCount, Colors.orange),
        ],
      ),
    );
  }

  Widget _buildStatItem(
      BuildContext context, String label, int count, Color color) {
    final glass = FrostedGlassTheme.of(context);
    return Column(
      children: [
        Text(
          count.toString(),
          style: TextStyle(
            color: color,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            color: glass.textSecondary,
            fontSize: AgcType.bodySmall,
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.check_circle,
            size: 48,
            color: Colors.green.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 16),
          Text(
            _t(context, zh: '所有检查通过！', en: 'All checks passed!'),
            style: TextStyle(
              color: glass.textSecondary,
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCheckResultItem(BuildContext context, HealthCheckResult result) {
    final glass = FrostedGlassTheme.of(context);
    final isEnglish =
        Localizations.localeOf(context).languageCode.toLowerCase() == 'en';
    Color levelColor = _getLevelColor(result.level);
    IconData levelIcon = _getLevelIcon(result.level);
    final category = HealthTextLocalizer.localizeCategory(
      result.category,
      isEnglish: isEnglish,
    );
    final message = HealthTextLocalizer.localizeMessage(
      result.message,
      isEnglish: isEnglish,
    );
    final suggestion = result.suggestion == null
        ? null
        : HealthTextLocalizer.localizeSuggestion(
            result.suggestion!,
            isEnglish: isEnglish,
          );

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: glass.controlBackground,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: levelColor.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(levelIcon, color: levelColor, size: 18),
              const SizedBox(width: 8),
              Text(
                category,
                style: TextStyle(
                  color: levelColor,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            message,
            style: TextStyle(
              color: glass.textPrimary,
              fontSize: 13,
            ),
          ),
          if (suggestion != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: levelColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AgcRadius.xs),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.lightbulb, color: levelColor, size: 14),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      suggestion,
                      style: TextStyle(
                        color: levelColor,
                        fontSize: AgcType.bodySmall,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Color _getLevelColor(HealthLevel level) {
    switch (level) {
      case HealthLevel.healthy:
        return Colors.green;
      case HealthLevel.warning:
        return Colors.orange;
      case HealthLevel.critical:
        return Colors.red;
    }
  }

  IconData _getLevelIcon(HealthLevel level) {
    switch (level) {
      case HealthLevel.healthy:
        return Icons.check_circle;
      case HealthLevel.warning:
        return Icons.warning;
      case HealthLevel.critical:
        return Icons.error;
    }
  }
}
