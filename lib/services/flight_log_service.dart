import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/flight_log_entry.dart';
import '../models/flight_log_metadata.dart';
import '../models/telemetry_data.dart';
import '../services/dataflash_parser.dart';
import '../models/dataflash_entry.dart';
import 'ardupilot_log_pid/ardupilot_tlog_parser.dart';

/// 后台 isolate 入口：解析 BIN 文件并返回元数据。
/// 必须是顶层函数才能被 [compute] 使用。BIN 解析是纯 Dart + 文件 IO，可安全在 isolate 中执行。
Future<FlightLogMetadata?> _parseBinMetadataIsolate(String filePath) {
  return FlightLogService.loadExternalBinFile(File(filePath));
}

Future<FlightLogMetadata?> _parseTlogMetadataIsolate(String filePath) {
  return FlightLogService.loadExternalTlogFile(File(filePath));
}

/// 飞行日志服务
/// 负责日志记录、文件管理
class FlightLogService {
  static final FlightLogService _instance = FlightLogService._internal();
  factory FlightLogService() => _instance;
  FlightLogService._internal();

  /// BIN 元数据缓存：避免列表每次 rebuild（FutureBuilder）都重新解析大日志导致卡死。
  /// 键 = 路径 + 文件大小 + 修改时间，文件变化时自动失效。
  static final Map<String, FlightLogMetadata?> _binMetadataCache = {};
  // 同一文件正在解析中的 Future，避免重复 rebuild 时并发启动多个 isolate 解析同一大日志。
  static final Map<String, Future<FlightLogMetadata?>> _binMetadataInFlight =
      {};
  static String _binMetaCacheKey(String filePath, FileStat stat) =>
      '$filePath|${stat.size}|${stat.modified.millisecondsSinceEpoch}';

  bool _isRecording = false;
  Timer? _samplingTimer;
  final List<FlightLogEntry> _currentLogEntries = [];
  DateTime? _recordingStartTime;
  String? _currentFlightMode;

  // 缓冲写入相关
  static const int _bufferSize = 50; // 每50条记录写入一次
  final List<FlightLogEntry> _writeBuffer = [];
  IOSink? _fileSink;
  File? _currentLogFile;

  // 回调函数
  Function(bool)? onRecordingStateChanged;
  Function(int)? onEntryRecorded; // 已记录条目数

  static const String _prefKeyAutoOnArm = 'flight_log_auto_record_on_arm';
  static const String _prefKeyDisarmStopDelaySec =
      'flight_log_disarm_stop_delay_sec';

  /// 与飞行记录界面下拉选项一致
  static const List<int> kDisarmStopDelayChoices = [
    0,
    1,
    2,
    3,
    5,
    8,
    10,
    15,
    20,
    30,
    60,
  ];

  static int coerceDisarmStopDelaySec(int seconds) {
    final s = seconds.clamp(0, 60);
    if (kDisarmStopDelayChoices.contains(s)) {
      return s;
    }
    var best = kDisarmStopDelayChoices.first;
    var bestDiff = (s - best).abs();
    for (final o in kDisarmStopDelayChoices) {
      final d = (s - o).abs();
      if (d < bestDiff) {
        best = o;
        bestDiff = d;
      }
    }
    return best;
  }

  Future<void>? _autoRecordPrefsLoadFuture;
  bool _autoRecordOnArmEnabled = false;
  int _disarmStopDelaySec = 0;
  Timer? _autoStopAfterDisarmTimer;

  /// 是否在「解锁开始 / 上锁停止」自动模式下（默认关闭，以持久化为准）
  bool get autoRecordOnArmEnabled => _autoRecordOnArmEnabled;

  /// 上锁后延迟多少秒再停止记录，0 表示立即停
  int get autoRecordDisarmDelaySeconds => _disarmStopDelaySec;

  Future<void> ensureAutoRecordPrefsLoaded() async {
    _autoRecordPrefsLoadFuture ??= _loadAutoRecordPrefs();
    await _autoRecordPrefsLoadFuture!;
  }

  Future<void> _loadAutoRecordPrefs() async {
    try {
      final p = await SharedPreferences.getInstance();
      _autoRecordOnArmEnabled = p.getBool(_prefKeyAutoOnArm) ?? false;
      final raw = p.getInt(_prefKeyDisarmStopDelaySec);
      final coerced = coerceDisarmStopDelaySec(raw ?? 0);
      _disarmStopDelaySec = coerced;
      if (raw != null && coerced != raw) {
        await p.setInt(_prefKeyDisarmStopDelaySec, coerced);
      }
    } catch (e) {
      debugPrint('❌ [FlightLogService] 读取自动记录偏好失败: $e');
    }
  }

  Future<void> setAutoRecordOnArmEnabled(bool value) async {
    _autoRecordOnArmEnabled = value;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_prefKeyAutoOnArm, value);
    } catch (e) {
      debugPrint('❌ [FlightLogService] 保存自动记录开关失败: $e');
    }
    if (!value) {
      _autoStopAfterDisarmTimer?.cancel();
      _autoStopAfterDisarmTimer = null;
    }
  }

  Future<void> setAutoRecordDisarmDelaySeconds(int seconds) async {
    final s = coerceDisarmStopDelaySec(seconds);
    _disarmStopDelaySec = s;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(_prefKeyDisarmStopDelaySec, s);
    } catch (e) {
      debugPrint('❌ [FlightLogService] 保存上锁延迟失败: $e');
    }
  }

  void _cancelAutoDisarmStopTimer() {
    _autoStopAfterDisarmTimer?.cancel();
    _autoStopAfterDisarmTimer = null;
  }

  /// 由 [TelemetryProvider] 在解锁位防抖**采纳**后调用（与界面锁定状态一致）
  void handleDebouncedVehicleArmedChanged({
    required bool wasArmed,
    required bool nowArmed,
  }) {
    if (!_autoRecordOnArmEnabled || wasArmed == nowArmed) {
      return;
    }
    if (!wasArmed && nowArmed) {
      _cancelAutoDisarmStopTimer();
      if (!_isRecording) {
        startRecording().then((ok) {
          if (ok) {
            debugPrint('✅ [FlightLogService] 自动开始记录（已解锁）');
          }
        });
      }
      return;
    }
    if (wasArmed && !nowArmed) {
      _cancelAutoDisarmStopTimer();
      if (!_isRecording) {
        return;
      }
      final delaySec = _disarmStopDelaySec;
      if (delaySec <= 0) {
        stopRecording().then((ok) {
          if (ok) {
            debugPrint('✅ [FlightLogService] 自动停止记录（已上锁）');
          }
        });
      } else {
        _autoStopAfterDisarmTimer = Timer(Duration(seconds: delaySec), () {
          _autoStopAfterDisarmTimer = null;
          stopRecording().then((ok) {
            if (ok) {
              debugPrint('✅ [FlightLogService] 自动停止记录（上锁后延迟 ${delaySec}s）');
            }
          });
        });
        debugPrint('⏱️ [FlightLogService] 已上锁，${delaySec}s 后自动停止记录（重新解锁可取消）');
      }
    }
  }

  /// 开始记录
  Future<bool> startRecording() async {
    if (_isRecording) {
      debugPrint('⚠️ [FlightLogService] 已在记录中');
      return false;
    }
    _cancelAutoDisarmStopTimer();

    try {
      // 获取日志目录
      final logDir = await _getLogDirectory();
      if (!await logDir.exists()) {
        await logDir.create(recursive: true);
      }

      // 创建日志文件
      final timestamp = DateTime.now().toUtc();
      final filename =
          'flight_log_${timestamp.toIso8601String().replaceAll(':', '-').split('.')[0]}.json';
      final logFile = File(path.join(logDir.path, filename));

      _currentLogFile = logFile;
      _recordingStartTime = timestamp;
      _currentLogEntries.clear();
      _writeBuffer.clear();

      // 打开文件写入流
      _fileSink = logFile.openWrite();

      // 写入文件头（JSON开始）
      _fileSink!.writeln('{');
      _fileSink!.writeln('  "metadata": {');
      _fileSink!.writeln('    "version": "1.0",');
      _fileSink!.writeln('    "startTime": "${timestamp.toIso8601String()}",');
      _fileSink!.writeln('    "endTime": "",');
      _fileSink!.writeln('    "duration": 0.0,');
      _fileSink!.writeln('    "entryCount": 0,');
      _fileSink!.writeln('    "flightMode": null');
      _fileSink!.writeln('  },');
      _fileSink!.writeln('  "entries": [');

      _isRecording = true;
      onRecordingStateChanged?.call(true);

      debugPrint('✅ [FlightLogService] 开始记录飞行日志: $filename');
      return true;
    } catch (e) {
      debugPrint('❌ [FlightLogService] 开始记录失败: $e');
      _isRecording = false;
      await _closeFile();
      return false;
    }
  }

  /// 停止记录
  Future<bool> stopRecording() async {
    if (!_isRecording) {
      debugPrint('⚠️ [FlightLogService] 未在记录中');
      return false;
    }
    _cancelAutoDisarmStopTimer();

    try {
      _isRecording = false;
      _samplingTimer?.cancel();
      _samplingTimer = null;

      // 写入剩余的缓冲数据
      await _flushBuffer();

      // 写入文件尾
      if (_fileSink != null) {
        _fileSink!.writeln('  ]');
        _fileSink!.writeln('}');
        await _fileSink!.flush();
      }

      await _closeFile();

      // 更新元数据
      if (_currentLogFile != null && _recordingStartTime != null) {
        await _updateMetadata(
          _currentLogFile!,
          _recordingStartTime!,
          DateTime.now(),
          _currentLogEntries.length,
          _currentFlightMode,
        );
      }

      final entryCount = _currentLogEntries.length;
      _currentLogEntries.clear();
      _writeBuffer.clear();
      _recordingStartTime = null;
      _currentFlightMode = null;

      onRecordingStateChanged?.call(false);
      debugPrint('✅ [FlightLogService] 停止记录，共记录 $entryCount 条');

      return true;
    } catch (e) {
      debugPrint('❌ [FlightLogService] 停止记录失败: $e');
      await _closeFile();
      return false;
    }
  }

  /// 记录一条日志条目（5Hz采样）
  void recordEntry(TelemetryData telemetryData) {
    if (!_isRecording || _fileSink == null) {
      return;
    }

    try {
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final entry = FlightLogEntry.fromTelemetryData(telemetryData, timestamp);

      _currentLogEntries.add(entry);
      _writeBuffer.add(entry);

      // 更新飞行模式（取第一个非空值）
      if (_currentFlightMode == null && telemetryData.flightMode.isNotEmpty) {
        _currentFlightMode = telemetryData.flightMode;
      }

      // 写入JSON条目（带逗号，除了第一条）
      final isFirstEntry = _currentLogEntries.length == 1;
      if (!isFirstEntry) {
        _fileSink!.write(',\n');
      }
      _fileSink!.write('    ');
      _fileSink!.write(jsonEncode(entry.toJson()));

      // 缓冲写入：每_bufferSize条刷新一次
      if (_writeBuffer.length >= _bufferSize) {
        _fileSink!.flush();
        _writeBuffer.clear();
      }

      onEntryRecorded?.call(_currentLogEntries.length);
    } catch (e) {
      debugPrint('❌ [FlightLogService] 记录条目失败: $e');
    }
  }

  /// 刷新缓冲区
  Future<void> _flushBuffer() async {
    if (_writeBuffer.isNotEmpty && _fileSink != null) {
      await _fileSink!.flush();
      _writeBuffer.clear();
    }
  }

  /// 关闭文件
  Future<void> _closeFile() async {
    await _flushBuffer();
    await _fileSink?.flush();
    await _fileSink?.close();
    _fileSink = null;
  }

  /// 更新元数据（在文件末尾）
  Future<void> _updateMetadata(
    File logFile,
    DateTime startTime,
    DateTime endTime,
    int entryCount,
    String? flightMode,
  ) async {
    try {
      // 读取整个文件
      final content = await logFile.readAsString();

      // 解析JSON
      final json = jsonDecode(content) as Map<String, dynamic>;
      final metadata = json['metadata'] as Map<String, dynamic>;

      // 更新元数据
      metadata['endTime'] = endTime.toUtc().toIso8601String();
      metadata['duration'] =
          endTime.difference(startTime).inMilliseconds / 1000.0;
      metadata['entryCount'] = entryCount;
      if (flightMode != null) {
        metadata['flightMode'] = flightMode;
      }

      // 写回文件
      json['metadata'] = metadata;
      await logFile.writeAsString(
        const JsonEncoder.withIndent('  ').convert(json),
      );
    } catch (e) {
      debugPrint('❌ [FlightLogService] 更新元数据失败: $e');
    }
  }

  /// 获取日志目录
  Future<Directory> _getLogDirectory() async {
    final appDocDir = await getApplicationDocumentsDirectory();
    return Directory(path.join(appDocDir.path, 'flight_logs'));
  }

  /// 获取所有日志文件列表
  /// [format] 文件格式：'json'、'bin'或null（所有格式）
  Future<List<File>> getLogFiles({String? format}) async {
    try {
      final logDir = await _getLogDirectory();
      if (!await logDir.exists()) {
        return [];
      }

      // 根据格式过滤文件
      final extension = format == 'json'
          ? '.json'
          : format == 'bin'
              ? '.bin'
              : null;
      final files = await logDir
          .list()
          .where((entity) {
            if (entity is! File) return false;
            final lowerPath = entity.path.toLowerCase();
            if (extension != null) {
              return lowerPath.endsWith(extension);
            }
            return lowerPath.endsWith('.json') ||
                lowerPath.endsWith('.bin') ||
                lowerPath.endsWith('.tlog') ||
                lowerPath.endsWith('.mavlink');
          })
          .cast<File>()
          .toList();

      // 过滤掉不完整的文件（正在记录中的文件）
      final completeFiles = <File>[];
      for (final file in files) {
        // 如果是当前正在记录的文件，跳过（会在UI中单独显示）
        if (file.path == _currentLogFile?.path && _isRecording) {
          continue;
        }

        // 检查文件是否完整
        try {
          final lowerPath = file.path.toLowerCase();
          if (lowerPath.endsWith('.json')) {
            // JSON格式：检查是否以}结尾
            final content = await file.readAsString();
            if (content.trim().isNotEmpty && content.trim().endsWith('}')) {
              completeFiles.add(file);
            }
          } else if (lowerPath.endsWith('.bin') ||
              lowerPath.endsWith('.tlog') ||
              lowerPath.endsWith('.mavlink')) {
            final stat = await file.stat();
            if (stat.size > 0) {
              completeFiles.add(file);
            }
          }
        } catch (e) {
          // 读取失败，跳过该文件
          debugPrint('⚠️ [FlightLogService] 跳过无法读取的文件: ${file.path}');
        }
      }

      // 按修改时间排序（最新的在前）
      completeFiles
          .sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));

      return completeFiles;
    } catch (e) {
      debugPrint('❌ [FlightLogService] 获取日志文件列表失败: $e');
      return [];
    }
  }

  /// 检测日志文件格式
  /// 返回：'json'、'bin'或null（未知格式）
  static String? detectLogFormat(File file) {
    final path = file.path.toLowerCase();
    if (path.endsWith('.json')) {
      return 'json';
    } else if (path.endsWith('.bin')) {
      return 'bin';
    } else if (path.endsWith('.tlog') || path.endsWith('.mavlink')) {
      return 'tlog';
    }
    return null;
  }

  /// 检查文件是否为有效的日志文件
  static Future<bool> isValidLogFile(File file) async {
    final format = detectLogFormat(file);
    if (format == null) return false;

    try {
      if (format == 'json') {
        final content = await file.readAsString();
        return content.trim().isNotEmpty && content.trim().endsWith('}');
      } else if (format == 'bin' || format == 'tlog') {
        final stat = await file.stat();
        return stat.size > 0;
      }
    } catch (e) {
      return false;
    }

    return false;
  }

  /// 获取日志文件元数据
  Future<FlightLogMetadata?> getLogMetadata(File logFile) async {
    try {
      // 检查文件是否正在记录中（通过检查是否是当前记录文件）
      if (logFile.path == _currentLogFile?.path && _isRecording) {
        // 正在记录中，返回临时元数据
        if (_recordingStartTime != null) {
          return FlightLogMetadata(
            startTime: _recordingStartTime!.toUtc().toIso8601String(),
            endTime: DateTime.now().toUtc().toIso8601String(),
            duration:
                DateTime.now().difference(_recordingStartTime!).inMilliseconds /
                    1000.0,
            entryCount: _currentLogEntries.length,
            flightMode: _currentFlightMode,
          );
        }
        return null;
      }

      // 检测文件格式
      final format = detectLogFormat(logFile);

      if (format == 'bin') {
        // BIN格式：解析整文件较重，放到后台 isolate 执行，避免卡死 UI；并按文件指纹缓存，
        // 避免列表 rebuild 时反复重新解析大日志。
        final stat = await logFile.stat();
        final cacheKey = _binMetaCacheKey(logFile.path, stat);
        if (_binMetadataCache.containsKey(cacheKey)) {
          return _binMetadataCache[cacheKey];
        }
        final inFlight = _binMetadataInFlight[cacheKey];
        if (inFlight != null) return inFlight;
        final future = compute(_parseBinMetadataIsolate, logFile.path)
            .then<FlightLogMetadata?>((m) {
          _binMetadataCache[cacheKey] = m;
          _binMetadataInFlight.remove(cacheKey);
          return m;
        }).catchError((e) {
          _binMetadataInFlight.remove(cacheKey);
          debugPrint('❌ [FlightLogService] 后台解析BIN元数据失败: $e');
          return null;
        });
        _binMetadataInFlight[cacheKey] = future;
        return future;
      } else if (format == 'tlog') {
        final stat = await logFile.stat();
        final cacheKey = _binMetaCacheKey(logFile.path, stat);
        if (_binMetadataCache.containsKey(cacheKey)) {
          return _binMetadataCache[cacheKey];
        }
        final inFlight = _binMetadataInFlight[cacheKey];
        if (inFlight != null) return inFlight;
        final future = compute(_parseTlogMetadataIsolate, logFile.path)
            .then<FlightLogMetadata?>((m) {
          _binMetadataCache[cacheKey] = m;
          _binMetadataInFlight.remove(cacheKey);
          return m;
        }).catchError((e) {
          _binMetadataInFlight.remove(cacheKey);
          debugPrint('❌ [FlightLogService] 后台解析 tlog 元数据失败: $e');
          return null;
        });
        _binMetadataInFlight[cacheKey] = future;
        return future;
      } else if (format == 'json') {
        // JSON格式：检查文件是否完整（以 } 结尾）
        final content = await logFile.readAsString();
        if (content.trim().isEmpty || !content.trim().endsWith('}')) {
          // 文件不完整，可能是正在记录中或损坏
          debugPrint('⚠️ [FlightLogService] 日志文件不完整，跳过: ${logFile.path}');
          return null;
        }

        // 解析JSON
        final json = jsonDecode(content) as Map<String, dynamic>;
        final metadataJson = json['metadata'] as Map<String, dynamic>;

        final metadata = FlightLogMetadata.fromJson(metadataJson);
        return metadata;
      } else {
        debugPrint('⚠️ [FlightLogService] 未知的日志文件格式: ${logFile.path}');
        return null;
      }
    } catch (e) {
      debugPrint('❌ [FlightLogService] 读取日志元数据失败: $e');
      return null;
    }
  }

  /// 删除日志文件
  Future<bool> deleteLogFile(File logFile) async {
    try {
      await logFile.delete();
      _evictBinMetadataCache(logFile.path);
      debugPrint('✅ [FlightLogService] 删除日志文件: ${logFile.path}');
      return true;
    } catch (e) {
      debugPrint('❌ [FlightLogService] 删除日志文件失败: $e');
      return false;
    }
  }

  /// 批量删除日志文件；串行删除（避免 Windows 上 isolate 仍持有句柄时并发删除被占用）。
  /// 返回删除成功数量，失败项通过 [onError] 回调。
  Future<int> deleteLogFiles(
    Iterable<File> files, {
    void Function(File file, Object error)? onError,
  }) async {
    var ok = 0;
    for (final f in files) {
      try {
        if (!await f.exists()) {
          ok++; // 已不存在视为成功
          continue;
        }
        await f.delete();
        ok++;
        _evictBinMetadataCache(f.path);
        debugPrint('✅ [FlightLogService] 批量删除日志: ${f.path}');
      } catch (e) {
        debugPrint('❌ [FlightLogService] 批量删除失败: ${f.path} -> $e');
        onError?.call(f, e);
      }
    }
    debugPrint('✅ [FlightLogService] 批量删除完成: $ok/${files.length}');
    return ok;
  }

  /// 删除文件后清掉 path|size|mtime 元数据缓存，避免残留旧条目
  static void _evictBinMetadataCache(String filePath) {
    final prefix = '$filePath|';
    _binMetadataCache.removeWhere((k, _) => k.startsWith(prefix));
    _binMetadataInFlight.removeWhere((k, _) => k.startsWith(prefix));
  }

  /// 导出日志文件
  Future<bool> exportLogFile(File logFile, String targetPath) async {
    try {
      await logFile.copy(targetPath);
      debugPrint('✅ [FlightLogService] 导出日志文件: $targetPath');
      return true;
    } catch (e) {
      debugPrint('❌ [FlightLogService] 导出日志文件失败: $e');
      return false;
    }
  }

  /// 是否正在记录
  bool get isRecording => _isRecording;

  /// 获取当前记录条目数
  int get currentEntryCount => _currentLogEntries.length;

  static Future<FlightLogMetadata?> loadExternalLogFile(File file) async {
    final format = detectLogFormat(file);
    if (format == 'tlog') {
      return loadExternalTlogFile(file);
    }
    return loadExternalBinFile(file);
  }

  static Future<FlightLogMetadata?> loadExternalTlogFile(File file) async {
    try {
      if (!await file.exists()) return null;
      final stat = await file.stat();
      if (stat.size == 0) return null;
      final scan = await ArdupilotTlogParser.scanStats(file);
      if (scan.validFrames <= 0) {
        debugPrint('⚠️ [FlightLogService] tlog 无法解析: ${file.path}');
        return null;
      }
      final start = scan.firstTimeUs > 0
          ? DateTime.fromMicrosecondsSinceEpoch(scan.firstTimeUs, isUtc: true)
          : DateTime.fromMillisecondsSinceEpoch(stat.modified.millisecondsSinceEpoch);
      final end = scan.lastTimeUs > 0
          ? DateTime.fromMicrosecondsSinceEpoch(scan.lastTimeUs, isUtc: true)
          : start;
      var duration = end.difference(start).inMilliseconds / 1000.0;
      if (duration < 0) duration = 0;
      return FlightLogMetadata(
        startTime: start.toUtc().toIso8601String(),
        endTime: end.toUtc().toIso8601String(),
        duration: duration,
        entryCount: scan.validFrames,
        flightMode: 'tlog',
        filename: file.path.split(Platform.pathSeparator).last,
      );
    } catch (e) {
      debugPrint('❌ [FlightLogService] 加载 tlog 失败: $e');
      return null;
    }
  }

  /// 加载外部BIN文件并返回元数据
  /// 用于临时加载MP格式的BIN文件进行分析
  /// 不将文件复制到日志目录
  static Future<FlightLogMetadata?> loadExternalBinFile(File file) async {
    try {
      // 验证文件存在
      if (!await file.exists()) {
        debugPrint('❌ [FlightLogService] 外部BIN文件不存在: ${file.path}');
        return null;
      }

      // 验证文件大小
      final stat = await file.stat();
      if (stat.size == 0) {
        debugPrint('❌ [FlightLogService] 外部BIN文件为空: ${file.path}');
        return null;
      }

      // 流式解析：避免整文件 readAsBytes 与大日志叠加时的峰值内存（不设大小上限）
      final dataflashEntries = await DataFlashParser.parseFileStream(file);

      if (dataflashEntries.isEmpty) {
        debugPrint('⚠️ [FlightLogService] 外部BIN文件无法解析: ${file.path}');
        return null;
      }

      // 转换为DataFlashEntryModel
      final collection = DataFlashEntryCollection();
      for (final entry in dataflashEntries) {
        collection.addEntry(DataFlashEntryModel.fromDataFlashEntry(entry));
      }

      // 转换为FlightLogEntry列表以提取时间信息
      final flightEntries = collection.toFlightLogEntries();

      if (flightEntries.isEmpty) {
        debugPrint(
            '⚠️ [FlightLogService] BIN 有 ${dataflashEntries.length} 条 DataFlash 条目但 toFlightLogEntries 为空，可能缺少 GPS/ATT 或 GPS 有效性未通过（多旋翼与固定翼格式应一致，请检查日志是否含 GPS、ATT）: ${file.path}');
        return null;
      }

      // 创建元数据
      final firstEntry = flightEntries.first;
      final lastEntry = flightEntries.last;
      final startTime =
          DateTime.fromMillisecondsSinceEpoch(firstEntry.timestamp);
      final endTime = DateTime.fromMillisecondsSinceEpoch(lastEntry.timestamp);

      final metadata = FlightLogMetadata(
        startTime: startTime.toUtc().toIso8601String(),
        endTime: endTime.toUtc().toIso8601String(),
        duration: (endTime.difference(startTime).inMilliseconds / 1000.0),
        entryCount: flightEntries.length,
        flightMode:
            firstEntry.flightMode.isNotEmpty ? firstEntry.flightMode : null,
        filename: file.path.split(Platform.pathSeparator).last,
      );

      debugPrint(
          '✅ [FlightLogService] 加载外部BIN文件成功: ${file.path}, ${flightEntries.length} 条记录');
      return metadata;
    } catch (e) {
      debugPrint('❌ [FlightLogService] 加载外部BIN文件失败: $e');
      return null;
    }
  }

  /// 清理资源
  Future<void> dispose() async {
    if (_isRecording) {
      await stopRecording();
    }
    _samplingTimer?.cancel();
    await _closeFile();
  }
}
