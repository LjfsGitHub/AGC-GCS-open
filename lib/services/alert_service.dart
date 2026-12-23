import 'package:flutter/foundation.dart';
import '../models/alert_info.dart';
import '../models/compass_cal_report.dart';

/// 报警管理服务
/// 参考：AGC/android工程 MainActivity.java 第2451-2759行
class AlertService extends ChangeNotifier {
  static final AlertService _instance = AlertService._internal();
  factory AlertService() => _instance;
  AlertService._internal();

  // 报警历史记录列表（最多保留100条）
  final List<AlertInfo> _alertHistory = [];
  static const int _maxHistoryCount = 100;

  List<AlertInfo> get alertHistory => List.unmodifiable(_alertHistory);

  /// 获取当前最重要的报警（用于显示在横幅）
  /// 只显示飞控发送的系统信息（STATUSTEXT），其他软件的信息不显示
  AlertInfo? get topAlert {
    if (_alertHistory.isEmpty) return null;

    // 只保留飞控发送的系统信息（STATUSTEXT）
    final filteredAlerts =
        _alertHistory.where((alert) => alert.source == 'STATUSTEXT').toList();
    if (filteredAlerts.isEmpty) return null;

    // 按严重程度和时间排序，获取最重要的报警
    // 参考：AGC/android工程 MainActivity.java 第2502-2515行
    final sortedAlerts = List<AlertInfo>.from(filteredAlerts);
    sortedAlerts.sort((a1, a2) {
      // 首先按严重程度排序（数字越小越严重）
      int severityCompare = a1.severity.compareTo(a2.severity);
      if (severityCompare != 0) {
        return severityCompare;
      }
      // 如果严重程度相同，按时间排序（最新的优先）
      return a2.timestamp.compareTo(a1.timestamp);
    });

    return sortedAlerts.first;
  }

  /// 添加报警到历史记录
  /// 如果已有相同的报警信息（基于文本内容和来源），只更新其时间戳，不重复添加
  /// 对于MAG_CAL_PROGRESS等进度消息，即使文本内容不同，也允许添加（因为进度值会变化）
  /// 参考：AGC/android工程 MainActivity.java 第2455-2491行
  void addAlert(
    int severity,
    String text,
    String source, {
    CompassCalReport? compassCalReport,
  }) {
    if (text.trim().isEmpty) return;

    // 对于MAG_CAL_PROGRESS和MAG_CAL_REPORT消息，总是添加新记录（因为进度值会变化）
    if (source == 'MAG_CAL_PROGRESS' || source == 'MAG_CAL_REPORT') {
      // 移除旧的同类型消息（只保留最新的）
      _alertHistory.removeWhere((alert) => alert.source == source);

      // 添加新的进度消息
      _alertHistory.add(AlertInfo(
        severity: severity,
        text: text,
        source: source,
        compassCalReport: compassCalReport,
      ));

      // 限制历史记录数量（最多保留100条）
      if (_alertHistory.length > _maxHistoryCount) {
        _alertHistory.removeAt(0);
      }

      notifyListeners();
      return;
    }

    // 对于其他消息，检查是否已有相同的报警信息（基于文本内容和来源）
    final existingIndex = _alertHistory
        .indexWhere((alert) => alert.text == text && alert.source == source);

    if (existingIndex != -1) {
      // 如果已有相同的报警，只更新其时间戳和严重程度（如果新的更严重）
      final existingAlert = _alertHistory[existingIndex];
      if (severity < existingAlert.severity) {
        // 如果新的报警更严重，更新严重程度
        _alertHistory[existingIndex] = AlertInfo(
          timestamp: DateTime.now(),
          severity: severity,
          text: text,
          source: source,
          compassCalReport: compassCalReport,
        );
        notifyListeners();
      } else {
        // 只更新时间戳
        _alertHistory[existingIndex] = AlertInfo(
          timestamp: DateTime.now(),
          severity: existingAlert.severity,
          text: existingAlert.text,
          source: existingAlert.source,
          compassCalReport: existingAlert.compassCalReport,
        );
        notifyListeners();
      }
    } else {
      // 如果是新的报警，添加到历史记录
      _alertHistory.add(AlertInfo(
        severity: severity,
        text: text,
        source: source,
        compassCalReport: compassCalReport,
      ));

      // 限制历史记录数量（最多保留100条）
      if (_alertHistory.length > _maxHistoryCount) {
        _alertHistory.removeAt(0);
      }

      notifyListeners();
    }
  }

  /// Clear alert history记录
  void clearHistory() {
    _alertHistory.clear();
    notifyListeners();
  }

  /// 清除系统报警（但保留STATUSTEXT报警）
  /// 参考：AGC/android工程 MainActivity.java 第2416行
  void clearSystemAlerts() {
    _alertHistory.removeWhere((alert) => alert.source == 'SYSTEM');
    notifyListeners();
  }
}
