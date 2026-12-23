import 'dart:async';
import 'dart:io' show File, FileMode;

import 'package:flutter/foundation.dart' show ChangeNotifier, kIsWeb;

import '../../services/inav/gps_service.dart';
import '../../services/inav/outputs_service.dart';
import '../../services/inav/receiver_service.dart';
import '../../services/inav/sensors_service.dart';
import '../../services/inav/setup_service.dart';
import '../../services/inav/inav_page_activity.dart';
import '../msp_provider.dart';

/// 日志页的错误，按官方 `logging.js:77-90` 的三个 `GUI.log(...)` 分支建模。
///
/// 官方是往顶栏消息区吐一句提示；我方没有那个区域，改为页内提示条，
/// 但文案与触发条件保持一致（由页面用 l10n 渲染）。
enum InavLoggingError {
  /// `loggingErrorOneProperty`：一个数据集都没勾就点开始。
  oneProperty,

  /// `loggingErrorLogFile`：还没选文件就点开始。
  logFile,

  /// `loggingErrorNotConnected`：未连接飞控。
  notConnected,

  /// 我方补充：Web 平台没有本地文件系统。
  webUnsupported,

  /// 我方补充：写文件失败（磁盘只读、路径失效等）。
  writeFailed,
}

/// GCS 侧绑线日志：勾选 MSP 数据类型、采样间隔、选择文件后开始，将 CSV 写入本地文件。
///
/// 对齐官方 `tabs/logging.html` + `tabs/logging.js`：
/// - 8 个数据集（`logging.html:9-53`），**初始全不勾选**（官方 `<input>` 没有
///   `checked` 属性）；
/// - 采样间隔 11 档 10~5000ms，默认 100ms（`logging.html:55` 的
///   `<option value="100" selected>`）；
/// - 表头（`logging.js:103-165` `print_head`）与数据行（`:167-232`
///   `crunch_data`）字段顺序逐列对齐；
/// - 每 1000ms 落盘一次（`:69-76` `interval.add('write_data', …, 1000)`），
///   样本计数按落盘行数累加。
///
/// 与官方的差异（各有理由，写在这里免得下次重查）：
/// 1. 官方 `MSP_RC`/`MSP_MOTOR`/`MSP_DEBUG` 的列数取自页面加载时读到的
///    `FC.RC.active_channels` / `FC.MOTOR_DATA.length` / `FC.SENSOR_DATA.debug.length`，
///    我方用 [primeColumns] 做同样的一次性探测，取不到就按 8 列兜底。
/// 2. 官方 `.size` 元素在 `logging.js` 里**从未被赋值**（全仓只写 `$('.samples')`），
///    所以官方界面上的「记录大小」永远是 `0 Bytes`。我方按实际写入字节数显示，
///    属于把功能补全，不是指标口径偏离。
/// 3. 轮询加了「上一拍没读完就跳过」的保护：官方发出去就不管，但我方 MSP
///    是单队列「有问才答」，8 个数据集 × 10ms 档位会把队列彻底堵死。
class GcsLoggingProvider extends ChangeNotifier {
  final MspProvider _msp;
  late final InavSensorsService _sensors = InavSensorsService(_msp.client);
  late final InavSetupService _setup = InavSetupService(_msp.client);
  late final InavGpsService _gps = InavGpsService(_msp.client);
  late final InavReceiverService _receiver = InavReceiverService(_msp.client);
  late final InavOutputsService _outputs = InavOutputsService(_msp.client);

  /// 官方 `logging.html:55-66` 的 11 档，默认 100ms。
  static const List<int> speedOptionsMs = [
    10,
    20,
    30,
    40,
    50,
    100,
    250,
    500,
    1000,
    2000,
    5000
  ];

  /// 官方 `logging.html:9-53` 的 8 个数据集，顺序即界面顺序。
  static const List<String> propertyNames = [
    'MSP_RAW_IMU',
    'MSP_ATTITUDE',
    'MSP_ALTITUDE',
    'MSP_RAW_GPS',
    'MSP_ANALOG',
    'MSP_RC',
    'MSP_MOTOR',
    'MSP_DEBUG',
  ];

  /// 各数据集的列数说明（官方 `logging.html` 里 `dd` 的原文，不做本地化）。
  static const Map<String, String> propertyColumnHints = {
    'MSP_RAW_IMU': '9 columns (accel[x, y, z], gyro[x, y, z], mag[x, y, z])',
    'MSP_ATTITUDE': '3 columns (x, y, z)',
    'MSP_ALTITUDE': 'one column',
    'MSP_RAW_GPS': '7 columns',
    'MSP_ANALOG': '4 columns',
    'MSP_RC': '8 columns by default',
    'MSP_MOTOR': '8 columns by default',
    'MSP_DEBUG': '4 columns',
  };

  /// 官方初始状态：一个都不勾（`logging.html` 的 checkbox 没有 `checked`）。
  final Set<String> _selected = <String>{};

  int _speedMs = 100;
  String? _logFilePath;
  bool _isRecording = false;
  bool _writePending = false;
  int _samplesSaved = 0;
  int _logSizeBytes = 0;
  InavLoggingError? _lastError;

  // 列数探测结果（对应官方的 FC.RC.active_channels / MOTOR_DATA.length 等）。
  int _rcChannels = 8;
  int _motorCount = 8;
  int _debugCount = 8;

  Timer? _pollTimer;
  Timer? _flushTimer;
  final List<String> _buffer = [];
  bool _busy = false;

  Set<String> get selected => Set.unmodifiable(_selected);
  int get speedMs => _speedMs;
  String? get logFilePath => _logFilePath;
  bool get isRecording => _isRecording;
  int get samplesSaved => _samplesSaved;
  int get logSizeBytes => _logSizeBytes;
  InavLoggingError? get lastError => _lastError;
  bool get hasLogFile => (_logFilePath ?? '').isNotEmpty;

  /// 当前可见页 id。官方 note 原文就写着「关闭此页面将会取消数据记录」
  /// （`loggingNote`），所以离开页面必须停——官方是靠 `loggingTab.cleanup`
  /// 加 `interval.killAll` 做到的，我方页面是常驻（`IndexedStack` 保活），
  /// 只能靠这个句柄判断。
  final InavPageActivity? _activity;

  GcsLoggingProvider({
    required MspProvider mspProvider,
    InavPageActivity? activity,
  })  : _msp = mspProvider,
        _activity = activity {
    _activity?.addListener(_onActivityChanged);
  }

  void _onActivityChanged() {
    if (!_isRecording) return;
    if (_activity?.isActive('logging') ?? true) return;
    stopRecording();
  }

  void toggleSelected(String name) {
    if (_isRecording) return;
    if (_selected.contains(name)) {
      _selected.remove(name);
    } else {
      _selected.add(name);
    }
    _lastError = null;
    notifyListeners();
  }

  void setSpeedMs(int ms) {
    if (!speedOptionsMs.contains(ms)) return;
    if (_isRecording) {
      // 官方记录期间把 `select.speed` 置为 disabled（`logging.js:70`）。
      return;
    }
    _speedMs = ms;
    notifyListeners();
  }

  void setLogFilePath(String? path) {
    _logFilePath = path;
    _lastError = null;
    notifyListeners();
  }

  void clearError() {
    if (_lastError == null) return;
    _lastError = null;
    notifyListeners();
  }

  /// 探测 `MSP_RC` / `MSP_MOTOR` / `MSP_DEBUG` 的实际列数。
  ///
  /// 官方在页面加载时就读一次 `MSP_RC` + `MSP_MOTOR`（`logging.js:25-36`），
  /// 目的只是让表头知道有多少列。这里做同一件事，失败就保持 8 列兜底。
  Future<void> primeColumns() async {
    if (!_msp.isConnected || kIsWeb) return;
    try {
      _msp.client.start();
      final rc = await _receiver.readRc();
      if (rc.channels.isNotEmpty) _rcChannels = rc.channels.length;
    } catch (_) {
      // 保持默认 8 列
    }
    try {
      final motors = await _outputs.readMotorOutputs();
      if (motors.isNotEmpty) _motorCount = motors.length;
    } catch (_) {}
    try {
      final debug = await _sensors.readDebug();
      if (debug.isNotEmpty) _debugCount = debug.length;
    } catch (_) {}
    if (!_isRecording) notifyListeners();
  }

  /// 官方 `logging.js:103-165`：按勾选顺序拼表头（`timestamp` 打头）。
  List<String> buildHeader() {
    final head = <String>['timestamp'];
    for (final name in propertyNames) {
      if (!_selected.contains(name)) continue;
      switch (name) {
        case 'MSP_RAW_IMU':
          head.addAll([
            'gyroscopeX',
            'gyroscopeY',
            'gyroscopeZ',
            'accelerometerX',
            'accelerometerY',
            'accelerometerZ',
            'magnetometerX',
            'magnetometerY',
            'magnetometerZ',
          ]);
          break;
        case 'MSP_ATTITUDE':
          head.addAll(['kinematicsX', 'kinematicsY', 'kinematicsZ']);
          break;
        case 'MSP_ALTITUDE':
          head.add('altitude');
          break;
        case 'MSP_RAW_GPS':
          head.addAll([
            'gpsFix',
            'gpsNumSat',
            'gpsLat',
            'gpsLon',
            'gpsAlt',
            'gpsSpeed',
            'gpsGroundCourse',
          ]);
          break;
        case 'MSP_ANALOG':
          head.addAll(['voltage', 'amperage', 'mAhdrawn', 'rssi']);
          break;
        case 'MSP_RC':
          for (var chan = 0; chan < _rcChannels; chan++) {
            head.add('RC$chan');
          }
          break;
        case 'MSP_MOTOR':
          for (var motor = 0; motor < _motorCount; motor++) {
            head.add('Motor$motor');
          }
          break;
        case 'MSP_DEBUG':
          for (var i = 0; i < _debugCount; i++) {
            head.add('Debug$i');
          }
          break;
      }
    }
    return head;
  }

  /// 官方 `logging.js:167-232`：读一轮所有勾选的数据集，拼一行 CSV。
  Future<List<String>?> _readRow() async {
    final parts = <String>['${DateTime.now().millisecondsSinceEpoch}'];
    try {
      _msp.client.start();
      for (final name in propertyNames) {
        if (!_selected.contains(name)) continue;
        switch (name) {
          case 'MSP_RAW_IMU':
            final imu = await _sensors.readRawImu();
            parts.addAll([
              '${imu.gyroX}',
              '${imu.gyroY}',
              '${imu.gyroZ}',
              '${imu.accX}',
              '${imu.accY}',
              '${imu.accZ}',
              '${imu.magX}',
              '${imu.magY}',
              '${imu.magZ}',
            ]);
            break;
          case 'MSP_ATTITUDE':
            final att = await _setup.readAttitude();
            parts.addAll([
              '${att.rollDeg}',
              '${att.pitchDeg}',
              '${att.yawDeg}',
            ]);
            break;
          case 'MSP_ALTITUDE':
            final alt = await _sensors.readAltitude();
            parts.add('${alt.altitudeM}');
            break;
          case 'MSP_RAW_GPS':
            final g = await _gps.readRawGps();
            parts.addAll([
              '${g.fixType}',
              '${g.numSat}',
              '${g.latDeg}',
              '${g.lonDeg}',
              '${g.altM}',
              '${g.speedCmS}',
              // 官方 MSPHelper.js:221 `ground_course = data.getUint16(14,true)`
              // 就是原始角度值，没有再除 10。
              '${g.groundCourseCdeg}',
            ]);
            break;
          case 'MSP_ANALOG':
            final a = await _setup.readAnalog();
            parts.addAll([
              '${a.voltageV}',
              '${a.currentA}',
              '${a.mAhDrawn}',
              '${a.rssi}',
            ]);
            break;
          case 'MSP_RC':
            final rc = await _receiver.readRc();
            for (final v in rc.channels) {
              parts.add('$v');
            }
            break;
          case 'MSP_MOTOR':
            final motors = await _outputs.readMotorOutputs();
            for (final v in motors) {
              parts.add('$v');
            }
            break;
          case 'MSP_DEBUG':
            final debug = await _sensors.readDebug();
            for (final v in debug) {
              parts.add('$v');
            }
            break;
        }
      }
      return parts;
    } catch (_) {
      // 单个数据集读失败就整行丢弃（官方共用一份 FC 缓存，不会出现半行）。
      return null;
    }
  }

  void _flushBuffer() {
    if (_buffer.isEmpty || _logFilePath == null || _writePending) return;
    if (kIsWeb) return;
    _writePending = true;
    unawaited(_flushBufferAsync());
  }

  Future<void> _flushBufferAsync() async {
    final lines = List<String>.from(_buffer);
    _buffer.clear();
    try {
      final f = File(_logFilePath!);
      final text = '${lines.join('\n')}\n';
      await f.writeAsString(text, mode: FileMode.append);
      _samplesSaved += lines.length;
      _logSizeBytes += text.length;
      notifyListeners();
    } catch (_) {
      // 写失败的行塞回去，下一拍重试；同时告诉用户（官方只抛到控制台）。
      _buffer.insertAll(0, lines);
      _lastError = InavLoggingError.writeFailed;
      notifyListeners();
    } finally {
      _writePending = false;
      if (_buffer.isNotEmpty) _flushBuffer();
    }
  }

  void startRecording() {
    if (_isRecording) return;
    _lastError = null;
    if (!_msp.isConnected) {
      _lastError = InavLoggingError.notConnected;
      notifyListeners();
      return;
    }
    if (_selected.isEmpty) {
      _lastError = InavLoggingError.oneProperty;
      notifyListeners();
      return;
    }
    if ((_logFilePath ?? '').isEmpty) {
      _lastError = InavLoggingError.logFile;
      notifyListeners();
      return;
    }
    if (kIsWeb) {
      _lastError = InavLoggingError.webUnsupported;
      notifyListeners();
      return;
    }

    _samplesSaved = 0;
    _logSizeBytes = 0;
    _buffer.clear();
    // 先落表头，再起定时器（官方 `print_head()` 在 `interval.add` 之前）。
    _buffer.add(buildHeader().join(','));
    _isRecording = true;
    _pollTimer = Timer.periodic(Duration(milliseconds: _speedMs), (_) {
      _poll();
    });
    _flushTimer =
        Timer.periodic(const Duration(seconds: 1), (_) => _flushBuffer());
    notifyListeners();
  }

  Future<void> _poll() async {
    if (!_isRecording || _busy) return;
    _busy = true;
    try {
      final row = await _readRow();
      if (row != null && _isRecording) _buffer.add(row.join(','));
    } finally {
      _busy = false;
    }
  }

  void stopRecording() {
    if (!_isRecording) return;
    _pollTimer?.cancel();
    _pollTimer = null;
    _flushTimer?.cancel();
    _flushTimer = null;
    _flushBuffer();
    _isRecording = false;
    notifyListeners();
  }

  @override
  void dispose() {
    // 切页后定时器必须停，否则会对已销毁的 ChangeNotifier 调 notifyListeners。
    _activity?.removeListener(_onActivityChanged);
    stopRecording();
    super.dispose();
  }
}
