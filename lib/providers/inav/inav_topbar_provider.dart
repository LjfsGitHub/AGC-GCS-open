import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../models/inav/inav_setup_models.dart';
import '../../models/inav/inav_storage_models.dart';
import '../../protocol/msp/msp_frame.dart';
import '../../providers/msp_provider.dart';
import '../../services/connection_service.dart';
import '../../services/inav/blackbox_service.dart';
import '../../services/inav/setup_service.dart';
import '../../services/msp/msp_codes.dart';

/// INAV 顶部状态栏数据：版本、传感器状态、电池、黑匣子、配置下拉
/// INAV 配置/混控/电池 profile 数量（与固件一致，通常为 3/2/3）
class InavTopBarProvider with ChangeNotifier {
  static const int configProfileCount = 3;
  static const int mixerProfileCount = 2;
  static const int batteryProfileCount = 3;

  final MspProvider _msp;
  late final InavSetupService _setupService = InavSetupService(_msp.client);
  late final InavBlackboxService _bbService = InavBlackboxService(_msp.client);

  Timer? _pollTimer;
  Timer? _storageTimer;
  bool _disposed = false;

  /// 顶栏电压/传感器方块/CPU 之类：对齐官方 periodicStatusUpdater
  /// （115200 波特时 300ms）。
  static const Duration defaultInterval = Duration(milliseconds: 300);

  /// 黑匣子/存储探测：官方不在状态刷新链路里做，我们单独低频跑，
  /// 否则一次 1200ms 超时会把整条单飞 MSP 链路堵住 2~5 秒。
  static const Duration storageInterval = Duration(seconds: 60);

  InavStatus? _status;
  InavAnalog? _analog;
  InavDataflashSummary? _dataflash;
  InavSdcardSummary? _sdcard;

  /// 每格状态：0=未检测到 / 1=正常 / 2=故障（官方红色）。
  /// 没读到 MSP_SENSOR_STATUS 前保持 null，UI 退回按 activeSensors 位判定，
  /// 避免一次超时就把全部格子误标为故障。
  List<int>? _sensorHealth;
  List<int>? _boxIds;
  List<int>? _modeWords;
  DateTime? _lastMspAt;

  InavStatus? get status => _status;
  InavAnalog? get analog => _analog;
  InavDataflashSummary? get dataflash => _dataflash;
  InavSdcardSummary? get sdcard => _sdcard;

  /// 官方底部状态栏的 MSP 统计（`js/serial_backend.js:502-506`）。
  int get packetErrorCount => _msp.client.packetErrorCount;
  double get mspLoad => _msp.client.mspLoad;
  int get mspRoundtripMs => _msp.client.mspRoundtripMs.round();
  int get mspHardwareRoundtripMs =>
      _msp.client.mspHardwareRoundtripMs.round();
  int get mspProtocolVersion =>
      _msp.client.lastFrameVersion == MspProtocolVersion.v1 ? 1 : 2;

  /// 官方 `js/periodicStatusUpdater.js:42-76` 的三态安全图标。
  /// ARM 用官方 armingFlags 的 `ARMED`(bit2)；FAILSAFE / LINK 从
  /// `MSP_STATUS`(101) 的 box flags + `MSP_BOXIDS`(119) 判定：
  /// FAILSAFE 的 permanentId = 27（`js/flightModes.js:94-98`）。
  bool get isArmed => (_status?.armingFlags ?? 0) & (1 << 2) != 0;

  bool get isFailsafeActive {
    const failsafePermanentId = 27;
    final ids = _boxIds;
    final words = _modeWords;
    if (ids == null || words == null) return false;
    final bit = ids.indexOf(failsafePermanentId);
    if (bit < 0) return false;
    final word = bit ~/ 32;
    if (word >= words.length) return false;
    return (words[word] & (1 << (bit % 32))) != 0;
  }

  /// 官方按 `analog_last_received_timestamp` 判定链路活跃；
  /// 我方 300ms 轮询，3 个周期（900ms）没回包即视为失联。
  bool get isLinkActive {
    final t = _lastMspAt;
    return t != null && DateTime.now().difference(t) < defaultInterval * 3;
  }

  /// 电量颜色：官方 `periodicStatusUpdater.js:79-99` 用飞控给出的
  /// 低压/容量阈值判红；我方直接用 analog 里的 `batteryState`
  /// （0=正常，>0=警告/临界），避免再拉一轮 Setting API。
  bool get isBatteryLow => (_analog?.batteryState ?? 0) > 0;
  int get batteryPercent => _analog?.batteryPercent ?? 0;

  /// 电芯串数（`MSP_ANALOG` 高位 4bit）；0 = 飞控没配电池 / 未读到。
  int get batteryCells => analog?.cellCount ?? 0;

  /// 单片电压。竞品顶栏直接给 `14.34V / 4S / 3.58V`，
  /// 现场判断「是不是某一串拖后腿」靠的就是这个数，由总压除串数得出。
  double get cellVoltageV {
    final v = analog?.voltageV ?? 0;
    final n = batteryCells;
    if (n <= 0) return 0;
    return v / n;
  }

  /// 单片电压是否偏低（3.5V 沿用 INAV 默认的最小电芯告警线）。
  ///
  /// 必须先排除「没有电池」：飞控未接电池时 `voltageV` 常见 0.0~0.3V 的
  /// 残压，除以串数后必然 <3.5V，会被误判成严重低压。真实电池最低也在
  /// 3V/片以上（3S 约 9V），所以这里要求总压 ≥1V 才参与判定。
  bool get isCellVoltageLow {
    final v = cellVoltageV;
    final total = analog?.voltageV ?? 0;
    return total >= 1.0 && v > 0 && v < 3.5;
  }

  /// 固件自报的 CPU 负载（%）。`MSP_STATUS`(101) 已 deprecated，
  /// 这里只在 `MSPV2_INAV_STATUS` 里取；读不到时为 null，UI 不渲染该格子。
  int? get cpuLoad => status?.cpuLoad;

  /// 可用于记日志的剩余空间（字节）。0 = 有 flash 但已写满，
  /// null = 既无 dataflash 也无 SD 卡（或还没探测完）。
  ///
  /// 官方 `onboard_logging.js` 只在黑匣子页展示这个数，但「这次飞行能不能
  /// 记日志」是起飞前就要知道的事，所以窄屏顶栏也放一份。
  int? get freeStorageBytes {
    final df = dataflash;
    if (df != null && df.supported) {
      return (df.totalSize - df.usedSize).clamp(0, df.totalSize);
    }
    final sd = sdcard;
    if (sd != null && sd.supported) {
      return sd.freeSizeKb * 1024;
    }
    return null;
  }

  /// 解锁前检查位：官方 `tabs/setup.js` 只列这 8 项，顺序与
  /// `setup_page.dart` 的 `_ArmingChecks._bits` 完全一致。
  /// 顶栏徽标只报条数，点进去看 setup 页的完整清单。
  static const List<int> prearmCheckBits = [8, 9, 10, 11, 12, 13, 26, 15];

  /// 当前阻止解锁的项数；未连接 / 未读到状态时返回 null（不显示徽标）。
  int? get prearmFailCount {
    final s = status;
    if (s == null) return null;
    var n = 0;
    for (final bit in prearmCheckBits) {
      if ((s.armingFlags >> bit) & 1 != 0) n++;
    }
    return n;
  }

  /// 官方 `js/gui.js:178-222` 的 armingFlags 表（注释掉的两项不算）。
  static const Map<int, String> armingFlagNames = <int, String>{
    1 << 2: 'ARMED',
    1 << 4: 'SIMULATOR_MODE',
    1 << 6: 'ARMING_DISABLED_GEOZONE',
    1 << 7: 'ARMING_DISABLED_FAILSAFE_SYSTEM',
    1 << 8: 'ARMING_DISABLED_NOT_LEVEL',
    1 << 9: 'ARMING_DISABLED_SENSORS_CALIBRATING',
    1 << 10: 'ARMING_DISABLED_SYSTEM_OVERLOADED',
    1 << 11: 'ARMING_DISABLED_NAVIGATION_UNSAFE',
    1 << 12: 'ARMING_DISABLED_COMPASS_NOT_CALIBRATED',
    1 << 13: 'ARMING_DISABLED_ACCELEROMETER_NOT_CALIBRATED',
    1 << 14: 'ARMING_DISABLED_ARM_SWITCH',
    1 << 15: 'ARMING_DISABLED_HARDWARE_FAILURE',
    1 << 16: 'ARMING_DISABLED_BOXFAILSAFE',
    1 << 18: 'ARMING_DISABLED_RC_LINK',
    1 << 19: 'ARMING_DISABLED_THROTTLE',
    1 << 20: 'ARMING_DISABLED_CLI',
    1 << 21: 'ARMING_DISABLED_CMS_MENU',
    1 << 22: 'ARMING_DISABLED_OSD_MENU',
    1 << 23: 'ARMING_DISABLED_ROLLPITCH_NOT_CENTERED',
    1 << 24: 'ARMING_DISABLED_SERVO_AUTOTRIM',
    1 << 25: 'ARMING_DISABLED_OOM',
    1 << 26: 'ARMING_DISABLED_INVALID_SETTING',
    1 << 27: 'ARMING_DISABLED_PWM_OUTPUT_ERROR',
    1 << 28: 'ARMING_DISABLED_NO_PREARM',
    1 << 29: 'ARMING_DISABLED_DSHOT_BEEPER',
    1 << 30: 'ARMING_DISABLED_LANDING_DETECTED',
  };

  String get armingFlagsText {
    final flags = _status?.armingFlags ?? 0;
    final names = <String>[];
    for (var i = 0; i < 32; i++) {
      final bit = 1 << i;
      final name = armingFlagNames[bit];
      if (name != null && (flags & bit) != 0) names.add(name);
    }
    return names.isEmpty ? '-' : names.join(', ');
  }

  /// 传感器位定义，逐字对齐官方 `js/serial_backend.js:622-641` 的
  /// `have_sensor()`（acc 与 gyro 共用 bit0）。
  /// 旧值整体错位（acc=bit1、gps=bit7…），导致顶栏 6/8 个格子读错位；
  /// 同仓库 `sensors_provider.dart:233-244` 与 `calibration_page.dart:37/40`
  /// 用的都是本组官方位，只有顶栏这一处不一致。
  static const int sensorGyro = 1 << 0;
  static const int sensorAcc = 1 << 0;
  static const int sensorBaro = 1 << 1;
  static const int sensorMag = 1 << 2;
  static const int sensorGps = 1 << 3;
  static const int sensorSonar = 1 << 4; // SENSOR_RANGEFINDER
  static const int sensorOpflow = 1 << 5;
  static const int sensorSpeed = 1 << 6; // SENSOR_PITOT / airspeed

  /// `MSP_SENSOR_STATUS` (151) payload 的下标，逐字对齐官方
  /// `js/msp/MSPHelper.js:161-170`：0=硬件健康总标志，1=gyro，2=acc，
  /// 3=mag，4=baro，5=gps，6=range/sonar，7=speed/airspeed，8=flow/opflow。
  static const int healthGyro = 1;
  static const int healthAcc = 2;
  static const int healthMag = 3;
  static const int healthBaro = 4;
  static const int healthGps = 5;
  static const int healthSonar = 6;
  static const int healthSpeed = 7;
  static const int healthOpflow = 8;

  InavTopBarProvider({required MspProvider mspProvider}) : _msp = mspProvider;

  bool isSensorActive(int mask) {
    final s = _status?.activeSensors ?? 0;
    return (s & mask) != 0;
  }

  /// 官方 `sensor_status_update_icon()` 的三态（serial_backend.js:564-582）：
  /// status==1 正常、status==0 未装、其余（通常是 2）故障 → 红色。
  int sensorState(int healthIndex) {
    final h = _sensorHealth;
    if (h == null || healthIndex <= 0 || healthIndex >= h.length) return 0;
    return h[healthIndex];
  }

  void _safeNotify() {
    if (_disposed) return;
    notifyListeners();
  }

  Future<void> refresh() async {
    if (_disposed) return;
    final cs = ConnectionService();
    if (!cs.isConnected || cs.detectedProtocol != ProtocolType.msp) {
      final hadData = _status != null || _analog != null;
      _status = null;
      _analog = null;
      _sensorHealth = null;
      _dataflash = null;
      _sdcard = null;
      if (hadData) _safeNotify();
      return;
    }
    try {
      _msp.client.start();
      final st = await _setupService.readStatus();
      final an = await _setupService.readAnalog();
      // 官方 periodicStatusUpdater.run() 每个 tick 还发一条 MSP_SENSOR_STATUS
      // （periodicStatusUpdater.js:102）：每格 0/1/2，2 即故障（红色）。
      // 失败时保留上一帧，不能把偶发超时误判成「全部传感器故障」。
      try {
        final hs = await _msp.client.request(
          code: MspCodes.mspSensorStatus,
          timeout: const Duration(milliseconds: 500),
          retries: 1,
        );
        if (!hs.isUnsupported && hs.payload.length >= 9) {
          _sensorHealth =
              List<int>.unmodifiable(hs.payload.take(9).toList());
        }
      } catch (_) {}
      // 官方 periodicStatusUpdater 每个 tick 还发 MSP_STATUS(101) + 依赖
      // MSP_BOXIDS(119) 判定 ARM / FAILSAFE 激活（js/fc.js:987-1000）。
      try {
        if (_boxIds == null) {
          final ids = await _msp.client.request(
            code: MspCodes.mspBoxIds,
            timeout: const Duration(milliseconds: 500),
            retries: 1,
          );
          if (!ids.isUnsupported && ids.payload.isNotEmpty) {
            _boxIds = List<int>.from(ids.payload);
          }
        }
        final md = await _msp.client.request(
          code: MspCodes.mspStatus,
          timeout: const Duration(milliseconds: 500),
          retries: 1,
        );
        if (!md.isUnsupported && md.payload.length >= 10) {
          final bd = ByteData.sublistView(md.payload);
          final words = <int>[];
          // MSP_STATUS: cycle(2) + i2c(2) + sensors(2) = 6 字节，之后是 u32 模式位。
          for (var o = 6; o + 4 <= md.payload.length; o += 4) {
            words.add(bd.getUint32(o, Endian.little));
          }
          _modeWords = words;
        }
        // 注意：MSP_STATUS(101) 已被 INAV 9.1 标记 deprecated、10.0 移除。
        // 链路活跃不能由它决定——否则 101 一消失/超时，_lastMspAt 不更新，
        // LINK 图标会误报失联。这里用本轮已成功的 0x2000/analog 作为链路证据。
      } catch (_) {}
      _lastMspAt = DateTime.now();
      if (_disposed) return;
      _status = st;
      _analog = an;
      _safeNotify();
    } catch (_) {
      // 单次失败不清空：保持上一帧，避免顶栏闪烁
    }
  }

  /// 低频探测存储（黑匣子/SD），失败静默。
  Future<void> _refreshStorage() async {
    if (_disposed) return;
    final cs = ConnectionService();
    if (!cs.isConnected || cs.detectedProtocol != ProtocolType.msp) return;
    try {
      _dataflash = await _bbService.readDataflashSummary();
    } catch (_) {
      _dataflash = null;
    }
    try {
      _sdcard = await _bbService.readSdcardSummary();
    } catch (_) {
      _sdcard = null;
    }
    _safeNotify();
  }

  void startPolling({Duration interval = defaultInterval}) {
    _pollTimer?.cancel();
    _storageTimer?.cancel();
    refresh();
    _pollTimer = Timer.periodic(interval, (_) => refresh());
    _storageTimer = Timer.periodic(storageInterval, (_) => _refreshStorage());
    unawaited(_refreshStorage());
  }

  void stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _storageTimer?.cancel();
    _storageTimer = null;
  }

  /// 设置当前配置(Control) profile，index 0-based，通常 0..2。
  ///
  /// 官方 `configurator_main.js:643` 用的是专用命令 `MSP_SELECT_SETTING(210)`，
  /// 载荷一个字节。切完官方会重载当前 tab 的数据（`gui.js:224-241`
  /// `updateProfileChange` → `GUI.updateActivatedTab()`）。
  Future<bool> setConfigProfile(int index) async {
    if (index < 0 || index >= configProfileCount) return false;
    try {
      await _msp.client.request(
        code: MspCodes.mspSelectSetting,
        payload: Uint8List.fromList(<int>[index]),
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 1500),
        retries: 2,
      );
      await refresh();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 设置当前混控 profile，index 0-based，通常 0..1。
  ///
  /// 官方 `configurator_main.js:613-637` 的完整链路：先停状态轮询（否则弹确认框
  /// 期间到达的状态包会把下拉框弹回旧值）→ 弹确认框 → 发
  /// `MSP2_INAV_SELECT_MIXER_PROFILE(0x2080)` → `MSP_SET_REBOOT` 重启 → 重连。
  /// 确认框在 UI 层（`inav_topbar.dart`），这里负责发命令 + 重启 + 重连。
  Future<bool> setMixerProfile(int index) async {
    if (index < 0 || index >= mixerProfileCount) return false;
    // 切档会重启，轮询先停，免得重启瞬间连续超时刷错误。
    stopPolling();
    try {
      await _msp.client.request(
        code: MspCodes.msp2InavSelectMixerProfile,
        payload: Uint8List.fromList(<int>[index]),
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 1500),
        retries: 2,
      );
      await _msp.client.request(
        code: MspCodes.mspSetReboot,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 800),
        retries: 1,
      );
      // 先挂重连再等，避免飞控重启期间反复读失败。
      unawaited(_msp.reconnectAfterReboot());
      return true;
    } catch (_) {
      return false;
    } finally {
      // 无论成败都恢复轮询（断开时 refresh 自身会短路）。
      startPolling();
    }
  }

  /// 设置当前电池 profile，index 0-based，通常 0..2。
  /// 官方 `configurator_main.js:647`：`MSP2_INAV_SELECT_BATTERY_PROFILE(0x2018)`。
  Future<bool> setBatteryProfile(int index) async {
    if (index < 0 || index >= batteryProfileCount) return false;
    try {
      await _msp.client.request(
        code: MspCodes.msp2InavSelectBatteryProfile,
        payload: Uint8List.fromList(<int>[index]),
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 1500),
        retries: 2,
      );
      await refresh();
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    stopPolling();
    super.dispose();
  }
}
