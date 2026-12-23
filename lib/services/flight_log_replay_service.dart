import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../models/flight_log_entry.dart';
import '../models/flight_log_metadata.dart';
import '../services/flight_log_service.dart';
import '../services/dataflash_parser.dart';
import '../models/dataflash_entry.dart';

/// 飞行日志回放服务
/// 负责日志回放控制、数据流管理
class FlightLogReplayService extends ChangeNotifier {
  List<FlightLogEntry> _entries = [];
  FlightLogMetadata? _metadata;
  int _currentIndex = 0;
  bool _isPlaying = false;
  bool _isPaused = false;
  double _playbackSpeed = 1.0; // 回放速度倍数
  Timer? _playbackTimer;

  // 数据流通知
  final StreamController<FlightLogEntry> _entryStreamController =
      StreamController<FlightLogEntry>.broadcast();

  /// 加载日志文件
  /// 自动检测文件格式（.json或.bin）并使用相应的解析器
  /// [onProgress] 进度回调（仅对BIN文件有效），参数为 (已解析字节数, 总字节数, 已解析条目数, 进度百分比)
  Future<bool> loadLogFile(
    File logFile, {
    void Function(
            int bytesParsed, int totalBytes, int entriesCount, double progress)?
        onProgress,
  }) async {
    try {
      // 验证文件存在
      if (!await logFile.exists()) {
        debugPrint('❌ [FlightLogReplayService] 日志文件不存在: ${logFile.path}');
        return false;
      }

      // 验证文件大小
      final stat = await logFile.stat();
      if (stat.size == 0) {
        debugPrint('❌ [FlightLogReplayService] 日志文件为空: ${logFile.path}');
        return false;
      }

      // 检测文件格式
      final format = FlightLogService.detectLogFormat(logFile);

      if (format == 'json') {
        return await _loadJsonFile(logFile);
      } else if (format == 'bin') {
        return await _loadBinFile(logFile, onProgress: onProgress);
      } else {
        debugPrint('❌ [FlightLogReplayService] 未知的日志文件格式: ${logFile.path}');
        return false;
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [FlightLogReplayService] 加载日志文件失败: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      return false;
    }
  }

  /// 加载JSON格式日志文件
  Future<bool> _loadJsonFile(File logFile) async {
    try {
      final content = await logFile.readAsString();
      final json = jsonDecode(content) as Map<String, dynamic>;

      // 解析元数据
      final metadataJson = json['metadata'] as Map<String, dynamic>;
      _metadata = FlightLogMetadata.fromJson(metadataJson);

      // 解析条目
      final entriesJson = json['entries'] as List<dynamic>;
      _entries = entriesJson
          .map((e) => FlightLogEntry.fromJson(e as Map<String, dynamic>))
          .toList();

      _currentIndex = 0;
      _isPlaying = false;
      _isPaused = false;

      // 关键修复：与BIN分支保持一致，立即推送首条记录到UI
      // 否则回放界面依赖entryStream的订阅会长期拿不到_currentEntry，表现为“看着没数据”
      if (_entries.isNotEmpty) {
        _entryStreamController.add(_entries[0]);
        debugPrint('📤 [FlightLogReplayService] (JSON) 已发送第一个条目到UI');
      }

      notifyListeners();
      debugPrint(
          '✅ [FlightLogReplayService] 加载JSON日志文件成功: ${_entries.length} 条记录');
      return true;
    } catch (e) {
      debugPrint('❌ [FlightLogReplayService] 加载JSON日志文件失败: $e');
      return false;
    }
  }

  /// 加载BIN格式日志文件（DataFlash格式）
  /// [onProgress] 进度回调，参数为 (已解析字节数, 总字节数, 已解析条目数, 进度百分比)
  Future<bool> _loadBinFile(
    File logFile, {
    void Function(
            int bytesParsed, int totalBytes, int entriesCount, double progress)?
        onProgress,
  }) async {
    try {
      final stat = await logFile.stat();
      debugPrint(
          '📂 [FlightLogReplayService] 开始解析BIN文件: ${logFile.path} (${stat.size / 1024 / 1024}MB)');

      // 使用流式解析（边解析边回调）
      final dataflashEntries = await DataFlashParser.parseFileStream(
        logFile,
        onProgress: (bytesParsed, totalBytes, entriesCount) {
          final progress = totalBytes > 0 ? bytesParsed / totalBytes : 0.0;
          onProgress?.call(bytesParsed, totalBytes, entriesCount, progress);
          // debugPrint('📊 [FlightLogReplayService] 解析进度: ${(progress * 100).toStringAsFixed(1)}% ($entriesCount 条消息)');
        },
        onEntry: (entry) {
          // 可以在这里实时处理每个条目
          // 例如：实时更新UI显示
        },
      );

      if (dataflashEntries.isEmpty) {
        debugPrint('⚠️ [FlightLogReplayService] BIN文件为空或无法解析');
        return false;
      }

      // debugPrint('📊 [FlightLogReplayService] 解析到 ${dataflashEntries.length} 条DataFlash消息');

      // 转换为DataFlashEntryModel
      final collection = DataFlashEntryCollection();
      for (final entry in dataflashEntries) {
        collection.addEntry(DataFlashEntryModel.fromDataFlashEntry(entry));
      }

      // 转换为FlightLogEntry列表
      _entries = collection.toFlightLogEntries();

      if (_entries.isEmpty) {
        debugPrint(
            '⚠️ [FlightLogReplayService] 无法从BIN文件提取有效的飞行数据（可能缺少GPS或ATT消息）');
        return false;
      }

      // 创建元数据（从数据中提取）
      // 注意：DataFlash的时间戳是相对时间（从启动开始的毫秒数），不是Unix时间戳
      final firstEntry = _entries.first;
      final lastEntry = _entries.last;

      // 计算相对时长（毫秒）
      final durationMs = lastEntry.timestamp - firstEntry.timestamp;
      final durationSeconds = durationMs / 1000.0;

      // 使用当前时间作为基准时间（因为DataFlash时间戳是相对时间）
      final now = DateTime.now();
      final startTime = now.subtract(Duration(milliseconds: durationMs));
      final endTime = now;

      _metadata = FlightLogMetadata(
        startTime: startTime.toUtc().toIso8601String(),
        endTime: endTime.toUtc().toIso8601String(),
        duration: durationSeconds,
        entryCount: _entries.length,
        flightMode:
            firstEntry.flightMode.isNotEmpty ? firstEntry.flightMode : null,
        filename: logFile.path.split(Platform.pathSeparator).last,
      );

      // debugPrint('📊 [FlightLogReplayService] 时间戳范围: ${firstEntry.timestamp}ms - ${lastEntry.timestamp}ms, 时长: ${durationSeconds.toStringAsFixed(1)}秒');

      _currentIndex = 0;
      _isPlaying = false;
      _isPaused = false;

      // 立即发送第一个条目，确保UI能显示数据
      if (_entries.isNotEmpty) {
        _entryStreamController.add(_entries[0]);
        debugPrint('📤 [FlightLogReplayService] 已发送第一个条目到UI');
      }

      notifyListeners();
      debugPrint(
          '✅ [FlightLogReplayService] 加载BIN日志文件成功: ${_entries.length} 条记录，时长 ${_metadata!.duration.toStringAsFixed(1)}秒');
      return true;
    } catch (e, stackTrace) {
      debugPrint('❌ [FlightLogReplayService] 加载BIN日志文件失败: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      return false;
    }
  }

  /// 开始回放
  void play() {
    if (_entries.isEmpty) {
      debugPrint('⚠️ [FlightLogReplayService] 没有可回放的数据');
      return;
    }

    if (_isPlaying && !_isPaused) {
      return; // 已在播放
    }

    _isPlaying = true;
    _isPaused = false;

    // 如果已到末尾，从头开始
    if (_currentIndex >= _entries.length) {
      _currentIndex = 0;
    }

    // 立即发送当前条目（确保UI能立即显示数据）
    if (_currentIndex < _entries.length) {
      _entryStreamController.add(_entries[_currentIndex]);
    }

    notifyListeners();
    _startPlaybackTimer();
  }

  /// 暂停
  void pause() {
    _isPaused = true;
    _playbackTimer?.cancel();
    _playbackTimer = null;
    notifyListeners();
  }

  /// 停止
  void stop() {
    _isPlaying = false;
    _isPaused = false;
    _currentIndex = 0;
    _playbackTimer?.cancel();
    _playbackTimer = null;

    // 发送第一个条目（重置到开始位置）
    if (_entries.isNotEmpty) {
      _entryStreamController.add(_entries[0]);
    }

    notifyListeners();
  }

  /// 跳转到指定位置（0.0-1.0）
  void seek(double position) {
    if (_entries.isEmpty) {
      debugPrint('⚠️ [FlightLogReplayService] seek: 没有数据');
      return;
    }

    final targetIndex = (position * (_entries.length - 1))
        .round()
        .clamp(0, _entries.length - 1);
    _currentIndex = targetIndex;

    // 发送当前条目
    if (_currentIndex < _entries.length) {
      _entryStreamController.add(_entries[_currentIndex]);
      debugPrint(
          '📍 [FlightLogReplayService] 跳转到位置: $position, 索引: $_currentIndex/${_entries.length}');
    }

    notifyListeners();
  }

  /// 设置回放速度
  void setSpeed(double speed) {
    _playbackSpeed = speed.clamp(0.25, 4.0);

    // 如果正在播放，重启定时器以Apply新速度
    if (_isPlaying && !_isPaused) {
      _playbackTimer?.cancel();
      _startPlaybackTimer();
    }

    notifyListeners();
  }

  /// 开始播放定时器
  void _startPlaybackTimer() {
    if (_entries.isEmpty) return;

    // 计算时间间隔（5Hz = 200ms，根据速度调整）
    const baseInterval = 200; // 毫秒
    final interval = (baseInterval / _playbackSpeed).round();

    _playbackTimer = Timer.periodic(Duration(milliseconds: interval), (timer) {
      if (_currentIndex >= _entries.length) {
        // 播放完成
        stop();
        return;
      }

      // 发送当前条目
      _entryStreamController.add(_entries[_currentIndex]);

      _currentIndex++;

      if (_currentIndex >= _entries.length) {
        // 播放完成
        stop();
      } else {
        notifyListeners();
      }
    });
  }

  /// 获取当前条目
  FlightLogEntry? get currentEntry {
    if (_currentIndex < 0 || _currentIndex >= _entries.length) {
      return null;
    }
    return _entries[_currentIndex];
  }

  /// 获取进度（0.0-1.0）
  double get progress {
    if (_entries.isEmpty) return 0.0;
    return _currentIndex / _entries.length;
  }

  /// 获取当前时间（秒）
  double get currentTime {
    if (_entries.isEmpty || _metadata == null) return 0.0;
    if (_currentIndex == 0) return 0.0;

    // 使用相对时间戳计算当前时间
    final firstEntry = _entries.first;
    final currentEntry = _currentIndex < _entries.length
        ? _entries[_currentIndex]
        : _entries.last;
    final timeDiff = currentEntry.timestamp - firstEntry.timestamp;
    return timeDiff / 1000.0; // 转换为秒
  }

  /// 获取总时长（秒）
  double get totalDuration {
    return _metadata?.duration ?? 0.0;
  }

  /// 是否正在播放
  bool get isPlaying => _isPlaying && !_isPaused;

  /// 是否已暂停
  bool get isPaused => _isPaused;

  /// 回放速度
  double get playbackSpeed => _playbackSpeed;

  /// 元数据
  FlightLogMetadata? get metadata => _metadata;

  /// 条目数量
  int get entryCount => _entries.length;

  /// 当前回放索引
  int get currentIndex => _currentIndex;

  /// 获取所有条目（只读）
  List<FlightLogEntry> get entries => List.unmodifiable(_entries);

  /// 根据日志条目的 mavType 推荐 3D 飞机模型名（与 INAV 一致：flying_wing / quad_x 等）
  /// MAV_TYPE: 1=固定翼, 2=多旋翼, 3/4=直升机；0=未知时默认固定翼，避免固定翼日志误显多旋翼
  String get suggestedAircraftModelName {
    if (_entries.isEmpty) return 'quad_x';
    // 优先取第一个非 0 的 mavType（避免 JSON 或解析未填时全为 0）；若全为 0 则按固定翼处理
    int mavType = _entries.first.mavType;
    if (mavType == 0 && _entries.length > 1) {
      for (var i = 0; i < _entries.length && i < 50; i++) {
        if (_entries[i].mavType != 0) {
          mavType = _entries[i].mavType;
          break;
        }
      }
    }
    if (mavType == 1) return 'flying_wing'; // 固定翼
    if (mavType == 2 || mavType == 3 || mavType == 4)
      return 'quad_x'; // 多旋翼/直升机
    // 未知(0)或其它类型默认固定翼，避免固定翼日志被显示成多旋翼
    return 'flying_wing';
  }

  /// 数据流
  Stream<FlightLogEntry> get entryStream => _entryStreamController.stream;

  /// 清理资源
  @override
  void dispose() {
    _playbackTimer?.cancel();
    _entryStreamController.close();
    super.dispose();
  }
}
