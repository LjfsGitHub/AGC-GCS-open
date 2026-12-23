import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../models/inav/inav_adsb_models.dart';
import '../../models/inav/inav_configuration_models.dart';
import '../../models/inav/inav_serial_port.dart';
import '../../models/inav/inav_serial_port_helper.dart';
import '../../models/inav/inav_setup_models.dart';
import '../../protocol/msp/msp_frame.dart';
import '../../providers/msp_provider.dart';
import '../../services/msp/msp_codes.dart';
import '../../services/inav/configuration_service.dart';
import '../../services/inav/gps_service.dart';
import '../../services/inav/inav_page_activity.dart';
import '../../services/inav/ports_service.dart';
import '../../services/msp/msp_settings_models.dart';
import '../../services/msp/msp_settings_service.dart';

/// 一个 setting 的「元信息 + 当前值」，供通用控件 [InavSettingField] 使用。
class InavGpsSetting {
  final MspSettingInfo info;
  dynamic value;
  InavGpsSetting({required this.info, required this.value});
}

/// u-blox 预设（官方 `tabs/gps.js:210 GPS_PRESETS`）。
///
/// 预设不是固件里的东西，官方也只是「把下面几个开关一次性改成预设值」，
/// 应用后用户仍可手改。
class InavGpsPreset {
  final String id;
  final String name;
  final bool galileo;
  final bool glonass;
  final bool beidou;
  final int rate;
  final List<String> description;

  const InavGpsPreset({
    required this.id,
    required this.name,
    required this.galileo,
    required this.glonass,
    required this.beidou,
    required this.rate,
    this.description = const <String>[],
  });
}

/// 官方 GPS_PRESETS 原样搬运（顺序也保持一致，最后一项是 manual）。
const List<InavGpsPreset> inavGpsPresets = <InavGpsPreset>[
  InavGpsPreset(
    id: 'm8',
    name: 'u-blox M8',
    galileo: true,
    glonass: true,
    beidou: true,
    rate: 8,
    description: [
      '4 GNSS constellations for maximum accuracy',
      '8Hz update rate (conservative for M8)',
      'Best for: Navigation, position hold, slower aircraft',
    ],
  ),
  InavGpsPreset(
    id: 'm9-precision',
    name: 'u-blox M9 (Precision Mode)',
    galileo: true,
    glonass: false,
    beidou: true,
    rate: 5,
    description: [
      '3 GNSS constellations (GPS+Galileo+Beidou) → 32 satellites',
      '5Hz update rate, HDOP ~1.0-1.3',
      'Best for: Long-range cruise, position hold, navigation missions',
    ],
  ),
  InavGpsPreset(
    id: 'm9-sport',
    name: 'u-blox M9 (Sport Mode)',
    galileo: true,
    glonass: false,
    beidou: true,
    rate: 10,
    description: [
      '3 GNSS constellations (GPS+Galileo+Beidou) → 16 satellites',
      '10Hz update rate (hardware limit), HDOP ~2.0-2.5',
      'Best for: Fast flying, racing, acrobatics, quick response',
    ],
  ),
  InavGpsPreset(
    id: 'm10',
    name: 'u-blox M10',
    galileo: true,
    glonass: false,
    beidou: true,
    rate: 8,
    description: [
      '3 GNSS constellations (GPS+Galileo+Beidou)',
      '8Hz update rate (safe for M10 default CPU clock)',
      'Best for: General use, balanced performance',
    ],
  ),
  InavGpsPreset(
    id: 'm10-highperf',
    name: 'u-blox M10 (High-Performance)',
    galileo: true,
    glonass: true,
    beidou: true,
    rate: 10,
    description: [
      '4 GNSS constellations for maximum satellites',
      '10Hz update rate (requires high-performance CPU clock)',
      'Only use if you KNOW your M10 has high-performance clock enabled',
    ],
  ),
  InavGpsPreset(
    id: 'manual',
    name: 'Manual Settings',
    galileo: false,
    glonass: false,
    beidou: false,
    rate: 0,
    description: [
      'Full control over constellation selection and update rate',
      'For advanced users and special requirements',
    ],
  ),
];

/// 按硬件版本猜预设：官方 `tabs/gps.js:280 detectGPSPreset`。
/// 0x48 = M8 / 0x49 = M9 / 0x4A = M10，其余走 manual。
String? inavGpsPresetForHwVersion(int hwVersion) {
  switch (hwVersion) {
    case 0x48:
      return 'm8';
    case 0x49:
      return 'm9-precision';
    case 0x4A:
      return 'm10';
    default:
      return null;
  }
}

/// AssistNow 下载链接拼装，逐字对齐官方 `js/ublox/UBLOX.js`。
///
/// 官方点击 Online/Offline 按钮后（`tabs/gps.js:683-697`）先用
/// `globalSettings.assistnowApiKey` 判空，再调 `ublox.loadAssistnowOnline/Offline`：
/// - `UBLOX.js:17-33`：`fmt=mga`、`gnss=gps,gal,bds,glo,qzss`、`period=5`、
///   `offline_gnss/offline_alm=gps,gal,bds,glo` 及两个 live 服务器域名；
/// - `UBLOX.js:216`：`https://online-live1.services.u-blox.com/GetOnlineData.ashx?...`
/// - `UBLOX.js:194`：`https://offline-live1.services.u-blox.com/GetOfflineData.ashx?...`
///
/// 该文件下载的是二进制 UBX-MGA 数据，官方随后 `splitUbloxData` 拆包并经
/// `sendUbloxCommand`（`MSPHelper.js:3688`，MSP2_INAV_GPS_UBLOX_COMMAND）逐条下发。
/// 本客户端不具备该 MSP 命令与 UBX 分包能力，故只提供「官方链接」供复制，
/// 不伪造下发成功。
abstract final class InavAssistNowUrls {
  static const onlineHost = 'online-live1.services.u-blox.com';
  static const offlineHost = 'offline-live1.services.u-blox.com';

  static String online(String token) =>
      'https://$onlineHost/GetOnlineData.ashx'
      '?token=$token'
      ';gnss=gps,gal,bds,glo,qzss'
      ';datatype=eph,alm,aux,pos'
      ';format=mga';

  static String offline(String token) =>
      'https://$offlineHost/GetOfflineData.ashx'
      '?token=$token'
      ';gnss=gps,gal,bds,glo'
      ';format=mga'
      ';period=5'
      ';resolution=1'
      ';alm=gps,gal,bds,glo';
}

/// GPS 协议名（官方 `js/fc.js:671 getGpsProtocols`）。
/// 索引直接写进 `MSP_MISC` 的 `gps_type` 字段。
const List<String> inavGpsProtocolNames = <String>[
  'UBLOX',
  'MSP',
  'FAKE',
];

/// SBAS 提供者名（官方 `js/fc.js:687 getGpsSbasProviders`），
/// 顺序与固件 `gps.h` 的 `sbasMode` 枚举一致，索引直接落 `gpsUbxSbas`。
const List<String> inavGpsSbasNames = <String>[
  'Autodetect',
  'European EGNOS',
  'North American WAAS',
  'Japanese MSAS',
  'Indian GAGAN',
  'SouthPAN (AU/NZ)',
  'Disabled',
];

/// 官方 gps.html 里走 Setting API 的 6 项。
const List<String> inavGpsSettingNames = <String>[
  'gps_ublox_nav_hz',
  'gps_ublox_use_galileo',
  'gps_ublox_use_beidou',
  'gps_ublox_use_glonass',
  'tz_offset',
  'tz_automatic_dst',
];

class InavGpsProvider with ChangeNotifier {
  final MspProvider _msp;
  late final InavGpsService _service = InavGpsService(_msp.client);
  late final InavConfigurationService _cfg =
      InavConfigurationService(_msp.client);
  late final MspSettingsService _settings = MspSettingsService(_msp.client);
  late final InavPortsService _ports = InavPortsService(_msp.client);

  // ---- 串口（官方 `gps.html:17-24` 的端口 / 波特率两个下拉）----
  //
  // 官方保存时走 `serialPortHelper.set($port.val(), 'GPS', $baud.val())`
  // （`gps.js:633`）：先 `clearByFunction('GPS')` 清掉所有端口的 GPS 位，
  // 再把目标端口功能**整个替换成** `['GPS']`、写 `sensors_baudrate`。
  List<InavSerialPort>? _serialPorts;

  /// 当前选中端口（identifier），-1 = 未读到。
  int _gpsPortId = -1;

  /// 当前波特率（sensors 组），0 = AUTO。
  int _gpsBaud = 115200;

  bool _portDirty = false;

  List<InavSerialPort>? get serialPorts => _serialPorts;
  int get gpsPortId => _gpsPortId;
  int get gpsBaud => _gpsBaud;
  bool get portDirty => _portDirty;

  /// GPS 波特率候选（GPS 属 `sensors` 组，官方 `serialPortHelper.bauds.sensors`）。
  List<int> get gpsBaudOptions => inavBaudsSensor;

  void setGpsPort(int identifier) {
    if (_gpsPortId == identifier) return;
    _gpsPortId = identifier;
    _portDirty = true;
    _configDirty = true;
    notifyListeners();
  }

  void setGpsBaud(int baud) {
    if (_gpsBaud == baud) return;
    _gpsBaud = baud;
    _portDirty = true;
    _configDirty = true;
    notifyListeners();
  }

  /// 从端口表里挑出「当前配了 GPS 的端口」，没有就退回第一个可用 UART。
  void _resolveGpsPort(List<InavSerialPort> ports) {
    _serialPorts = ports;
    final withGps = ports.where((p) => inavMaskHas(p.functionMask, 'GPS'));
    if (withGps.isNotEmpty) {
      final p = withGps.first;
      _gpsPortId = p.identifier;
      _gpsBaud = p.sensorsBaud;
      return;
    }
    // 没有端口配 GPS：默认选第一个不是 USB VCP 的端口（官方端口下拉同样不含 VCP）。
    final candidates =
        ports.where((p) => p.identifier != 20).toList(growable: false);
    _gpsPortId = candidates.isEmpty ? -1 : candidates.first.identifier;
    _gpsBaud = 115200;
  }

  /// 按官方 `serialPortHelper.set` 的语义算出写回后的端口表。
  List<InavSerialPort> _portsWithGps() => inavPortsWithGps(
        _serialPorts ?? const <InavSerialPort>[],
        portId: _gpsPortId,
        baud: _gpsBaud,
      );


  /// 串口功能位 `FUNCTION_TELEMETRY_MAVLINK`
  /// （官方 `inav/src/main/io/serial.h:42` = `1 << 8`）。
  static const int _serialFnTelemetryMavlink = 0x100;

  /// ADSB 整表轮询节流间隔。
  ///
  /// 官方 `tabs/gps.js:625`：`interval.add('adsb_pull', get_raw_adsb_data, 200)`，
  /// 与 `gps_pull`（`:616` 同为 200ms）同频。此前我方为减轻单队列负担降到 1s，
  /// 本轮按官方对齐改回 200ms（Timer.periodic 不会早于间隔触发，故每次都会取）。
  static const Duration adsbPollInterval = Duration(milliseconds: 200);

  bool _isLoading = false;
  bool _isSavingConfig = false;
  String? _error;
  String? _configError;
  InavRawGps? _gps;
  InavGpsStatistics? _stats;
  InavCompGps? _compGps;
  InavAdsbStatus? _adsb;
  bool _adsbSupported = false;
  DateTime _lastAdsbAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _pollTimer;
  bool _disposed = false;

  /// MSPV2_INAV_MISC 里的 GPS 相关字段（协议 / SBAS）。
  InavMiscConfig? _misc;

  /// gps_ublox_* 与 tz_* 六个 setting。
  final Map<String, InavGpsSetting> _settingsByName = <String, InavGpsSetting>{};

  /// 配置区是否有未保存改动。
  bool _configDirty = false;

  /// 被用户改过的 setting 名。保存时只写这些，避免把读失败的项用默认值覆盖回去
  /// （第 5 轮混控页「一条超时 = 一条逻辑条件被清空」就是无条件回写导致的）。
  final Set<String> _dirtySettings = <String>{};

  /// 协议 / SBAS 是否被改过（MISC 是整块写，改过才发）。
  bool _miscDirty = false;

  bool get isLoading => _isLoading;
  bool get isSavingConfig => _isSavingConfig;
  String? get error => _error;
  String? get configError => _configError;
  InavRawGps? get gps => _gps;
  InavGpsStatistics? get stats => _stats;
  InavCompGps? get compGps => _compGps;
  InavMiscConfig? get misc => _misc;
  bool get configDirty => _configDirty;

  /// ADSB 整表最新一次结果（未启用时为 null）。
  InavAdsbStatus? get adsb => _adsb;

  /// 官方 `tabs/gps.js:616-626`：`ADSB` 块只在「固件 >= 8.0.0 且存在一个
  /// 配置了 `TELEMETRY_MAVLINK` 的串口」时才显示并开始轮询，否则整块隐藏。
  bool get adsbSupported => _adsbSupported;

  /// 切页保活后本 provider 仍然活着，但只有这一页可见时才值得轮询 GPS。
  final InavPageActivity? activity;

  InavGpsProvider({required MspProvider mspProvider, this.activity})
      : _msp = mspProvider;

  bool get _visible => activity == null || activity!.isActive('gps');

  InavGpsSetting? setting(String name) => _settingsByName[name];
  bool hasSetting(String name) => _settingsByName.containsKey(name);

  /// 测试用：直接注入统计数据（绕开真机 MSP），用于验证自动识别链路。
  @visibleForTesting
  void debugSeedStats(InavGpsStatistics? stats) {
    _stats = stats;
    notifyListeners();
  }

  /// u-blox 硬件版本（来自 `MSP_GPSSTATISTICS` 第 20 字节，
  /// 官方 `MSPHelper.js:237-240`）。0 表示固件没提供。
  int get gpsHwVersion => _stats?.hwVersion ?? 0;

  /// 按硬件版本自动识别出的预设 id（官方 `gps.js:280-287 detectGPSPreset`）。
  /// 返回 null 表示无法识别，UI 应回落到 manual，不能假装成功。
  String? get detectedGpsPresetId => inavGpsPresetForHwVersion(gpsHwVersion);

  /// 识别出的预设显示名（`gps.js:305` 显示 `GPS_PRESETS[id].name`）。
  String? get detectedGpsPresetName {
    final id = detectedGpsPresetId;
    if (id == null) return null;
    return inavGpsPresets.where((p) => p.id == id).firstOrNull?.name;
  }

  Future<void> _fetchAll({bool includeAdsb = true}) async {
    _gps = await _service.readRawGps();
    _stats = await _service.readGpsStatistics();
    _compGps = await _service.readCompGps();
    if (includeAdsb && _adsbSupported && _msp.isConnected) {
      // 断连或该固件没有 ADSB 时直接跳过，别让空请求占死单队列。
      _lastAdsbAt = DateTime.now();
      final a = await _service.readAdsbVehicles();
      if (a != null) _adsb = a;
    }
  }

  /// 探测 ADSB 是否可用（版本 + 串口功能位）。每次 [load] 重探一次，
  /// 用户改了 ports 再回来能看到状态变化。
  Future<void> _probeAdsbSupport() async {
    _adsbSupported = false;
    final v = _msp.fcVersion;
    // 官方用 `semver.gte(FC.CONFIG.flightControllerVersion, "8.0.0")`。
    if (v == null || !inavFirmwareAtLeast(v, '8.0.0')) {
      // 支持条件不成立时不能留上一轮的快照：官方那张 `vehicleVectorSource`
      // 只在该分支里建（`gps.js:616-626`），条件不成立时图层根本不存在，
      // 也就不会继续画「已经过期」的旧目标。
      _adsb = null;
      return;
    }
    try {
      final ports = await _ports.loadPorts();
      _adsbSupported = inavPortsHaveMavlink(ports);
    } catch (e) {
      debugPrint('[INAV GPS 页] 端口读取失败，ADSB 块保持隐藏：$e');
    }
    if (!_adsbSupported) _adsb = null;
  }

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _msp.client.start();
      await _probeAdsbSupport();
      await _fetchAll();
      notifyListeners();
      await _loadConfig();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// 读 GPS 配置区：MISC（协议/SBAS）+ 6 个 setting。
  ///
  /// 每项独立容错：固件没有的项（比如老固件没有 `gps_ublox_nav_hz`）直接不显示，
  /// 不要因为一项缺失就让整个配置区空掉。
  Future<void> _loadConfig() async {
    _configError = null;
    // 端口/波特率（官方 GPS 页顶部两个下拉的数据源）。
    try {
      _resolveGpsPort(await _ports.loadPorts());
    } catch (e) {
      debugPrint('[INAV GPS 页] 串口读取失败：$e');
    }
    try {
      _misc = await _cfg.readMisc();
    } catch (e) {
      _configError = e.toString();
      debugPrint('[INAV GPS 页] MISC 读取失败：$e');
    }
    notifyListeners();

    for (final name in inavGpsSettingNames) {
      if (_settingsByName.containsKey(name)) continue;
      try {
        final info = await _settings.getSettingInfoByName(name);
        if (info == null) continue;
        var val = await _settings.getSettingValue(info);
        if (info.isLookup) {
          final idx = (val is num)
              ? val.toInt()
              : int.tryParse(val?.toString() ?? '') ?? 0;
          final list = info.lookupValues;
          val = (list != null && list.isNotEmpty)
              ? list[idx.clamp(0, list.length - 1)]
              : '';
        }
        _settingsByName[name] =
            InavGpsSetting(info: info, value: val);
      } catch (e) {
        debugPrint('[INAV GPS 页] setting $name 读取失败：$e');
      }
      notifyListeners();
    }
  }

  void setProtocol(int gpsType) {
    final m = _misc;
    if (m == null) return;
    _misc = m.copyWith(gpsType: gpsType);
    _miscDirty = true;
    _configDirty = true;
    notifyListeners();
  }

  void setSbas(int sbas) {
    final m = _misc;
    if (m == null) return;
    _misc = m.copyWith(gpsUbxSbas: sbas);
    _miscDirty = true;
    _configDirty = true;
    notifyListeners();
  }

  void setSettingValue(String name, dynamic value) {
    final s = _settingsByName[name];
    if (s == null) return;
    s.value = value;
    _dirtySettings.add(name);
    _configDirty = true;
    notifyListeners();
  }

  /// 应用官方预设：把三个星座开关 + 更新率一次性写成本地值。
  ///
  /// `manual` 只解锁手改，不做任何改动（官方 `applyGPSPreset('manual')` 同义）。
  bool applyPreset(String presetId) {
    final preset = inavGpsPresets.where((p) => p.id == presetId).firstOrNull;
    if (preset == null) return false;
    if (presetId == 'manual') return true;
    _writeBoolSetting('gps_ublox_use_galileo', preset.galileo);
    _writeBoolSetting('gps_ublox_use_glonass', preset.glonass);
    _writeBoolSetting('gps_ublox_use_beidou', preset.beidou);
    final navHz = _settingsByName['gps_ublox_nav_hz'];
    if (navHz != null) {
      navHz.value = preset.rate;
      _dirtySettings.add('gps_ublox_nav_hz');
    }
    _dirtySettings.addAll(const [
      'gps_ublox_use_galileo',
      'gps_ublox_use_glonass',
      'gps_ublox_use_beidou',
    ]);
    _configDirty = true;
    notifyListeners();
    return true;
  }

  void _writeBoolSetting(String name, bool on) {
    final s = _settingsByName[name];
    if (s == null) return;
    // 固件回的是 0/1 数值，lookup 的固件回的是字符串，两种都兼容。
    final v = s.value;
    s.value = (v is String) ? (on ? 'ON' : 'OFF') : (on ? 1 : 0);
    _dirtySettings.add(name);
  }

  /// 保存配置区：先写 MISC（协议/SBAS），再逐个写有变化的 setting，最后 EEPROM。
  Future<void> saveConfig() async {
    if (_isSavingConfig) return;
    _isSavingConfig = true;
    _configError = null;
    notifyListeners();
    try {
      final m = _misc;
      if (m != null && _miscDirty) await _cfg.writeMisc(m);
      // 只写用户真改过的项：没改的不写，读失败的不写。
      for (final name in _dirtySettings) {
        final s = _settingsByName[name];
        if (s == null) continue;
        try {
          await _settings.setSettingValue(s.info, s.value);
        } catch (e) {
          debugPrint('[INAV GPS 页] setting $name 写入失败：$e');
        }
      }
      // 官方 `gps.js:633`：保存时先落串口配置（`serialPortHelper.set` +
      // `saveSerialPorts`），再 EEPROM。只写用户改过端口/波特率时。
      if (_portDirty && (_serialPorts?.isNotEmpty ?? false)) {
        await _ports.savePorts(_portsWithGps());
        _portDirty = false;
        try {
          _resolveGpsPort(await _ports.loadPorts());
        } catch (_) {}
      }
      await _cfg.commitToEeprom();
      // 官方 `gps.js:94-108` 的 `setExitPoint(reboot)`：GPS 页改的是协议/端口/波特率
      // 这类初始化参数，只写 EEPROM 不重启不生效。
      try {
        await _msp.client.request(
          code: MspCodes.mspSetReboot,
          version: MspProtocolVersion.v2,
          timeout: const Duration(milliseconds: 800),
          retries: 1,
        );
      } catch (_) {
        // 重启瞬间断链属预期
      }
      await _msp.reconnectAfterReboot();
      _dirtySettings.clear();
      _miscDirty = false;
      _configDirty = false;
    } catch (e) {
      _configError = e.toString();
    } finally {
      _isSavingConfig = false;
      notifyListeners();
    }
  }

  void startPolling({Duration interval = const Duration(milliseconds: 200)}) {
    if (_disposed) return;
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(interval, (_) async {
      if (!_visible) return;
      try {
        _msp.client.start();
        // ADSB 走节流：与官方 gps.js:625 同频，200ms 一轮。
        final wantAdsb = _adsbSupported &&
            DateTime.now().difference(_lastAdsbAt) >= adsbPollInterval;
        await _fetchAll(includeAdsb: wantAdsb);
        notifyListeners();
      } catch (_) {}
    });
  }

  void stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  @override
  void dispose() {
    _disposed = true;
    stopPolling();
    super.dispose();
  }
}

/// 简单 semver 比较：只比 major.minor.patch，后缀（`-RC1` / `+build`）丢弃。
///
/// 官方 `tabs/gps.js:616` 用 `semver.gte(FC.CONFIG.flightControllerVersion, "8.0.0")`
/// 决定 ADSB 块是否出现；这里给同口径的判定，便于单测。
bool inavFirmwareAtLeast(String version, String min) {
  List<int> parse(String v) => v
      .split(RegExp(r'[^0-9]+'))
      .where((s) => s.isNotEmpty)
      .take(3)
      .map((s) => int.tryParse(s) ?? 0)
      .toList(growable: false);
  final a = parse(version);
  final b = parse(min);
  for (var i = 0; i < 3; i++) {
    final x = i < a.length ? a[i] : 0;
    final y = i < b.length ? b[i] : 0;
    if (x != y) return x > y;
  }
  return true;
}

/// 是否存在配置了 `TELEMETRY_MAVLINK` 的串口。
///
/// 官方 `tabs/gps.js:620-624` 遍历 `FC.SERIAL_CONFIG.ports`，只要有一个端口
/// 的 functions 含 `TELEMETRY_MAVLINK` 就显示 ADSB 块并开始轮询。
/// 功能位定义见 `inav/src/main/io/serial.h:42`（`FUNCTION_TELEMETRY_MAVLINK = 1 << 8`）。
bool inavPortsHaveMavlink(List<InavSerialPort> ports) => ports
    .any((p) => (p.functionMask & InavGpsProvider._serialFnTelemetryMavlink) != 0);
