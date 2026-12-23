import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../constants/param_import_policy.dart';
import 'storage_service.dart';

/// 参数快照中的一项差异
enum ParamDriftSeverity { info, warning, critical }

/// 单个参数的漂移（导入前后对比）
class ParamDrift {
  final String name;
  final double? before;
  final double? after;
  final String category;
  final ParamDriftSeverity severity;

  const ParamDrift({
    required this.name,
    required this.before,
    required this.after,
    required this.category,
    required this.severity,
  });

  String get description {
    final b = before == null ? '无' : _fmt(before!);
    final a = after == null ? '无' : _fmt(after!);
    return '$name: $b → $a';
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(4);

  static const severityRank = {
    ParamDriftSeverity.critical: 0,
    ParamDriftSeverity.warning: 1,
    ParamDriftSeverity.info: 2,
  };
}

/// 一次导入前的参数快照
class ParamSnapshot {
  final String id;
  final String sourceName;
  final DateTime createdAt;
  final Map<String, double> params;

  const ParamSnapshot({
    required this.id,
    required this.sourceName,
    required this.createdAt,
    required this.params,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'sourceName': sourceName,
        'createdAt': createdAt.toIso8601String(),
        'params': params,
      };

  static ParamSnapshot? fromJson(Map<String, dynamic> json) {
    try {
      final rawParams = json['params'];
      if (rawParams is! Map) return null;
      final params = <String, double>{};
      rawParams.forEach((k, v) {
        if (k is String && v is num) params[k] = v.toDouble();
      });
      return ParamSnapshot(
        id: json['id'] as String? ?? '',
        sourceName: json['sourceName'] as String? ?? '',
        createdAt:
            DateTime.tryParse(json['createdAt'] as String? ?? '') ??
                DateTime.fromMillisecondsSinceEpoch(0),
        params: params,
      );
    } catch (e) {
      debugPrint('⚠️ [ParamSnapshot] 解析失败: $e');
      return null;
    }
  }
}

/// 参数导入前的本机快照服务。
///
/// 目的：把「无法自动重建」的参数（校准值、器件 ID、遥控器/舵机行程、
/// 电池分压比、串口与机型配置）在导入前备份一次。导入后若出现罗盘异常、
/// 电压读数错误等问题，可对比出被改动的项，必要时恢复。
///
/// 只保存 [ParamImportPolicy.classify] 非 safe 的项，约 300–400 项。
class ParamSnapshotService {
  static const String storageKey = 'param_import_snapshots_v1';

  /// 保留最近几份（一次导入一份）
  static const int maxKeep = 3;

  /// 单份快照最多保存多少项，防止异常数据撑爆偏好存储
  static const int maxParamsPerSnapshot = 800;

  /// 挑选需要备份的参数：阻断级 + 条件级（safe 项可由配置文件重新导入，不必备份）
  static Map<String, double> selectSnapshotParams(Map<String, double> params) {
    final result = <String, double>{};
    for (final entry in params.entries) {
      if (ParamImportPolicy.classify(entry.key).cls ==
          ParamImportClass.safe) {
        continue;
      }
      result[entry.key] = entry.value;
      if (result.length >= maxParamsPerSnapshot) break;
    }
    return result;
  }

  /// 保存一份快照，返回是否成功。
  static Future<bool> save({
    required String sourceName,
    required Map<String, double> currentParams,
    StorageService? storage,
  }) async {
    if (currentParams.isEmpty) return false;
    final selected = selectSnapshotParams(currentParams);
    if (selected.isEmpty) return false;

    final svc = storage ?? StorageService();
    try {
      await svc.init();
    } catch (_) {}

    final snapshot = ParamSnapshot(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      sourceName: sourceName,
      createdAt: DateTime.now(),
      params: selected,
    );

    final list = loadAll(svc);
    list.insert(0, snapshot);
    while (list.length > maxKeep) {
      list.removeLast();
    }
    final encoded = jsonEncode(
      list.map((e) => e.toJson()).toList(growable: false),
    );
    final ok = await svc.setString(storageKey, encoded);
    debugPrint('💾 [ParamSnapshot] 已备份 ${selected.length} 项'
        '（来源 $sourceName），结果 $ok');
    return ok;
  }

  /// 读取全部快照（按时间倒序）
  static List<ParamSnapshot> loadAll([StorageService? storage]) {
    final svc = storage ?? StorageService();
    final raw = svc.getString(storageKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      final result = <ParamSnapshot>[];
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          final s = ParamSnapshot.fromJson(item);
          if (s != null) result.add(s);
        } else if (item is Map) {
          final s = ParamSnapshot.fromJson(Map<String, dynamic>.from(item));
          if (s != null) result.add(s);
        }
      }
      result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return result;
    } catch (e) {
      debugPrint('⚠️ [ParamSnapshot] 读取失败: $e');
      return [];
    }
  }

  /// 最近一份快照
  static ParamSnapshot? latest([StorageService? storage]) {
    final list = loadAll(storage);
    return list.isEmpty ? null : list.first;
  }

  static Future<void> clear([StorageService? storage]) async {
    final svc = storage ?? StorageService();
    await svc.remove(storageKey);
  }

  /// 对比快照与本机当前参数，找出关键漂移。
  ///
  /// 只报告"会直接影响飞行安全或必须重新校准"的项，避免刷屏：
  /// - 电池电压/电流系数变化 > 5% → critical
  /// - 罗盘启用状态/器件 ID 变化 → critical
  /// - 机型 / Q_ENABLE 变化 → critical
  /// - 遥控器、舵机行程变化 > 5% → warning
  /// - GPS 类型、串口功能变化 → warning / info
  static List<ParamDrift> detectDrift({
    required Map<String, double> before,
    required Map<String, double> after,
  }) {
    final drifts = <ParamDrift>[];

    void add(String name, double? b, double? a, String category,
        ParamDriftSeverity severity) {
      if (b == null && a == null) return;
      if (b != null && a != null && (b - a).abs() < 1e-6) return;
      drifts.add(ParamDrift(
        name: name,
        before: b,
        after: a,
        category: category,
        severity: severity,
      ));
    }

    bool changedRatio(String name, double threshold) {
      final b = before[name];
      final a = after[name];
      if (b == null || a == null) return false;
      if (b.abs() < 1e-6) return (a - b).abs() > 1e-6;
      return ((a - b).abs() / b.abs()) > threshold;
    }

    // 电池：分压比错 → 电压读数错 → 低压保护失效
    for (final key in const [
      'BATT_VOLT_MULT',
      'BATT2_VOLT_MULT',
      'BATT_AMP_PERVLT',
      'BATT2_AMP_PERVLT',
      'BATT_AMP_OFFSET',
    ]) {
      if (before.containsKey(key) || after.containsKey(key)) {
        if (changedRatio(key, 0.05)) {
          add(key, before[key], after[key], '电池校准',
              ParamDriftSeverity.critical);
        }
      }
    }

    // 罗盘：启用状态与器件 ID
    for (final key in const [
      'COMPASS_USE',
      'COMPASS_USE2',
      'COMPASS_USE3',
      'COMPASS_DEV_ID',
      'COMPASS_DEV_ID2',
      'COMPASS_DEV_ID3',
      'COMPASS_ENABLE',
      'COMPASS_ORIENT',
    ]) {
      if (before.containsKey(key) || after.containsKey(key)) {
        add(key, before[key], after[key], '罗盘',
            ParamDriftSeverity.critical);
      }
    }

    // 机型与 VTOL 开关
    for (final key in const [
      'FRAME_CLASS',
      'FRAME_TYPE',
      'Q_ENABLE',
      'Q_FRAME_CLASS',
    ]) {
      if (before.containsKey(key) || after.containsKey(key)) {
        add(key, before[key], after[key], '机型', ParamDriftSeverity.critical);
      }
    }

    // 遥控器行程（>5% 视为需要重新校准）
    for (var i = 1; i <= 16; i++) {
      for (final suffix in const ['MIN', 'MAX', 'TRIM']) {
        final key = 'RC${i}_$suffix';
        if (!before.containsKey(key) && !after.containsKey(key)) continue;
        if (changedRatio(key, 0.05)) {
          add(key, before[key], after[key], '遥控器行程',
              ParamDriftSeverity.warning);
        }
      }
    }

    // 舵机机械行程
    for (var i = 1; i <= 16; i++) {
      for (final suffix in const ['MIN', 'MAX', 'TRIM']) {
        final key = 'SERVO${i}_$suffix';
        if (!before.containsKey(key) && !after.containsKey(key)) continue;
        if (changedRatio(key, 0.05)) {
          add(key, before[key], after[key], '舵机行程',
              ParamDriftSeverity.warning);
        }
      }
    }

    // GPS 与串口
    for (final key in const [
      'GPS_TYPE',
      'GPS1_TYPE',
      'GPS2_TYPE',
      'GPS_AUTO_CONFIG',
      'ARSPD_TYPE',
      'BATT_MONITOR',
    ]) {
      if (before.containsKey(key) || after.containsKey(key)) {
        add(key, before[key], after[key], '硬件配置',
            ParamDriftSeverity.warning);
      }
    }
    for (var i = 0; i <= 8; i++) {
      final key = 'SERIAL${i}_PROTOCOL';
      if (before.containsKey(key) || after.containsKey(key)) {
        add(key, before[key], after[key], '串口功能',
            ParamDriftSeverity.info);
      }
    }

    drifts.sort((a, b) => ParamDrift.severityRank[a.severity]!
        .compareTo(ParamDrift.severityRank[b.severity]!));
    return drifts;
  }

  /// 只保留 critical/warning，用于界面提示
  static List<ParamDrift> significantDrifts(List<ParamDrift> drifts) =>
      drifts
          .where((d) => d.severity != ParamDriftSeverity.info)
          .toList(growable: false);
}
