import '../utils/app_text.dart';
import 'package:flutter/foundation.dart';

/// 性能监控工具
/// 用于分析数据接收、解析和UI刷新的性能瓶颈
class PerformanceMonitor {
  static final PerformanceMonitor _instance = PerformanceMonitor._internal();
  factory PerformanceMonitor() => _instance;
  PerformanceMonitor._internal();

  static const String scenarioMainMapVideo = 'main_map_video';
  static const String scenarioParamLoadBle = 'param_load_ble';
  static const String scenarioParamLoadUsb = 'param_load_usb';
  static const String scenarioVideoOnly = 'video_only';
  static const String scenarioConnectionPage = 'connection_page_bootstrap';
  static const String scenarioFcSettingsOpen = 'fc_settings_open';
  static const String scenarioFcCategorySwitch = 'fc_category_switch';
  static const String scenarioParamTableCategorize = 'param_table_categorize';

  // 场景化计数：debug/profile 下用于定位热点，release 直接跳过。
  final Map<String, int> _scenarioCounters = {};
  final Map<String, DateTime> _scenarioStartedAt = {};

  void startScenario(String scenario) {
    if (kReleaseMode) return;
    _scenarioStartedAt[scenario] = DateTime.now();
  }

  void stopScenario(String scenario) {
    if (kReleaseMode) return;
    _scenarioStartedAt.remove(scenario);
  }

  void recordScenarioEvent(String scenario, String event, [int count = 1]) {
    if (kReleaseMode) return;
    final key = '$scenario.$event';
    _scenarioCounters[key] = (_scenarioCounters[key] ?? 0) + count;
  }

  Map<String, dynamic> getScenarioReport() {
    if (kReleaseMode) return const {};
    final now = DateTime.now();
    return {
      'activeScenarios': _scenarioStartedAt.map(
        (key, value) => MapEntry(key, now.difference(value).inSeconds),
      ),
      'counters': Map<String, int>.from(_scenarioCounters),
    };
  }

  // 数据接收统计
  int _dataReceivedCount = 0;
  DateTime? _lastDataReceivedTime;
  final List<Duration> _dataReceiveIntervals = [];

  // 数据解析统计
  int _dataParsedCount = 0;
  DateTime? _lastDataParsedTime;
  final List<Duration> _dataParseIntervals = [];

  // 消息解析耗时统计（按消息类型）
  final Map<int, List<Duration>> _messageParseDurations =
      {}; // messageId -> [耗时列表]
  final Map<int, int> _messageParseCounts = {}; // messageId -> 解析次数
  DateTime? _parseStartTime; // 当前解析开始时间

  // ATTITUDE消息接收统计（专门用于诊断地平仪刷新问题）
  int _attitudeMessageCount = 0;
  DateTime? _lastAttitudeMessageTime;
  final List<Duration> _attitudeMessageIntervals = [];

  // ATTITUDE_QUATERNION消息接收统计（作为ATTITUDE的替代数据源）
  int _attitudeQuaternionMessageCount = 0;
  DateTime? _lastAttitudeQuaternionMessageTime;
  final List<Duration> _attitudeQuaternionMessageIntervals = [];

  // UI刷新统计
  int _uiUpdateCount = 0;
  DateTime? _lastUiUpdateTime;
  final List<Duration> _uiUpdateIntervals = [];

  // 关键数据更新统计
  int _criticalUpdateCount = 0;
  DateTime? _lastCriticalUpdateTime;
  final List<Duration> _criticalUpdateIntervals = [];

  // 非关键数据更新统计
  int _nonCriticalUpdateCount = 0;
  DateTime? _lastNonCriticalUpdateTime;
  final List<Duration> _nonCriticalUpdateIntervals = [];

  // MAVLink 批解析基线：用于区分批大小、解析耗时和实际走到的解析路径。
  int _mavlinkBatchCount = 0;
  int _mavlinkTotalBytes = 0;
  int _mavlinkMaxBatchBytes = 0;
  final List<Duration> _mavlinkBatchDurations = [];
  final Map<String, int> _mavlinkParsePathCounts = {};

  // 被主动跳过的遥测包原因，例如 MSP、启动文本、unknown 下的 MSP 帧等。
  final Map<String, int> _telemetrySkipCounts = {};

  // 通用耗时采样，用于地图移动、视频 hint、后台接口等低频场景。
  final Map<String, List<Duration>> _operationDurations = {};

  // 统计窗口大小（保留最近N次记录）
  static const int _maxIntervals = 100;

  /// 记录数据接收
  void recordDataReceived() {
    if (kReleaseMode) return;
    _dataReceivedCount++;
    final now = DateTime.now();
    if (_lastDataReceivedTime != null) {
      final interval = now.difference(_lastDataReceivedTime!);
      _dataReceiveIntervals.add(interval);
      if (_dataReceiveIntervals.length > _maxIntervals) {
        _dataReceiveIntervals.removeAt(0);
      }
    }
    _lastDataReceivedTime = now;
  }

  /// 记录数据解析开始
  void recordParseStart() {
    if (kReleaseMode) return;
    _parseStartTime = DateTime.now();
  }

  /// 记录数据解析完成（带消息ID和耗时）
  void recordDataParsed({int? messageId, Duration? duration}) {
    if (kReleaseMode) return;
    _dataParsedCount++;
    final now = DateTime.now();

    // 计算解析耗时
    Duration? parseDuration = duration;
    if (parseDuration == null && _parseStartTime != null) {
      parseDuration = now.difference(_parseStartTime!);
    }

    // 如果提供了messageId和耗时，记录该消息类型的解析耗时
    if (messageId != null && parseDuration != null) {
      if (!_messageParseDurations.containsKey(messageId)) {
        _messageParseDurations[messageId] = [];
        _messageParseCounts[messageId] = 0;
      }
      _messageParseDurations[messageId]!.add(parseDuration);
      _messageParseCounts[messageId] =
          (_messageParseCounts[messageId] ?? 0) + 1;

      // 限制每个消息类型的记录数量
      if (_messageParseDurations[messageId]!.length > _maxIntervals) {
        _messageParseDurations[messageId]!.removeAt(0);
      }

      // 专门跟踪ATTITUDE消息（ID=30）的接收频率
      if (messageId == 30) {
        _attitudeMessageCount++;
        if (_lastAttitudeMessageTime != null) {
          final interval = now.difference(_lastAttitudeMessageTime!);
          _attitudeMessageIntervals.add(interval);
          if (_attitudeMessageIntervals.length > _maxIntervals) {
            _attitudeMessageIntervals.removeAt(0);
          }
        }
        _lastAttitudeMessageTime = now;
      }

      // 专门跟踪ATTITUDE_QUATERNION消息（ID=31）的接收频率（作为ATTITUDE的替代数据源）
      if (messageId == 31) {
        _attitudeQuaternionMessageCount++;
        if (_lastAttitudeQuaternionMessageTime != null) {
          final interval = now.difference(_lastAttitudeQuaternionMessageTime!);
          _attitudeQuaternionMessageIntervals.add(interval);
          if (_attitudeQuaternionMessageIntervals.length > _maxIntervals) {
            _attitudeQuaternionMessageIntervals.removeAt(0);
          }
        }
        _lastAttitudeQuaternionMessageTime = now;
      }
    }

    if (_lastDataParsedTime != null) {
      final interval = now.difference(_lastDataParsedTime!);
      _dataParseIntervals.add(interval);
      if (_dataParseIntervals.length > _maxIntervals) {
        _dataParseIntervals.removeAt(0);
      }
    }
    _lastDataParsedTime = now;
    _parseStartTime = null;
  }

  /// 记录数据解析（兼容旧接口）
  void recordDataParsedLegacy() {
    if (kReleaseMode) return;
    recordDataParsed();
  }

  /// 记录UI更新
  void recordUiUpdate({bool isCritical = false}) {
    if (kReleaseMode) return;
    _uiUpdateCount++;
    final now = DateTime.now();

    if (isCritical) {
      _criticalUpdateCount++;
      if (_lastCriticalUpdateTime != null) {
        final interval = now.difference(_lastCriticalUpdateTime!);
        _criticalUpdateIntervals.add(interval);
        if (_criticalUpdateIntervals.length > _maxIntervals) {
          _criticalUpdateIntervals.removeAt(0);
        }
      }
      _lastCriticalUpdateTime = now;
    } else {
      _nonCriticalUpdateCount++;
      if (_lastNonCriticalUpdateTime != null) {
        final interval = now.difference(_lastNonCriticalUpdateTime!);
        _nonCriticalUpdateIntervals.add(interval);
        if (_nonCriticalUpdateIntervals.length > _maxIntervals) {
          _nonCriticalUpdateIntervals.removeAt(0);
        }
      }
      _lastNonCriticalUpdateTime = now;
    }

    if (_lastUiUpdateTime != null) {
      final interval = now.difference(_lastUiUpdateTime!);
      _uiUpdateIntervals.add(interval);
      if (_uiUpdateIntervals.length > _maxIntervals) {
        _uiUpdateIntervals.removeAt(0);
      }
    }
    _lastUiUpdateTime = now;
  }

  /// 记录 MAVLink parser 一次 parseData 批处理的基线数据。
  void recordMavlinkParseBatch({
    required int bytes,
    required String path,
    required Duration duration,
    bool copiedToUint8List = false,
    bool byteWisePreferred = false,
  }) {
    if (kReleaseMode) return;
    _mavlinkBatchCount++;
    _mavlinkTotalBytes += bytes;
    if (bytes > _mavlinkMaxBatchBytes) {
      _mavlinkMaxBatchBytes = bytes;
    }
    _mavlinkBatchDurations.add(duration);
    if (_mavlinkBatchDurations.length > _maxIntervals) {
      _mavlinkBatchDurations.removeAt(0);
    }

    final tags = <String>[
      path,
      copiedToUint8List ? 'copy' : 'no_copy',
      byteWisePreferred ? 'bytewise_preferred' : 'batch_preferred',
    ];
    final key = tags.join('.');
    _mavlinkParsePathCounts[key] = (_mavlinkParsePathCounts[key] ?? 0) + 1;
  }

  /// 记录遥测包被跳过的原因，帮助区分“解析慢”和“被策略跳过”。
  void recordTelemetrySkip(String reason) {
    if (kReleaseMode) return;
    _telemetrySkipCounts[reason] = (_telemetrySkipCounts[reason] ?? 0) + 1;
  }

  /// 记录低频操作耗时，例如后台接口、地图刷新、视频状态切换。
  void recordOperationDuration(String operation, Duration duration) {
    if (kReleaseMode) return;
    final samples = _operationDurations.putIfAbsent(operation, () => []);
    samples.add(duration);
    if (samples.length > _maxIntervals) {
      samples.removeAt(0);
    }
  }

  /// 记录飞控设置菜单从点击到关键帧的耗时，并按目标页统计次数。
  void recordFcCategorySwitchPhase({
    required String phase,
    required String screenId,
    required Duration duration,
  }) {
    if (kReleaseMode) return;
    recordOperationDuration(
      '$scenarioFcCategorySwitch.$phase',
      duration,
    );
    recordScenarioEvent(
      scenarioFcCategorySwitch,
      '$phase.$screenId',
    );
  }

  /// 创建一个低频操作计时器。release 下仍返回 Stopwatch，但停止时会跳过记录。
  Stopwatch startOperation() => Stopwatch()..start();

  /// 停止并记录由 [startOperation] 创建的计时器。
  void stopOperation(String operation, Stopwatch stopwatch) {
    if (kReleaseMode) return;
    stopwatch.stop();
    recordOperationDuration(operation, stopwatch.elapsed);
  }

  /// 计算平均间隔（毫秒）
  double _calculateAverageInterval(List<Duration> intervals) {
    if (intervals.isEmpty) return 0.0;
    final total = intervals.fold<int>(0, (sum, d) => sum + d.inMilliseconds);
    return total / intervals.length;
  }

  /// 计算最小间隔（毫秒）
  double _calculateMinInterval(List<Duration> intervals) {
    if (intervals.isEmpty) return 0.0;
    return intervals
        .map((d) => d.inMilliseconds)
        .reduce((a, b) => a < b ? a : b)
        .toDouble();
  }

  /// 计算最大间隔（毫秒）
  double _calculateMaxInterval(List<Duration> intervals) {
    if (intervals.isEmpty) return 0.0;
    return intervals
        .map((d) => d.inMilliseconds)
        .reduce((a, b) => a > b ? a : b)
        .toDouble();
  }

  /// 计算平均耗时（毫秒）
  double _calculateAverageDuration(List<Duration> durations) {
    if (durations.isEmpty) return 0.0;
    final total = durations.fold<int>(0, (sum, d) => sum + d.inMicroseconds);
    return total / durations.length / 1000.0; // 转换为毫秒
  }

  /// 计算最大耗时（毫秒）
  double _calculateMaxDuration(List<Duration> durations) {
    if (durations.isEmpty) return 0.0;
    return durations
        .map((d) => d.inMicroseconds / 1000.0)
        .reduce((a, b) => a > b ? a : b);
  }

  /// 获取消息类型名称
  String _getMessageName(int messageId) {
    const messageNames = {
      0: 'HEARTBEAT',
      1: 'SYS_STATUS',
      30: 'ATTITUDE',
      31: 'ATTITUDE_QUATERNION',
      33: 'GLOBAL_POSITION_INT',
      74: 'VFR_HUD',
      24: 'GPS_RAW_INT',
      65: 'RC_CHANNELS',
      35: 'SERVO_OUTPUT_RAW',
    };
    return messageNames[messageId] ?? 'MSG_$messageId';
  }

  /// 获取性能报告
  Map<String, dynamic> getPerformanceReport() {
    final dataReceiveAvg = _calculateAverageInterval(_dataReceiveIntervals);
    final dataReceiveMin = _calculateMinInterval(_dataReceiveIntervals);
    final dataReceiveMax = _calculateMaxInterval(_dataReceiveIntervals);
    final dataReceiveFps = dataReceiveAvg > 0 ? 1000.0 / dataReceiveAvg : 0.0;

    final dataParseAvg = _calculateAverageInterval(_dataParseIntervals);
    final dataParseMin = _calculateMinInterval(_dataParseIntervals);
    final dataParseMax = _calculateMaxInterval(_dataParseIntervals);
    final dataParseFps = dataParseAvg > 0 ? 1000.0 / dataParseAvg : 0.0;

    final uiUpdateAvg = _calculateAverageInterval(_uiUpdateIntervals);
    final uiUpdateMin = _calculateMinInterval(_uiUpdateIntervals);
    final uiUpdateMax = _calculateMaxInterval(_uiUpdateIntervals);
    final uiUpdateFps = uiUpdateAvg > 0 ? 1000.0 / uiUpdateAvg : 0.0;

    final criticalUpdateAvg =
        _calculateAverageInterval(_criticalUpdateIntervals);
    final criticalUpdateMin = _calculateMinInterval(_criticalUpdateIntervals);
    final criticalUpdateMax = _calculateMaxInterval(_criticalUpdateIntervals);
    final criticalUpdateFps =
        criticalUpdateAvg > 0 ? 1000.0 / criticalUpdateAvg : 0.0;

    final nonCriticalUpdateAvg =
        _calculateAverageInterval(_nonCriticalUpdateIntervals);
    final nonCriticalUpdateMin =
        _calculateMinInterval(_nonCriticalUpdateIntervals);
    final nonCriticalUpdateMax =
        _calculateMaxInterval(_nonCriticalUpdateIntervals);
    final nonCriticalUpdateFps =
        nonCriticalUpdateAvg > 0 ? 1000.0 / nonCriticalUpdateAvg : 0.0;

    return {
      '数据接收': {
        '总次数': _dataReceivedCount,
        '平均间隔(ms)': dataReceiveAvg.toStringAsFixed(2),
        '最小间隔(ms)': dataReceiveMin.toStringAsFixed(2),
        '最大间隔(ms)': dataReceiveMax.toStringAsFixed(2),
        '频率(fps)': dataReceiveFps.toStringAsFixed(2),
        '最后接收时间': _lastDataReceivedTime?.toString() ?? AppText.ui('无'),
      },
      '数据解析': {
        '总次数': _dataParsedCount,
        '平均间隔(ms)': dataParseAvg.toStringAsFixed(2),
        '最小间隔(ms)': dataParseMin.toStringAsFixed(2),
        '最大间隔(ms)': dataParseMax.toStringAsFixed(2),
        '频率(fps)': dataParseFps.toStringAsFixed(2),
        '最后解析时间': _lastDataParsedTime?.toString() ?? AppText.ui('无'),
      },
      'UI刷新': {
        '总次数': _uiUpdateCount,
        '平均间隔(ms)': uiUpdateAvg.toStringAsFixed(2),
        '最小间隔(ms)': uiUpdateMin.toStringAsFixed(2),
        '最大间隔(ms)': uiUpdateMax.toStringAsFixed(2),
        '频率(fps)': uiUpdateFps.toStringAsFixed(2),
        '最后刷新时间': _lastUiUpdateTime?.toString() ?? AppText.ui('无'),
      },
      '关键数据更新': {
        '总次数': _criticalUpdateCount,
        '平均间隔(ms)': criticalUpdateAvg.toStringAsFixed(2),
        '最小间隔(ms)': criticalUpdateMin.toStringAsFixed(2),
        '最大间隔(ms)': criticalUpdateMax.toStringAsFixed(2),
        '频率(fps)': criticalUpdateFps.toStringAsFixed(2),
        '最后更新时间': _lastCriticalUpdateTime?.toString() ?? AppText.ui('无'),
      },
      '非关键数据更新': {
        '总次数': _nonCriticalUpdateCount,
        '平均间隔(ms)': nonCriticalUpdateAvg.toStringAsFixed(2),
        '最小间隔(ms)': nonCriticalUpdateMin.toStringAsFixed(2),
        '最大间隔(ms)': nonCriticalUpdateMax.toStringAsFixed(2),
        '频率(fps)': nonCriticalUpdateFps.toStringAsFixed(2),
        '最后更新时间': _lastNonCriticalUpdateTime?.toString() ?? AppText.ui('无'),
      },
      '场景计数': getScenarioReport(),
      'MAVLink批解析': {
        '总批次数': _mavlinkBatchCount,
        '总字节数': _mavlinkTotalBytes,
        '平均批大小(bytes)': _mavlinkBatchCount > 0
            ? (_mavlinkTotalBytes / _mavlinkBatchCount).toStringAsFixed(2)
            : '0.00',
        '最大批大小(bytes)': _mavlinkMaxBatchBytes,
        '平均耗时(ms)': _calculateAverageDuration(_mavlinkBatchDurations)
            .toStringAsFixed(3),
        '最大耗时(ms)':
            _calculateMaxDuration(_mavlinkBatchDurations).toStringAsFixed(3),
        '解析路径': Map<String, int>.from(_mavlinkParsePathCounts),
      },
      '遥测跳过原因': Map<String, int>.from(_telemetrySkipCounts),
      '操作耗时': _operationDurations.map(
        (key, value) => MapEntry(key, {
          '次数': value.length,
          '平均耗时(ms)': _calculateAverageDuration(value).toStringAsFixed(3),
          '最大耗时(ms)': _calculateMaxDuration(value).toStringAsFixed(3),
        }),
      ),
    };
  }

  /// 打印性能报告
  void printPerformanceReport() {
    final report = getPerformanceReport();
    debugPrint('═══════════════════════════════════════════════════════════');
    debugPrint('📊 性能监控报告');
    debugPrint('═══════════════════════════════════════════════════════════');

    for (final entry in report.entries) {
      debugPrint('\n【${entry.key}】');
      for (final metric in entry.value.entries) {
        debugPrint('  ${metric.key}: ${metric.value}');
      }
    }

    debugPrint('\n═══════════════════════════════════════════════════════════');
    debugPrint('💡 性能分析：');

    // 分析数据接收速度
    final dataReceiveFps =
        double.tryParse(report[AppText.ui('数据接收')]?[AppText.ui('频率(fps)')] ?? '0') ?? 0.0;
    if (dataReceiveFps < 10) {
      debugPrint(
          '⚠️  数据接收速度慢：${dataReceiveFps.toStringAsFixed(2)}fps（建议>10fps）');
    } else if (dataReceiveFps < 50) {
      debugPrint(
          '⚠️  数据接收速度一般：${dataReceiveFps.toStringAsFixed(2)}fps（建议>50fps）');
    } else {
      debugPrint('✅ 数据接收速度正常：${dataReceiveFps.toStringAsFixed(2)}fps');
    }

    // 分析数据解析速度
    final dataParseFps =
        double.tryParse(report[AppText.ui('数据解析')]?[AppText.ui('频率(fps)')] ?? '0') ?? 0.0;
    if (dataParseFps < 10) {
      debugPrint('⚠️  数据解析速度慢：${dataParseFps.toStringAsFixed(2)}fps（建议>10fps）');
    } else if (dataParseFps < 50) {
      debugPrint(
          '⚠️  数据解析速度一般：${dataParseFps.toStringAsFixed(2)}fps（建议>50fps）');
    } else {
      debugPrint('✅ 数据解析速度正常：${dataParseFps.toStringAsFixed(2)}fps');
    }

    // 分析UI刷新速度
    final uiUpdateFps =
        double.tryParse(report[AppText.ui('UI刷新')]?[AppText.ui('频率(fps)')] ?? '0') ?? 0.0;
    final criticalUpdateFps =
        double.tryParse(report[AppText.ui('关键数据更新')]?[AppText.ui('频率(fps)')] ?? '0') ?? 0.0;

    if (uiUpdateFps < 10) {
      debugPrint('⚠️  UI刷新速度慢：${uiUpdateFps.toStringAsFixed(2)}fps（建议>10fps）');
    } else if (uiUpdateFps < 30) {
      debugPrint('⚠️  UI刷新速度一般：${uiUpdateFps.toStringAsFixed(2)}fps（建议>30fps）');
    } else {
      debugPrint('✅ UI刷新速度正常：${uiUpdateFps.toStringAsFixed(2)}fps');
    }

    if (criticalUpdateFps < 30) {
      debugPrint(
          '⚠️  关键数据刷新速度慢：${criticalUpdateFps.toStringAsFixed(2)}fps（建议>30fps）');
    } else if (criticalUpdateFps < 50) {
      debugPrint(
          '⚠️  关键数据刷新速度一般：${criticalUpdateFps.toStringAsFixed(2)}fps（建议>50fps）');
    } else {
      debugPrint('✅ 关键数据刷新速度正常：${criticalUpdateFps.toStringAsFixed(2)}fps');
    }

    // 分析瓶颈
    debugPrint('\n🔍 瓶颈分析：');
    if (dataReceiveFps < dataParseFps * 0.8) {
      debugPrint('  ⚠️  数据接收是瓶颈（接收速度 < 解析速度）');
    } else if (dataParseFps < uiUpdateFps * 0.8) {
      debugPrint('  ⚠️  数据解析是瓶颈（解析速度 < UI刷新速度）');
    } else if (uiUpdateFps < criticalUpdateFps * 0.8) {
      debugPrint('  ⚠️  UI刷新是瓶颈（UI刷新速度 < 关键数据更新速度）');
    } else {
      debugPrint('  ✅ 无明显瓶颈，各环节速度匹配');
    }

    // ATTITUDE_QUATERNION消息接收频率分析（作为ATTITUDE的替代数据源）
    if (_attitudeQuaternionMessageCount > 0) {
      final quatAvgInterval =
          _calculateAverageInterval(_attitudeQuaternionMessageIntervals);
      final quatMinInterval =
          _calculateMinInterval(_attitudeQuaternionMessageIntervals);
      final quatMaxInterval =
          _calculateMaxInterval(_attitudeQuaternionMessageIntervals);
      final quatFps = quatAvgInterval > 0 ? 1000.0 / quatAvgInterval : 0.0;

      debugPrint('\n🔄 ATTITUDE_QUATERNION消息接收分析（地平仪替代数据源）：');
      debugPrint('  接收次数: $_attitudeQuaternionMessageCount');
      debugPrint('  平均间隔: ${quatAvgInterval.toStringAsFixed(2)}ms');
      debugPrint('  最小间隔: ${quatMinInterval.toStringAsFixed(2)}ms');
      debugPrint('  最大间隔: ${quatMaxInterval.toStringAsFixed(2)}ms');
      debugPrint('  接收频率: ${quatFps.toStringAsFixed(2)}fps');

      if (quatFps >= 20) {
        debugPrint('  ✅ ATTITUDE_QUATERNION消息接收频率正常，可以作为地平仪数据源');
      } else if (quatFps > 0) {
        debugPrint('  ⚠️  ATTITUDE_QUATERNION消息接收频率较低，但可以作为补充数据源');
      }
    }

    // ATTITUDE消息接收频率分析（专门用于诊断地平仪刷新问题）
    if (_attitudeMessageCount > 0) {
      final attitudeAvgInterval =
          _calculateAverageInterval(_attitudeMessageIntervals);
      final attitudeMinInterval =
          _calculateMinInterval(_attitudeMessageIntervals);
      final attitudeMaxInterval =
          _calculateMaxInterval(_attitudeMessageIntervals);
      final attitudeFps =
          attitudeAvgInterval > 0 ? 1000.0 / attitudeAvgInterval : 0.0;

      debugPrint('\n🎯 ATTITUDE消息接收分析（地平仪数据源）：');
      debugPrint('  接收次数: $_attitudeMessageCount');
      debugPrint('  平均间隔: ${attitudeAvgInterval.toStringAsFixed(2)}ms');
      debugPrint('  最小间隔: ${attitudeMinInterval.toStringAsFixed(2)}ms');
      debugPrint('  最大间隔: ${attitudeMaxInterval.toStringAsFixed(2)}ms');
      debugPrint('  接收频率: ${attitudeFps.toStringAsFixed(2)}fps');

      if (attitudeFps < 5) {
        debugPrint('  ❌ ATTITUDE消息接收频率极低（<5fps），地平仪刷新会很慢！');
        debugPrint('     可能原因：');
        debugPrint('       1. 飞控未解锁（未解锁时可能不发送或频率很低）');
        debugPrint('       2. 数据流请求被飞控忽略或重置');
        debugPrint('       3. 飞控固件配置限制了数据流频率');
        debugPrint('     解决方案：');
        debugPrint('       1. 尝试解锁飞控（解锁后ATTITUDE消息频率通常会提高）');
        debugPrint('       2. 检查数据流请求是否成功（查看日志中的"✅ [数据流]"消息）');
        debugPrint('       3. 系统已自动每30秒重新请求数据流，请等待下次请求');
      } else if (attitudeFps < 20) {
        debugPrint('  ⚠️  ATTITUDE消息接收频率较低（<20fps），地平仪可能不够流畅');
        debugPrint('     建议：检查数据流请求频率设置（应≥50Hz）');
        debugPrint('     系统已自动每30秒重新请求数据流，请等待下次请求');
      } else if (attitudeFps < 40) {
        debugPrint('  ⚠️  ATTITUDE消息接收频率一般（<40fps），地平仪可能不够流畅');
        debugPrint('     建议：提高数据流请求频率到50Hz');
        debugPrint('     系统已自动每30秒重新请求数据流，请等待下次请求');
      } else {
        debugPrint('  ✅ ATTITUDE消息接收频率正常（≥40fps），地平仪应该流畅');
      }
    } else {
      debugPrint('\n❌ ATTITUDE消息接收分析：');
      debugPrint('  未收到任何ATTITUDE消息！');
      debugPrint('  这会导致地平仪无法更新！');
      debugPrint('  可能原因：');
      debugPrint('    1. 飞控未解锁（未解锁时可能不发送ATTITUDE消息）');
      debugPrint('    2. 数据流请求未成功发送');
      debugPrint('    3. 飞控固件配置问题');
      debugPrint('  解决方案：');
      debugPrint('    1. 尝试解锁飞控（解锁后通常会开始发送ATTITUDE消息）');
      debugPrint('    2. 检查数据流请求是否成功（查看日志中的"✅ [数据流]"消息）');
      debugPrint('    3. 系统已自动每30秒重新请求数据流，请等待下次请求');
    }

    // 消息解析耗时分析
    if (_messageParseDurations.isNotEmpty) {
      debugPrint('\n📊 消息解析耗时分析：');
      final sortedMessages = _messageParseDurations.entries.toList()
        ..sort((a, b) {
          final avgA = _calculateAverageDuration(a.value);
          final avgB = _calculateAverageDuration(b.value);
          return avgB.compareTo(avgA); // 按平均耗时降序
        });

      for (final entry in sortedMessages.take(10)) {
        // 只显示前10个最耗时的消息类型
        final messageId = entry.key;
        final durations = entry.value;
        final count = _messageParseCounts[messageId] ?? 0;
        final avgDuration = _calculateAverageDuration(durations);
        final maxDuration = _calculateMaxDuration(durations);
        final messageName = _getMessageName(messageId);

        debugPrint('  $messageName (ID=$messageId):');
        debugPrint('    解析次数: $count');
        debugPrint('    平均耗时: ${avgDuration.toStringAsFixed(2)}ms');
        debugPrint('    最大耗时: ${maxDuration.toStringAsFixed(2)}ms');

        if (avgDuration > 5.0) {
          debugPrint('    ⚠️  解析耗时较长（>5ms），可能影响性能');
        } else if (avgDuration > 1.0) {
          debugPrint('    ⚠️  解析耗时一般（>1ms）');
        } else {
          debugPrint('    ✅ 解析耗时正常（<1ms）');
        }
      }
    }

    debugPrint('═══════════════════════════════════════════════════════════\n');
  }

  /// 重置统计
  void reset() {
    _dataReceivedCount = 0;
    _lastDataReceivedTime = null;
    _dataReceiveIntervals.clear();

    _dataParsedCount = 0;
    _lastDataParsedTime = null;
    _dataParseIntervals.clear();
    _parseStartTime = null;
    _messageParseDurations.clear();
    _messageParseCounts.clear();

    _uiUpdateCount = 0;
    _lastUiUpdateTime = null;
    _uiUpdateIntervals.clear();

    _criticalUpdateCount = 0;
    _lastCriticalUpdateTime = null;
    _criticalUpdateIntervals.clear();

    _nonCriticalUpdateCount = 0;
    _lastNonCriticalUpdateTime = null;
    _nonCriticalUpdateIntervals.clear();

    _attitudeMessageCount = 0;
    _lastAttitudeMessageTime = null;
    _attitudeMessageIntervals.clear();

    _attitudeQuaternionMessageCount = 0;
    _lastAttitudeQuaternionMessageTime = null;
    _attitudeQuaternionMessageIntervals.clear();

    _scenarioCounters.clear();
    _scenarioStartedAt.clear();

    _mavlinkBatchCount = 0;
    _mavlinkTotalBytes = 0;
    _mavlinkMaxBatchBytes = 0;
    _mavlinkBatchDurations.clear();
    _mavlinkParsePathCounts.clear();
    _telemetrySkipCounts.clear();
    _operationDurations.clear();
  }
}
