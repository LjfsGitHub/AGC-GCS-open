import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/inav/inav_page_activity.dart';
import '../../providers/msp_provider.dart';
import '../../services/inav/sensors_service.dart'
    show
        InavAltitudeReading,
        InavRawImu,
        InavSensorStatus,
        InavSensorsService;

/// 一条传感器曲线：1~3 个通道，保留最近 300 个采样点。
///
/// 官方 `tabs/sensors.js:57-61` 固定 `while (data[0].length > 300) shift()`，
/// 且 `:36-44` 初值 min=-1 / max=1（用于自动缩放域）。这里一一对应。
class InavSensorTrace {
  InavSensorTrace(this.channels)
      : series = List.generate(channels, (_) => <double>[]);

  final int channels;
  final List<List<double>> series;

  /// 官方 `data[i].min/max`，增量维护，避免每帧遍历 300 点。
  double min = -1;
  double max = 1;

  static const int maxSamples = 300;

  int get length => series.isEmpty ? 0 : series.first.length;
  bool get isEmpty => length == 0;

  void add(List<double> values) {
    for (var i = 0; i < channels && i < values.length; i++) {
      final v = values[i];
      series[i].add(v);
      if (v < min) min = v;
      if (v > max) max = v;
    }
    while (series.isNotEmpty && series.first.length > maxSamples) {
      for (final s in series) {
        if (s.isNotEmpty) s.removeAt(0);
      }
    }
  }

  void clear() {
    for (final s in series) {
      s.clear();
    }
    min = -1;
    max = 1;
  }
}

/// `tabs/sensors.html` 的 8 个复选框，顺序与官方 DOM 顺序严格一致
/// （官方用 `.parent().index()` 做 switch，顺序即语义）。
enum InavSensorGraph {
  gyro,
  accel,
  mag,
  baro,
  sonar,
  airspeed,
  temperature,
  debug,
}

/// 刷新率下拉的 9 个档位 —— 官方 10 个 `<select>` 的候选值完全一致
/// （`tabs/sensors.html:31-40 / 77-87 / 123-133 / 167-177 / 203-213 / 236-246 /
/// 394-404`，全部是 10/20/30/40/50/100/250/500/1000 ms，文案 `'<值> ms'`）。
const List<int> kInavSensorRateOptions = [
  10,
  20,
  30,
  40,
  50,
  100,
  250,
  500,
  1000,
];

/// 三条 IMU 曲线各自的纵轴缩放候选值（官方 `select[name=*_scale]`）。
/// gyro `tabs/sensors.html:45-50`（100/500/1000/2000，默认 2000）、
/// accel `:91-95`（0.5/1/2，默认 2）、mag `:137-141`（0.5/1，默认 1）。
const List<double> kInavSensorGyroScaleOptions = [100, 500, 1000, 2000];
const List<double> kInavSensorAccelScaleOptions = [0.5, 1, 2];
const List<double> kInavSensorMagScaleOptions = [0.5, 1];

class InavSensorsProvider with ChangeNotifier {
  final MspProvider _msp;
  late final InavSensorsService _service = InavSensorsService(_msp.client);

  InavSensorsProvider({required MspProvider mspProvider, this.activity})
      : _msp = mspProvider;

  /// 页面可见性：INAV 各页在 IndexedStack 里保活，不可见时不能继续轮询
  /// （单条 MSP 队列会被塞满，正在看的页面反而卡）。
  final InavPageActivity? activity;
  bool get _visible => activity == null || activity!.isActive('sensors');

  bool _isLoading = false;
  String? _error;
  InavSensorStatus? _status;
  bool _disposed = false;

  bool get isLoading => _isLoading;
  String? get error => _error;
  InavSensorStatus? get status => _status;

  // ── 复选框状态（官方 `store.get('graphs_enabled')`，默认前 4 个勾选）──
  // tabs/sensors.js:269-277：没有存档时 `input:lt(4)` 全勾。
  final Map<InavSensorGraph, bool> _enabled = {
    InavSensorGraph.gyro: true,
    InavSensorGraph.accel: true,
    InavSensorGraph.mag: true,
    InavSensorGraph.baro: true,
    InavSensorGraph.sonar: false,
    InavSensorGraph.airspeed: false,
    InavSensorGraph.temperature: false,
    InavSensorGraph.debug: false,
  };

  bool isEnabled(InavSensorGraph g) => _enabled[g] ?? false;

  // ── 刷新率（ms）：官方 html 中各 select 的默认 selected 项 ──
  // gyro/accel/mag/airspeed=50, baro/sonar=100, debug=500
  // （tabs/sensors.html:36/82/128/173/209/241/402）
  int gyroRate = 50;
  int accelRate = 50;
  int magRate = 50;
  int baroRate = 100;
  int sonarRate = 100;
  int airspeedRate = 50;
  int debugRate = 500;

  /// 温度流在官方是硬编码 1000ms（tabs/sensors.js:464），界面上没有速率下拉。
  static const int temperatureRateMs = 1000;

  // ── 纵向缩放（官方 html 中 scale select 的默认值）──
  // gyro=2000 / accel=2 / mag=1（tabs/sensors.html:49/94/139）
  double gyroScale = 2000;
  double accelScale = 2;
  double magScale = 1;

  // ── 本地存档（官方 `store`，即 localStorage）──
  // 官方存两个 blob：`sensor_settings` = {rates, scales}
  //   （写 `tabs/sensors.js:400`、读 `:365`；有存档才会调 `.val()` 回填 `:366-380`），
  // `graphs_enabled` = 8 个复选框（写 `:266`、读 `:269-277`）。
  // 桌面版落到 SharedPreferences，按项目惯例加 `inav_` 前缀；官方是整块 JSON，
  // 这里逐项拆键 —— 单个值损坏只影响该项，不必整块丢弃。
  static const String _kRatePrefix = 'inav_sensor_rate_';
  static const String _kScalePrefix = 'inav_sensor_scale_';
  static const String _kEnabledPrefix = 'inav_sensor_on_';

  /// 读回上一次会话的下拉值与复选框（官方 `store.get(...)` 两处）。
  ///
  /// 官方回填是 `$('select[name=…]').val(saved)` —— 存档值若不在候选列表里，
  /// 浏览器会**清空选中**，随后 `parseInt($().val())` 得到 `NaN` 一路传进
  /// `interval.add(..., NaN)`（`tabs/sensors.js:396-411`、`:439-441`）。
  /// 这里改成「不在候选表就保留 html 的默认选中项」，属有意偏差（不复制 NaN 路径）。
  Future<void> loadPrefs() async {
    if (_disposed) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      var changed = false;

      for (final g in InavSensorGraph.values) {
        final rate = prefs.getInt('$_kRatePrefix${g.name}');
        if (rate != null && kInavSensorRateOptions.contains(rate)) {
          changed = _assignRate(g, rate) || changed;
        }

        final scale = prefs.getDouble('$_kScalePrefix${g.name}');
        if (scale != null && _scaleOptionsOf(g).contains(scale)) {
          changed = _assignScale(g, scale) || changed;
        }

        final on = prefs.getBool('$_kEnabledPrefix${g.name}');
        if (on != null && canToggle(g) && _enabled[g] != on) {
          _enabled[g] = on;
          changed = true;
        }
      }

      if (changed) notifyListeners();
    } catch (_) {
      // 插件不可用（纯 Dart 测试/受限环境）：沿用 html 默认值。
    }
  }

  Future<void> _persistRate(InavSensorGraph g, int ms) => _persist(
      (p) => p.setInt('$_kRatePrefix${g.name}', ms));

  Future<void> _persistScale(InavSensorGraph g, double v) => _persist(
      (p) => p.setDouble('$_kScalePrefix${g.name}', v));

  Future<void> _persistEnabled(InavSensorGraph g, bool v) => _persist(
      (p) => p.setBool('$_kEnabledPrefix${g.name}', v));

  /// 写盘失败不影响交互（官方 `store.set` 同样静默）。
  Future<void> _persist(Future<bool> Function(SharedPreferences prefs) write) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await write(prefs);
    } catch (_) {}
  }

  /// 曲线缓冲版本号：CustomPainter 的 shouldRepaint 靠它判断是否重绘
  /// （缓冲列表是原地追加的，引用相等，不能只比对象身份）。
  int revision = 0;

  // ── 曲线缓冲 ──
  final InavSensorTrace gyroTrace = InavSensorTrace(3);
  final InavSensorTrace accelTrace = InavSensorTrace(3);
  final InavSensorTrace magTrace = InavSensorTrace(3);
  final InavSensorTrace altitudeTrace = InavSensorTrace(2); // Alt / Baro
  final InavSensorTrace sonarTrace = InavSensorTrace(1);
  final InavSensorTrace airspeedTrace = InavSensorTrace(1);
  final List<InavSensorTrace> temperatureTraces =
      List.generate(8, (_) => InavSensorTrace(1));
  final List<InavSensorTrace> debugTraces =
      List.generate(8, (_) => InavSensorTrace(1));

  // ── 最新值（已按官方 MSPHelper 缩放）──
  List<double> gyro = [0, 0, 0];
  List<double> accel = [0, 0, 0];
  List<double> mag = [0, 0, 0];
  double altitude = 0; // m
  double barometer = 0; // m
  double sonar = 0;
  double airspeed = 0;
  List<double> temperatures = List.filled(8, 0);
  List<double> debug = List.filled(8, 0);

  /// 官方 `FC.CONFIG.activeSensors` 的位判定（tabs/sensors.js:212-226）：
  /// bit2=磁力计、bit4=声呐、bit6=空速、bit7=温度。
  /// status 未读到前一律视为可用，避免首帧把复选框全禁用。
  bool get magAvailable => _sensorBit(2);
  bool get sonarAvailable => _sensorBit(4);
  bool get airspeedAvailable => _sensorBit(6);
  bool get temperatureAvailable => _sensorBit(7);

  bool _sensorBit(int bit) {
    final s = _status;
    if (s == null) return true;
    return ((s.activeSensors >> bit) & 1) == 1;
  }

  /// 某个复选框是否可交互（官方 `.prop('disabled', true)` 的等价物）。
  bool canToggle(InavSensorGraph g) {
    switch (g) {
      case InavSensorGraph.mag:
        return magAvailable;
      case InavSensorGraph.sonar:
        return sonarAvailable;
      case InavSensorGraph.airspeed:
        return airspeedAvailable;
      case InavSensorGraph.temperature:
        return temperatureAvailable;
      default:
        return true;
    }
  }

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    // 未连接时官方页面同样只有空曲线（MSP.send_message 静默失败），
    // 这里直接给出提示并跳过请求，避免在无链路时空转超时。
    if (!_msp.isConnected) {
      _isLoading = false;
      _error = '未连接飞控，暂无传感器数据';
      notifyListeners();
      return;
    }
    try {
      _msp.client.start();
      _status = await _service.readStatus();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ── 交互入口 ──

  void setEnabled(InavSensorGraph g, bool value) {
    if (!canToggle(g)) return;
    if (_enabled[g] == value) return;
    _enabled[g] = value;
    // 官方 change 事件里 `store.set('graphs_enabled', checkboxes)`（tabs/sensors.js:266）。
    unawaited(_persistEnabled(g, value));
    if (value) {
      // 官方 change 事件后立即 `startPolling()`（tabs/sensors.js:264）。
      startPolling();
    } else {
      _clearTrace(g);
      startPolling();
    }
    notifyListeners();
  }

  void setRate(InavSensorGraph g, int ms) {
    if (!_assignRate(g, ms)) return;
    // `tabs/sensors.js:400` 的 `store.set('sensor_settings', …)`。
    unawaited(_persistRate(g, ms));
    // 官方 `.rate select` / `.scale select` 变更后同样重排定时器
    // （tabs/sensors.js:390-392）。
    startPolling();
    notifyListeners();
  }

  void setScale(InavSensorGraph g, double v) {
    if (!_assignScale(g, v)) return;
    unawaited(_persistScale(g, v));
    // 官方 startPolling 里用新 scale 重建 heightScale.domain
    // （tabs/sensors.js:423-425），曲线缓冲不重置。
    startPolling();
    notifyListeners();
  }

  /// 只赋值、不触发定时器/落盘/通知（`loadPrefs` 与 `setRate` 共用）。
  /// 返回是否有实际变化。
  bool _assignRate(InavSensorGraph g, int ms) {
    switch (g) {
      case InavSensorGraph.gyro:
        if (gyroRate == ms) return false;
        gyroRate = ms;
        return true;
      case InavSensorGraph.accel:
        if (accelRate == ms) return false;
        accelRate = ms;
        return true;
      case InavSensorGraph.mag:
        if (magRate == ms) return false;
        magRate = ms;
        return true;
      case InavSensorGraph.baro:
        if (baroRate == ms) return false;
        baroRate = ms;
        return true;
      case InavSensorGraph.sonar:
        if (sonarRate == ms) return false;
        sonarRate = ms;
        return true;
      case InavSensorGraph.airspeed:
        if (airspeedRate == ms) return false;
        airspeedRate = ms;
        return true;
      case InavSensorGraph.debug:
        if (debugRate == ms) return false;
        debugRate = ms;
        return true;
      case InavSensorGraph.temperature:
        // 温度流固定 1000ms，官方该盒没有速率下拉（`tabs/sensors.html:263-385`）。
        return false;
    }
  }

  bool _assignScale(InavSensorGraph g, double v) {
    switch (g) {
      case InavSensorGraph.gyro:
        if (gyroScale == v) return false;
        gyroScale = v;
        return true;
      case InavSensorGraph.accel:
        if (accelScale == v) return false;
        accelScale = v;
        return true;
      case InavSensorGraph.mag:
        if (magScale == v) return false;
        magScale = v;
        return true;
      default:
        return false;
    }
  }

  /// 该曲线是否有缩放下拉，以及候选值（官方只有 gyro/accel/mag 三条带 `*_scale`）。
  static List<double> _scaleOptionsOf(InavSensorGraph g) {
    switch (g) {
      case InavSensorGraph.gyro:
        return kInavSensorGyroScaleOptions;
      case InavSensorGraph.accel:
        return kInavSensorAccelScaleOptions;
      case InavSensorGraph.mag:
        return kInavSensorMagScaleOptions;
      default:
        return const [];
    }
  }

  void _clearTrace(InavSensorGraph g) {
    switch (g) {
      case InavSensorGraph.gyro:
        gyroTrace.clear();
        break;
      case InavSensorGraph.accel:
        accelTrace.clear();
        break;
      case InavSensorGraph.mag:
        magTrace.clear();
        break;
      case InavSensorGraph.baro:
        altitudeTrace.clear();
        break;
      case InavSensorGraph.sonar:
        sonarTrace.clear();
        break;
      case InavSensorGraph.airspeed:
        airspeedTrace.clear();
        break;
      case InavSensorGraph.temperature:
        for (final t in temperatureTraces) {
          t.clear();
        }
        break;
      case InavSensorGraph.debug:
        for (final t in debugTraces) {
          t.clear();
        }
        break;
    }
  }

  // ── 轮询调度 ──

  Timer? _timer;
  bool _busy = false;
  final Stopwatch _clock = Stopwatch();
  final Map<String, int> _nextDue = {};

  /// 依当前勾选情况计算各条流的间隔（ms）。
  ///
  /// 官方注释 `tabs/sensors.js:413-417`：MSP_RAW_IMU 一条命令同时给出
  /// gyro/accel/mag，所以取三者中**最快**的间隔做拉取节拍，慢的只影响重绘。
  Map<String, int> _plannedRates() {
    final rates = <String, int>{};
    final imu = <int>[];
    if (isEnabled(InavSensorGraph.gyro)) imu.add(gyroRate);
    if (isEnabled(InavSensorGraph.accel)) imu.add(accelRate);
    if (isEnabled(InavSensorGraph.mag) && magAvailable) imu.add(magRate);
    if (imu.isNotEmpty) rates['imu'] = imu.reduce(math.min);
    if (isEnabled(InavSensorGraph.baro)) rates['baro'] = baroRate;
    if (isEnabled(InavSensorGraph.sonar) && sonarAvailable) {
      rates['sonar'] = sonarRate;
    }
    if (isEnabled(InavSensorGraph.airspeed) && airspeedAvailable) {
      rates['airspeed'] = airspeedRate;
    }
    if (isEnabled(InavSensorGraph.temperature) && temperatureAvailable) {
      rates['temperature'] = temperatureRateMs;
    }
    if (isEnabled(InavSensorGraph.debug)) rates['debug'] = debugRate;
    return rates;
  }

  void startPolling() {
    _timer?.cancel();
    _timer = null;
    _nextDue.clear();
    if (_disposed) return;
    // 无链路时不建定时器：否则每 50ms 一条注定超时的请求，白白占住单飞队列。
    if (!_msp.isConnected) return;

    final rates = _plannedRates();
    if (rates.isEmpty) return;

    final base = rates.values.reduce(math.min).clamp(10, 1000);
    for (final k in rates.keys) {
      _nextDue[k] = 0; // 首帧立即拉一次，官方 startPolling 也是立刻发
    }
    _clock
      ..reset()
      ..start();
    _timer = Timer.periodic(Duration(milliseconds: base), (_) {
      if (!_visible) return;
      _pump(rates);
    });
  }

  void stopPolling() {
    _timer?.cancel();
    _timer = null;
    _clock.stop();
  }

  /// 是否真的在轮询（无链路时为 false，页面据此不给"正在采集"的错觉）。
  bool get isPolling => _timer != null;

  Future<void> _pump(Map<String, int> rates) async {
    if (_busy || _disposed) return;
    _busy = true;
    try {
      _msp.client.start();
      final now = _clock.elapsedMilliseconds;
      for (final entry in rates.entries) {
        if (_disposed) break;
        final due = _nextDue[entry.key] ?? 0;
        if (now < due) continue;
        // 先占位再请求：单次请求可能长于节拍，避免同一流被重复排队。
        _nextDue[entry.key] = now + entry.value;
        // 官方每项独立回调，失败不影响其它流（A5「失败不阻塞后续项」）。
        try {
          await _pullStream(entry.key);
        } catch (_) {}
      }
      if (!_disposed) {
        revision++;
        notifyListeners();
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> _pullStream(String stream) async {
    switch (stream) {
      case 'imu':
        final imu = await _service.readRawImu(
          realtime: true,
          timeout: const Duration(milliseconds: 400),
          retries: 0,
        );
        _applyImu(imu);
        break;
      case 'baro':
        final alt = await _service.readAltitude(
          realtime: true,
          timeout: const Duration(milliseconds: 400),
          retries: 0,
        );
        _applyAltitude(alt);
        break;
      case 'sonar':
        sonar = await _service.readSonar(
            realtime: true,
            timeout: const Duration(milliseconds: 400),
            retries: 0);
        sonarTrace.add([sonar]);
        break;
      case 'airspeed':
        airspeed = await _service.readAirSpeed(
            realtime: true,
            timeout: const Duration(milliseconds: 400),
            retries: 0);
        airspeedTrace.add([airspeed]);
        break;
      case 'temperature':
        temperatures = await _service.readTemperatures(
            timeout: const Duration(milliseconds: 700), retries: 0);
        for (var i = 0; i < 8; i++) {
          temperatureTraces[i].add([temperatures[i]]);
        }
        break;
      case 'debug':
        debug = await _service.readDebug(
            realtime: true,
            timeout: const Duration(milliseconds: 400),
            retries: 0);
        for (var i = 0; i < 8; i++) {
          debugTraces[i].add([debug[i]]);
        }
        break;
    }
  }

  /// 官方 `js/msp/MSPHelper.js:174-190` 的缩放：
  /// accel 原始 /512、gyro 原始 *(4/16.4)、mag 原始 /1090。
  void _applyImu(InavRawImu imu) {
    accel = [
      imu.accX / 512.0,
      imu.accY / 512.0,
      imu.accZ / 512.0,
    ];
    gyro = [
      imu.gyroX * (4 / 16.4),
      imu.gyroY * (4 / 16.4),
      imu.gyroZ * (4 / 16.4),
    ];
    mag = [
      imu.magX / 1090.0,
      imu.magY / 1090.0,
      imu.magZ / 1090.0,
    ];
    if (isEnabled(InavSensorGraph.gyro)) gyroTrace.add(gyro);
    if (isEnabled(InavSensorGraph.accel)) accelTrace.add(accel);
    if (isEnabled(InavSensorGraph.mag) && magAvailable) magTrace.add(mag);
  }

  void _applyAltitude(InavAltitudeReading a) {
    altitude = a.altitudeM;
    barometer = a.barometerM;
    altitudeTrace.add([altitude, barometer]);
  }

  @override
  void dispose() {
    _disposed = true;
    stopPolling();
    super.dispose();
  }
}
