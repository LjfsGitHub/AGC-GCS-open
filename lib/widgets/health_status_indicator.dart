import 'package:flutter/material.dart';
import '../services/ai_assistant/flight_controller_health_service.dart';
import '../models/telemetry_data.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 健康状态指示器组件
class HealthStatusIndicator extends StatefulWidget {
  final TelemetryData telemetryData;
  final VoidCallback? onTap;

  const HealthStatusIndicator({
    super.key,
    required this.telemetryData,
    this.onTap,
  });

  @override
  State<HealthStatusIndicator> createState() => _HealthStatusIndicatorState();
}

class _HealthStatusIndicatorState extends State<HealthStatusIndicator> {
  HealthStatusReport? _lastReport;
  DateTime? _lastCheckTime;
  static const Duration _checkInterval = Duration(seconds: 2); // 每2秒检查一次

  @override
  void initState() {
    super.initState();
    _performHealthCheck();
  }

  @override
  void didUpdateWidget(HealthStatusIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 如果遥测数据变化，且距离上次检查超过间隔，执行健康检查
    final now = DateTime.now();
    if (_lastCheckTime == null ||
        now.difference(_lastCheckTime!) >= _checkInterval) {
      _performHealthCheck();
    }
  }

  /// 执行健康检查
  Future<void> _performHealthCheck() async {
    final healthService = FlightControllerHealthService.instance;
    final report = await healthService.performHealthCheck(widget.telemetryData);

    if (mounted) {
      setState(() {
        _lastReport = report;
        _lastCheckTime = DateTime.now();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_lastReport == null) {
      return const SizedBox.shrink();
    }

    Color statusColor;
    IconData statusIcon;
    String statusText;
    final isEnglish =
        Localizations.localeOf(context).languageCode.toLowerCase() == 'en';

    switch (_lastReport!.overallLevel) {
      case HealthLevel.healthy:
        statusColor = Colors.green;
        statusIcon = Icons.check_circle;
        statusText = isEnglish ? 'Healthy' : AppText.ui('正常');
        break;
      case HealthLevel.warning:
        statusColor = Colors.orange;
        statusIcon = Icons.warning;
        statusText = isEnglish ? 'Warning' : AppText.ui('警告');
        break;
      case HealthLevel.critical:
        statusColor = Colors.red;
        statusIcon = Icons.error;
        statusText = isEnglish ? 'Critical' : AppText.ui('严重');
        break;
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(AgcRadius.xs),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: statusColor.withOpacity(0.2),
            borderRadius: BorderRadius.circular(AgcRadius.xs),
            border: Border.all(
              color: statusColor.withOpacity(0.5),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(statusIcon, color: statusColor, size: 14),
              const SizedBox(width: 4),
              Text(
                statusText,
                style: TextStyle(
                  color: statusColor,
                  fontSize: AgcType.bodySmall,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (_lastReport!.errorCount > 0 ||
                  _lastReport!.warningCount > 0) ...[
                const SizedBox(width: 4),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  decoration: BoxDecoration(
                    color: statusColor,
                    borderRadius: BorderRadius.circular(AgcRadius.sm),
                  ),
                  child: Text(
                    '${_lastReport!.errorCount + _lastReport!.warningCount}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onPrimary,
                      fontSize: AgcType.micro,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
