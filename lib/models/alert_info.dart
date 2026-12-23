import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../utils/app_text.dart';

import 'compass_cal_report.dart';

/// 报警信息数据模型
/// 参考：AGC/android工程 MainActivity.java 第89-96行
class AlertInfo {
  final DateTime timestamp; // 时间戳
  final int
      severity; // 严重程度：0=EMERGENCY, 1=ALERT, 2=CRITICAL, 3=ERROR, 4=WARNING, 5=NOTICE, 6=INFO, 7=DEBUG
  final String text; // 报警文本
  final String source; // "STATUSTEXT" or "SYSTEM"
  final CompassCalReport? compassCalReport; // MAG_CAL_REPORT 结构化数据

  AlertInfo({
    DateTime? timestamp,
    required this.severity,
    required this.text,
    required this.source,
    this.compassCalReport,
  }) : timestamp = timestamp ?? DateTime.now();

  /// 获取严重程度文本
  String get severityText {
    switch (severity) {
      case 0:
        return AppText.ui('紧急');
      case 1:
        return AppText.ui('警报');
      case 2:
        return AppText.ui('严重');
      case 3:
        return AppText.ui('错误');
      case 4:
        return AppText.ui('警告');
      case 5:
        return AppText.ui('通知');
      case 6:
        return AppText.ui('信息');
      default:
        return AppText.ui('信息');
    }
  }

  /// 获取本地化严重程度文本
  String severityTextLocalized(AppLocalizations loc) {
    switch (severity) {
      case 0:
        return loc.alertSeverityEmergency;
      case 1:
        return loc.alertSeverityAlert;
      case 2:
        return loc.alertSeverityCritical;
      case 3:
        return loc.alertSeverityError;
      case 4:
        return loc.alertSeverityWarning;
      case 5:
        return loc.alertSeverityNotice;
      case 6:
        return loc.alertSeverityInfo;
      default:
        return loc.alertSeverityInfo;
    }
  }

  /// 获取严重程度颜色
  int get severityColor {
    switch (severity) {
      case 0: // EMERGENCY
      case 1: // ALERT
        return 0xFFFF0000; // 红色
      case 2: // CRITICAL
        return 0xFFFF6600; // 橙色
      case 3: // ERROR
        return 0xFFFF8800; // 橙红色
      case 4: // WARNING
        return 0xFFFFAA00; // 黄色
      case 5: // NOTICE
        return 0xFF00AAFF; // 蓝色
      case 6: // INFO
        return 0xFF00FF00; // 绿色
      default:
        return 0xFFAAAAAA; // 灰色
    }
  }

  /// 判断是否为严重报警（需要显示）
  bool get isSevere {
    return severity <= 4; // WARNING及以上的消息才显示
  }

  /// 与 severity 对应的列表/横幅图标（避免 INFO 仍显示三角“报错”感）
  IconData get severityIcon {
    if (severity <= 3) return Icons.error_outline;
    if (severity == 4) return Icons.warning_amber_rounded;
    return Icons.info_outline;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AlertInfo &&
          runtimeType == other.runtimeType &&
          text == other.text;

  @override
  int get hashCode => text.hashCode;
}
