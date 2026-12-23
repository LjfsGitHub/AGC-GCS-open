import 'package:flutter/material.dart';
import 'dart:ui';
import '../services/ai_assistant/flight_controller_health_service.dart';
import '../services/ai_assistant/health_text_localizer.dart';
import '../models/telemetry_data.dart';
import '../config/app_theme.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 健康状态面板组件（显示在顶部状态栏下方）
class HealthStatusPanelWidget extends StatelessWidget {
  final TelemetryData telemetryData;
  final bool isConnected;
  final HealthStatusReport? report;
  final bool isLoading;
  final VoidCallback? onRefresh;
  final VoidCallback? onClose;

  const HealthStatusPanelWidget({
    super.key,
    required this.telemetryData,
    required this.isConnected,
    this.report,
    this.isLoading = false,
    this.onRefresh,
    this.onClose,
  });

  String _t(BuildContext context,
        {required String zh, required String en}) =>
    AppText.pick(context, zh: zh, en: en);

  Widget _glassHealthPanelShell({
    required FrostedGlassTheme glass,
    required double maxHeight,
    required EdgeInsetsGeometry padding,
    required Widget child,
  }) {
    final box = Container(
      constraints: BoxConstraints(maxHeight: maxHeight, maxWidth: 300),
      padding: padding,
      decoration: BoxDecoration(
        color: glass.panelBackground,
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: glass.panelBorder.withValues(alpha: 0.3)),
      ),
      child: child,
    );
    if (glass.lowPerformanceMode) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(AgcRadius.md),
        child: box,
      );
    }
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: box,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    // 获取屏幕高度，计算可用高度（减去顶部状态栏和边距）
    final screenHeight = MediaQuery.of(context).size.height;

    // 面板通常显示在顶部状态栏下方，顶部状态栏高度约60-100px
    // 底部留20px边距，确保面板不会超出屏幕
    // 可用高度 = 屏幕高度 - 顶部状态栏区域(100px) - 底部边距(20px)
    final availableHeight = screenHeight - 120;
    // 确保最大高度不超过屏幕高度，且不小于200px（最小高度）
    // 使用clamp确保值在合理范围内
    final maxHeight = availableHeight.clamp(200.0, screenHeight - 20);

    if (isLoading) {
      return _glassHealthPanelShell(
        glass: glass,
        maxHeight: maxHeight,
        padding: const EdgeInsets.all(16),
        child: Center(
          child: CircularProgressIndicator(color: glass.textSecondary),
        ),
      );
    }

    if (report == null) {
      return _glassHealthPanelShell(
        glass: glass,
        maxHeight: maxHeight,
        padding: const EdgeInsets.all(16),
        child: Center(
          child: Text(
            _t(context, zh: '正在加载健康状态...', en: 'Loading health status...'),
            style: TextStyle(
              color: glass.textSecondary,
              fontSize: 14,
            ),
          ),
        ),
      );
    }

    final statusColor = _getLevelColor(report!.overallLevel);
    final statusIcon = _getLevelIcon(report!.overallLevel);

    return _glassHealthPanelShell(
      glass: glass,
      maxHeight: maxHeight,
      padding: EdgeInsets.zero,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 标题栏
            Row(
              children: [
                Icon(statusIcon, color: statusColor, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _t(context, zh: '健康状态', en: 'Health Status'),
                    style: TextStyle(
                      color: glass.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (onRefresh != null)
                  IconButton(
                    icon: Icon(
                      Icons.refresh,
                      size: 18,
                      color: glass.iconColor,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: onRefresh,
                    tooltip: _t(context, zh: '刷新', en: 'Refresh'),
                  ),
                const SizedBox(width: 4),
                if (onClose != null)
                  IconButton(
                    icon: Icon(
                      Icons.close,
                      size: 18,
                      color: glass.iconColor,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: onClose,
                    tooltip: _t(context, zh: '关闭', en: 'Close'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            // 统计信息
            _buildSummaryCard(context, report!),
            const SizedBox(height: 12),
            // 检查结果列表
            if (report!.checks.isEmpty)
              Padding(
                padding: EdgeInsets.all(8.0),
                child: Center(
                  child: Text(
                    _t(context, zh: '所有系统正常', en: 'All systems healthy'),
                    style: TextStyle(
                      color: Colors.green,
                      fontSize: 14,
                    ),
                  ),
                ),
              )
            else
              ...report!.checks
                  .map((check) => _buildCheckResultItem(context, check)),
          ],
        ),
      ),
    );
  }

  /// 构建统计信息卡片
  Widget _buildSummaryCard(BuildContext context, HealthStatusReport report) {
    final statusColor = _getLevelColor(report.overallLevel);
    final glass = FrostedGlassTheme.of(context);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: statusColor.withValues(alpha: 0.3),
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
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  /// 构建检查结果项
  Widget _buildCheckResultItem(BuildContext context, HealthCheckResult check) {
    final glass = FrostedGlassTheme.of(context);
    final isEnglish =
        Localizations.localeOf(context).languageCode.toLowerCase() == 'en';
    final levelColor = _getLevelColor(check.level);
    final levelIcon = _getLevelIcon(check.level);
    final category = HealthTextLocalizer.localizeCategory(
      check.category,
      isEnglish: isEnglish,
    );
    final message = HealthTextLocalizer.localizeMessage(
      check.message,
      isEnglish: isEnglish,
    );
    final suggestion = check.suggestion == null
        ? null
        : HealthTextLocalizer.localizeSuggestion(
            check.suggestion!,
            isEnglish: isEnglish,
          );

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: glass.controlBackground,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: levelColor.withValues(alpha: 0.5),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(levelIcon, color: levelColor, size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '$category: $message',
                  style: TextStyle(
                    color: glass.textPrimary,
                    fontSize: AgcType.bodySmall,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          if (suggestion != null) ...[
            const SizedBox(height: 6),
            Text(
              suggestion,
              style: TextStyle(
                color: glass.textSecondary,
                fontSize: 11,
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
