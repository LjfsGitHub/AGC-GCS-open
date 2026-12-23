import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import '../config/app_config.dart';
import '../features/uom/uom_config.dart';
import '../features/uom/uom_testcase_profile.dart';
import '../models/dtu_connect_mode.dart';
import '../models/map_offline_mode.dart';
import '../models/mission.dart';
import '../models/geofence_plan.dart';
import '../utils/yuanqi_style_id.dart';
import '../utils/usb_port_priority.dart';
import 'rc_overlay_settings_notifier.dart';
import 'video/video_telemetry_link_service.dart';

/// 存储服务
/// 用于保存和加载连接参数等设置
class StorageService {
  static final StorageService _instance = StorageService._internal();
  factory StorageService() => _instance;
  StorageService._internal();

  /// 「遥测速率」设置：用户手动指定的全局主数据流目标频率（Hz）。
  /// 0 = 自动（按链路默认）；>0 时所有链路统一使用该频率（用于 MLRS/低带宽数传）。
  static const String telemetryStreamRateHzKey = 'telemetry_stream_rate_hz';

  SharedPreferences? _prefs;
  bool _rtspForceTcpMigrationChecked = false;

  // 运行时视频开关状态（不持久化，每次启动都重置为 false）
  bool _runtimeVideoEnabled = false;

  /// 初始化
  Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();
    if (!_rtspForceTcpMigrationChecked) {
      _rtspForceTcpMigrationChecked = true;
      await migrateRtspForceTcpIfNeeded();
    }
  }

  /// 一次性修复：旧版误对聚合 V4（8554/8555 私网 RTSP）自动开启 forceTcp。
  /// 在应用启动时执行，避免用户未打开视频设置页时旧值仍生效。
  Future<void> migrateRtspForceTcpIfNeeded() async {
    final prefs = _prefs;
    if (prefs == null) return;
    if (prefs.getBool('video_rtsp_force_tcp_v4_migrated') ?? false) return;
    if (!(prefs.getBool('video_rtsp_force_tcp') ?? false)) {
      await prefs.setBool('video_rtsp_force_tcp_v4_migrated', true);
      return;
    }
    final rtspUrl = prefs.getString('video_rtsp_url')?.trim() ?? '';
    if (rtspUrl.isEmpty ||
        !VideoTelemetryLinkService.shouldAutoTelemetryForRtsp(rtspUrl)) {
      await prefs.setBool('video_rtsp_force_tcp_v4_migrated', true);
      return;
    }
    await prefs.setBool('video_rtsp_force_tcp', false);
    await prefs.setBool('video_rtsp_force_tcp_v4_migrated', true);
  }

  /// 获取字符串
  String? getString(String key) {
    return _prefs?.getString(key);
  }

  /// 保存字符串
  Future<bool> setString(String key, String value) async {
    await init();
    return await _prefs?.setString(key, value) ?? false;
  }

  /// 获取整数
  int getInt(String key, int defaultValue) {
    return _prefs?.getInt(key) ?? defaultValue;
  }

  /// 保存整数
  Future<bool> setInt(String key, int value) async {
    await init();
    return await _prefs?.setInt(key, value) ?? false;
  }

  /// 键是否已存在于 SharedPreferences（用于区分「从未写入」与「显式 false」）。
  bool containsKey(String key) {
    return _prefs?.containsKey(key) ?? false;
  }

  /// 获取布尔值
  bool getBool(String key, bool defaultValue) {
    return _prefs?.getBool(key) ?? defaultValue;
  }

  /// 保存布尔值
  Future<bool> setBool(String key, bool value) async {
    await init();
    return await _prefs?.setBool(key, value) ?? false;
  }

  /// 获取双精度浮点数
  double getDouble(String key, double defaultValue) {
    return _prefs?.getDouble(key) ?? defaultValue;
  }

  /// 保存双精度浮点数
  Future<bool> setDouble(String key, double value) async {
    await init();
    return await _prefs?.setDouble(key, value) ?? false;
  }

  /// 并行写入多个 double（单次 [init]），缩短多键写入总等待时间。
  Future<void> setDoublesParallel(Map<String, double> values) async {
    if (values.isEmpty) return;
    await init();
    final prefs = _prefs;
    if (prefs == null) return;
    await Future.wait([
      for (final e in values.entries) prefs.setDouble(e.key, e.value),
    ]);
  }

  /// 删除键
  Future<bool> remove(String key) async {
    await init();
    return await _prefs?.remove(key) ?? false;
  }

  /// 清空所有数据
  Future<bool> clear() async {
    await init();
    return await _prefs?.clear() ?? false;
  }

  /// 保存TCP连接参数
  Future<bool> saveTcpSettings(String host, int port) async {
    await init();
    bool result1 = await setString('tcp_host', host);
    bool result2 = await setInt('tcp_port', port);
    return result1 && result2;
  }

  /// 加载TCP连接参数
  Map<String, dynamic> loadTcpSettings() {
    return {
      'host': getString('tcp_host') ?? '192.168.1.1',
      'port': getInt('tcp_port', 14550),
    };
  }

  /// 保存 4G 数传 IMEI 与连接模式
  Future<bool> saveDtuCloudSettings(
    String imei, {
    DtuCloudConnectMode? mode,
  }) async {
    await init();
    final okImei = await setString('dtu_cloud_imei', imei);
    if (mode == null) return okImei;
    final okMode = await setString('dtu_cloud_mode', mode.storageValue);
    return okImei && okMode;
  }

  /// 加载 4G 数传 IMEI 与连接模式
  Map<String, dynamic> loadDtuCloudSettings() {
    return {
      'imei': getString('dtu_cloud_imei') ?? '',
      'mode': DtuCloudConnectModeStorage.fromStorage(
        getString('dtu_cloud_mode'),
      ).storageValue,
    };
  }

  static const _dtuLocatorImeisKey = 'dtu_locator_imeis_v1';

  /// 保存当前活跃的仅定位 IMEI 列表（15 位）。
  Future<bool> saveDtuLocatorImeis(List<String> imeis) async {
    await init();
    final cleaned = imeis
        .map((e) => e.trim())
        .where((e) => e.length == 15)
        .toSet()
        .toList();
    return setString(_dtuLocatorImeisKey, cleaned.join(','));
  }

  /// 加载上次仅定位连接的 IMEI 列表。
  List<String> loadDtuLocatorImeis() {
    final raw = getString(_dtuLocatorImeisKey);
    if (raw == null || raw.trim().isEmpty) return const [];
    return raw
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.length == 15)
        .toList();
  }

  /// 用户在参数页手动改过、之后不许被自动流程再改写的参数名。
  ///
  /// 起因（2026-12-04 李闯现场）：客户把 `SR1_RAW_SENS` 从 50 改成 10，
  /// 点重启后仍是 50。真凶不是写入失败，而是 ArduPlane 的
  /// `persist_streamrates()` 返回 true —— 我们每 30 秒发的
  /// `REQUEST_DATA_STREAM(ALL, 50)` 会被 `set_and_save_ifchanged(50)`
  /// **存进 EEPROM**，重启也读回 50。修掉 ALL 之后，还有
  /// `_checkAndSetStreamRateParametersForUsbHighRate()` 会主动把
  /// SRx_EXTRA1 提到 50，同样会覆盖用户意图。
  ///
  /// 这里记的是「用户明确要的值」，自动流程遇到这些参数一律跳过；
  /// 用户把它改回自动推荐的数值时也会记下来（不特殊处理，语义统一）。
  static const srUserOverrideKey = 'sr_user_override_params_v1';

  /// SR 流率参数名的判定：`SR<数字>_<组名>`。
  ///
  /// 不能只判 `startsWith('SR')` —— 那样会误收 `SRV_Channels` 之类；
  /// 也不能只看 `SR1_`，因为端口号可能是两位数（SR10_）。
  static bool isSrRateParamName(String name) =>
      RegExp(r'^SR\d+_').hasMatch(name.toUpperCase());

  /// 记录用户手动设置的 SR 参数（仅参数名，值以飞控回传为准）。
  Future<bool> saveSrUserOverride(String paramName) async {
    await init();
    final upper = paramName.toUpperCase();
    if (!isSrRateParamName(upper)) return false;
    final current = loadSrUserOverrides();
    if (current.contains(upper)) return true;
    return setString(srUserOverrideKey, [...current, upper].join(','));
  }

  /// 已被用户手动改过的 SR 参数名集合（大写）。
  Set<String> loadSrUserOverrides() {
    final raw = getString(srUserOverrideKey);
    if (raw == null || raw.trim().isEmpty) return <String>{};
    return raw
        .split(',')
        .map((e) => e.trim().toUpperCase())
        .where(isSrRateParamName)
        .toSet();
  }

  static const dtuBridgeInternalPortKey = 'dtu_bridge_internal_port';
  static const dtuBridgeExternalPortKey = 'dtu_bridge_external_port';
  static const defaultDtuBridgeInternalPort = 'COM10';
  static const defaultDtuBridgeExternalPort = 'COM11';

  static const _dtuRemoteAssistPolicies = {'once', 'today', 'permanent'};

  /// 远程协助页：Tab、被控/远程方 IMEI/Session、验证码、验证码策略
  Map<String, dynamic> loadDtuRemoteAssistPrefs() {
    final policy = getString('dtu_remote_assist_host_policy') ?? 'once';
    return {
      'tabIndex': getInt('dtu_remote_assist_tab', 0).clamp(0, 1),
      'hostImei': getString('dtu_remote_assist_host_imei') ?? '',
      'hostSessionId': getString('dtu_remote_assist_host_session_id') ?? '',
      'hostPolicy':
          _dtuRemoteAssistPolicies.contains(policy) ? policy : 'once',
      'hostVerify': getString('dtu_remote_assist_host_verify') ?? '',
      'remoteImei': getString('dtu_remote_assist_remote_imei') ?? '',
      'remoteSession': getString('dtu_remote_assist_remote_session') ?? '',
      'remoteVerify': getString('dtu_remote_assist_remote_verify') ?? '',
    };
  }

  Future<bool> saveDtuRemoteAssistPrefs({
    int? tabIndex,
    String? hostImei,
    String? hostSessionId,
    String? hostPolicy,
    String? hostVerify,
    String? remoteImei,
    String? remoteSession,
    String? remoteVerify,
  }) async {
    await init();
    var ok = true;
    if (tabIndex != null) {
      ok = await setInt('dtu_remote_assist_tab', tabIndex.clamp(0, 1)) && ok;
    }
    if (hostImei != null) {
      ok = await setString('dtu_remote_assist_host_imei', hostImei) && ok;
    }
    if (hostSessionId != null) {
      ok = await setString('dtu_remote_assist_host_session_id', hostSessionId) &&
          ok;
    }
    if (hostPolicy != null &&
        _dtuRemoteAssistPolicies.contains(hostPolicy)) {
      ok =
          await setString('dtu_remote_assist_host_policy', hostPolicy) && ok;
    }
    if (hostVerify != null) {
      ok =
          await setString('dtu_remote_assist_host_verify', hostVerify) && ok;
    }
    if (remoteImei != null) {
      ok =
          await setString('dtu_remote_assist_remote_imei', remoteImei) && ok;
    }
    if (remoteSession != null) {
      ok = await setString('dtu_remote_assist_remote_session', remoteSession) &&
          ok;
    }
    if (remoteVerify != null) {
      ok = await setString('dtu_remote_assist_remote_verify', remoteVerify) &&
          ok;
    }
    return ok;
  }

  /// 保存UDP连接参数
  Future<bool> saveUdpSettings(String host, int port, bool isServerMode) async {
    await init();
    bool result1 = await setString('udp_host', host);
    bool result2 = await setInt('udp_port', port);
    bool result3 = await setBool('udp_server_mode', isServerMode);
    return result1 && result2 && result3;
  }

  /// 加载UDP连接参数
  Map<String, dynamic> loadUdpSettings() {
    return {
      'host': getString('udp_host') ?? '192.168.1.1',
      'port': getInt('udp_port', 14550),
      'isServerMode': getBool('udp_server_mode', true),
    };
  }

  static const _sitlArdupilotRootKey = 'sitl_ardupilot_root';
  static const _sitlProfileKey = 'sitl_vehicle_profile';
  static const _sitlUdpPortKey = 'sitl_udp_port';

  Future<bool> saveSitlLauncherSettings({
    String? ardupilotRoot,
    String? profile,
    int? udpPort,
  }) async {
    await init();
    var ok = true;
    if (ardupilotRoot != null) {
      ok = await setString(_sitlArdupilotRootKey, ardupilotRoot) && ok;
    }
    if (profile != null) {
      ok = await setString(_sitlProfileKey, profile) && ok;
    }
    if (udpPort != null) {
      ok = await setInt(_sitlUdpPortKey, udpPort) && ok;
    }
    return ok;
  }

  Map<String, dynamic> loadSitlLauncherSettings() {
    return {
      'ardupilotRoot': getString(_sitlArdupilotRootKey) ?? '',
      'profile': getString(_sitlProfileKey) ?? 'copterX',
      'udpPort': getInt(_sitlUdpPortKey, 14550),
    };
  }

  /// 保存USB串口设置
  Future<bool> saveUsbSettings(String deviceName, int baudrate) async {
    await init();
    bool result1 = await setString('usb_device', deviceName);
    bool result2 = await setInt('usb_baudrate', baudrate);
    return result1 && result2;
  }

  /// 加载USB串口设置
  Map<String, dynamic> loadUsbSettings() {
    return {
      'deviceName': getString('usb_device') ?? '',
      'baudrate': getInt('usb_baudrate', 57600),
    };
  }

  /// 保存连接类型
  Future<bool> saveConnectionType(int type) async {
    await init();
    return await setInt('connection_type', type);
  }

  /// 加载连接类型
  int loadConnectionType() {
    return getInt('connection_type', -1); // -1表示未设置
  }

  static const String _keyLastBluetoothDeviceId = 'last_bluetooth_device_id';
  static const String _keyLastBluetoothIsClassic = 'last_bluetooth_is_classic';
  static const String _keyLastBluetoothDisplayName =
      'last_bluetooth_display_name';

  /// 保存最近一次蓝牙连接信息（飞控重启后自动重连用）。
  Future<void> saveLastBluetoothLink({
    required String deviceId,
    required bool isClassic,
    String? displayName,
  }) async {
    await init();
    await setString(_keyLastBluetoothDeviceId, deviceId.trim());
    await setBool(_keyLastBluetoothIsClassic, isClassic);
    final name = displayName?.trim();
    if (name != null && name.isNotEmpty) {
      await setString(_keyLastBluetoothDisplayName, name);
    } else {
      await remove(_keyLastBluetoothDisplayName);
    }
  }

  /// 加载最近一次蓝牙连接信息。
  ({String deviceId, bool isClassic, String? displayName})
      loadLastBluetoothLink() {
    final deviceId = getString(_keyLastBluetoothDeviceId) ?? '';
    return (
      deviceId: deviceId,
      isClassic: getBool(_keyLastBluetoothIsClassic, false),
      displayName: getString(_keyLastBluetoothDisplayName),
    );
  }

  /// RTSP 私网 8554/8555 地址保存时是否自动连 UDP 数传（默认开启，聚合 V4 场景）
  bool getVideoRtspAutoTelemetryEnabled() {
    return getBool('video_rtsp_auto_telemetry_enabled', true);
  }

  Future<void> setVideoRtspAutoTelemetryEnabled(bool enabled) async {
    await setBool('video_rtsp_auto_telemetry_enabled', enabled);
  }

  /// QGC 式：启动时 UDP 监听 14550（与 OpenIPC 独立；未保存连接类型时生效）
  bool getAutoConnectUdpListenEnabled() {
    return getBool('auto_connect_udp_listen_enabled', false);
  }

  Future<void> setAutoConnectUdpListenEnabled(bool enabled) async {
    await setBool('auto_connect_udp_listen_enabled', enabled);
  }

  static const String keyVirtualJoystickEnabled = 'virtual_joystick_enabled';
  static const String keyVirtualJoystickKeyboardEnabled =
      'virtual_joystick_keyboard_enabled';
  static const String keyVirtualJoystickKeyboardHideUi =
      'virtual_joystick_keyboard_hide_ui';
  static const String keyPhysicalJoystickEnabled = 'physical_joystick_enabled';

  /// INAV 顶栏是否展开。窄屏（手机）默认收起，把高度让给内容区；
  /// 用户手动展开/收起后按端记忆（键后缀区分宽度形态，换端不互相干扰）。
  static const String keyInavTopBarExpanded = 'inav_topbar_expanded';

  bool getInavTopBarExpanded({double? width, bool defaultValue = true}) {
    final key = width == null
        ? keyInavTopBarExpanded
        : '${keyInavTopBarExpanded}_${width < 600 ? 'phone' : 'wide'}';
    return getBool(key, defaultValue);
  }

  Future<void> setInavTopBarExpanded(bool expanded, {double? width}) async {
    final key = width == null
        ? keyInavTopBarExpanded
        : '${keyInavTopBarExpanded}_${width < 600 ? 'phone' : 'wide'}';
    await setBool(key, expanded);
  }

  /// 虚拟摇杆是否启用（默认关闭；每次启动由 [RcInputAutoStartService] 重置为关闭）
  bool getVirtualJoystickEnabled() {
    return getBool(keyVirtualJoystickEnabled, false);
  }

  Future<void> setVirtualJoystickEnabled(bool enabled) async {
    await setBool(keyVirtualJoystickEnabled, enabled);
    RcOverlaySettingsNotifier.instance.notifyChanged();
  }

  static const String keyRcInputMode = 'rc_input_mode';
  static const String keyElrsTransmitterControlEnabled =
      'elrs_transmitter_control_enabled';

  Future<void> setRcInputMode(String mode) async {
    await setString(keyRcInputMode, mode);
    RcOverlaySettingsNotifier.instance.notifyChanged();
  }

  Future<void> setElrsTransmitterControlEnabled(bool enabled) async {
    await setBool(keyElrsTransmitterControlEnabled, enabled);
    RcOverlaySettingsNotifier.instance.notifyChanged();
  }

  /// 电脑端键盘控制时隐藏虚拟摇杆 UI（仍保留键盘输入与发送逻辑）。
  bool getVirtualJoystickKeyboardHideUi() {
    return getBool(keyVirtualJoystickKeyboardHideUi, false);
  }

  Future<void> setVirtualJoystickKeyboardHideUi(bool hide) async {
    await setBool(keyVirtualJoystickKeyboardHideUi, hide);
    RcOverlaySettingsNotifier.instance.notifyChanged();
  }

  /// 物理摇杆/手柄是否启用（默认关闭；每次启动由 [RcInputAutoStartService] 重置为关闭）
  bool getPhysicalJoystickEnabled() {
    return getBool(keyPhysicalJoystickEnabled, false);
  }

  Future<void> setPhysicalJoystickEnabled(bool enabled) async {
    await setBool(keyPhysicalJoystickEnabled, enabled);
  }

  static const String _keyPreviouslyConnectedDevices =
      'previously_connected_bluetooth_devices';

  /// 加载已连接过的设备列表（用于连接设置左侧卡片，按 id 去重后的列表）
  /// 返回 List<Map>，每项含 'name'、'id'，可能含 'linkType'（'BLE'/'Classic'）。
  /// 旧版本写入的记录没有 linkType，读取时保持兼容。
  List<Map<String, String>> loadPreviouslyConnectedDevices() {
    final json = getString(_keyPreviouslyConnectedDevices);
    if (json == null || json.isEmpty) return [];
    try {
      final list = jsonDecode(json) as List<dynamic>?;
      if (list == null) return [];
      return list
          .map((e) {
            final m = e as Map<dynamic, dynamic>;
            final linkType = (m['linkType'] ?? '').toString();
            return <String, String>{
              'name': (m['name'] ?? '').toString(),
              'id': (m['id'] ?? '').toString(),
              if (linkType.isNotEmpty) 'linkType': linkType,
            };
          })
          .where((e) => e['name']!.isNotEmpty && e['id']!.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// 将设备加入已连接过的列表并持久化（按 id 去重，新设备插入前列）。
  /// [linkType] 为 'BLE' / 'Classic'。双模飞控的 BLE 与 SPP 共用一个 MAC，
  /// 必须把链路类型一起存下来，否则重启后点卡片只能靠猜，会误走 SPP 配对。
  /// 不传时沿用该 id 已有的类型，避免旧调用点把已正确的类型抹掉。
  Future<bool> addPreviouslyConnectedDevice(
    String name,
    String id, {
    String? linkType,
  }) async {
    await init();
    final list = loadPreviouslyConnectedDevices();
    final idNorm = id.trim().toUpperCase();
    if (idNorm.isEmpty) return false;
    final existing = list
        .where((e) => (e['id'] ?? '').trim().toUpperCase() == idNorm)
        .toList();
    final requested = linkType?.trim() ?? '';
    final resolvedType = requested.isNotEmpty
        ? requested
        : (existing.isNotEmpty ? (existing.first['linkType'] ?? '') : '');
    final newItem = <String, String>{
      'name': name.trim().isEmpty ? id : name.trim(),
      'id': id,
      if (resolvedType.isNotEmpty) 'linkType': resolvedType,
    };
    final filtered = list
        .where((e) => (e['id'] ?? '').trim().toUpperCase() != idNorm)
        .toList();
    filtered.insert(0, newItem);
    final json = jsonEncode(filtered
        .map((e) => {
              'name': e['name'],
              'id': e['id'],
              if (e.containsKey('linkType')) 'linkType': e['linkType'],
            })
        .toList());
    return await setString(_keyPreviouslyConnectedDevices, json);
  }

  static const String _keyDeviceAliases = 'device_aliases';
  static const String _keyUsbPortFcNames = 'usb_port_fc_names';

  /// USB 串口（COMx）→ 飞控型号名（如 AET-H743-Basic），连接后从遥测缓存。
  Map<String, String> loadUsbPortFlightControllerNames() {
    final json = getString(_keyUsbPortFcNames);
    if (json == null || json.isEmpty) return {};
    try {
      final map = jsonDecode(json) as Map<String, dynamic>?;
      if (map == null) return {};
      return map.map(
        (k, v) => MapEntry(k.toString().toUpperCase(), (v ?? '').toString()),
      );
    } catch (_) {
      return {};
    }
  }

  String? getUsbPortFlightControllerName(String portId) {
    final key = portId.trim().toUpperCase();
    if (key.isEmpty) return null;
    final name = loadUsbPortFlightControllerNames()[key];
    if (name == null || name.trim().isEmpty) return null;
    return name.trim();
  }

  Future<bool> saveUsbPortFlightControllerName(
      String portId, String fcName) async {
    await init();
    final key = portId.trim().toUpperCase();
    final name = fcName.trim();
    if (key.isEmpty || name.isEmpty) return false;
    final map = loadUsbPortFlightControllerNames();
    if (map[key] == name) return true;
    map[key] = name;
    return await setString(_keyUsbPortFcNames, jsonEncode(map));
  }

  /// 飞控「板名前缀」缓存（与 COM 号无关）。
  ///
  /// ## 为什么需要它
  ///
  /// 原来的 `usb_port_fc_names` 按 COM 号存：同一块板从 COM22 换到 COM5，
  /// 就查不到旧名字，下拉又退回 `STMicroelectronics Virtual COM Port`
  /// 这种驱动名。用户看到的现象就是「上次还是 AET-H743，这次又变回驱动名」。
  ///
  /// Windows 给 USB CDC 的序列号在多数固件里是**固定的**（ArduPilot 用 MCU
  /// UID），所以用 `VID+PID+序列号` 做指纹比 COM 号稳。拿不到可用序列号
  /// （很多板子只报 `0X8000000` 这种占位值，多块板完全相同）时才退回按 COM 号。
  static const String _keyUsbPortFcNameBySerial = 'usb_port_fc_names_by_serial';

  Map<String, String> loadUsbFcNamesBySerial() {
    final json = getString(_keyUsbPortFcNameBySerial);
    if (json == null || json.isEmpty) return {};
    try {
      final map = jsonDecode(json) as Map<String, dynamic>?;
      if (map == null) return {};
      return map.map(
        (k, v) => MapEntry(k.toString().toUpperCase(), (v ?? '').toString()),
      );
    } catch (_) {
      return {};
    }
  }

  /// 先按硬件指纹查，再退回按 COM 号查。
  String? getUsbFlightControllerNameForDevice(Map<String, dynamic> device) {
    final fp = UsbPortPriority.deviceFingerprint(device);
    if (fp != null) {
      final bySerial = loadUsbFcNamesBySerial()[fp];
      if (bySerial != null && bySerial.trim().isNotEmpty) {
        return bySerial.trim();
      }
    }
    final portId =
        (device['name'] ?? device['deviceName'] ?? device['path'] ?? '')
            .toString();
    return getUsbPortFlightControllerName(portId);
  }

  Future<bool> saveUsbFlightControllerNameForDevice(
    Map<String, dynamic> device,
    String fcName,
  ) async {
    await init();
    final name = fcName.trim();
    if (name.isEmpty) return false;
    var ok = false;
    final fp = UsbPortPriority.deviceFingerprint(device);
    if (fp != null) {
      final map = loadUsbFcNamesBySerial();
      if (map[fp] != name) {
        map[fp] = name;
        ok = await setString(_keyUsbPortFcNameBySerial, jsonEncode(map)) || ok;
      } else {
        ok = true;
      }
    }
    final portId =
        (device['name'] ?? device['deviceName'] ?? device['path'] ?? '')
            .toString()
            .trim();
    if (portId.isNotEmpty) {
      ok = await saveUsbPortFlightControllerName(portId, name) || ok;
    }
    return ok;
  }

  /// 加载设备备注名（id -> 用户自定义备注）
  Map<String, String> loadDeviceAliases() {
    final json = getString(_keyDeviceAliases);
    if (json == null || json.isEmpty) return {};
    try {
      final map = jsonDecode(json) as Map<String, dynamic>?;
      if (map == null) return {};
      return map.map((k, v) => MapEntry(k.toUpperCase(), (v ?? '').toString()));
    } catch (_) {
      return {};
    }
  }

  /// 保存设备备注名（仅修改显示名，不改实际设备名）
  Future<bool> saveDeviceAlias(String id, String alias) async {
    await init();
    final map = loadDeviceAliases();
    final idNorm = id.trim().toUpperCase();
    if (idNorm.isEmpty) return false;
    if (alias.trim().isEmpty) {
      map.remove(idNorm);
    } else {
      map[idNorm] = alias.trim();
    }
    return await setString(_keyDeviceAliases, jsonEncode(map));
  }

  /// 从已连接过的列表中移除设备
  Future<bool> removePreviouslyConnectedDevice(String id) async {
    await init();
    final list = loadPreviouslyConnectedDevices();
    final idNorm = id.trim().toUpperCase();
    if (idNorm.isEmpty) return false;
    final filtered = list
        .where((e) => (e['id'] ?? '').trim().toUpperCase() != idNorm)
        .toList();
    if (filtered.length == list.length) return false; // 未找到
    // 删除单条时也要保留其余设备的 linkType，否则会整体降级成「无类型」。
    final json = jsonEncode(filtered
        .map((e) => {
              'name': e['name'],
              'id': e['id'],
              if (e.containsKey('linkType')) 'linkType': e['linkType'],
            })
        .toList());
    return await setString(_keyPreviouslyConnectedDevices, json);
  }

  /// 检查是否已初始化
  bool get isInitialized => _prefs != null;

  /// 获取地图源索引
  int? getMapSourceIndex() {
    final index = _prefs?.getInt('map_source_index');
    return index;
  }

  /// 保存地图源
  Future<bool> saveMapSource(int index) async {
    await init();
    return await setInt('map_source_index', index);
  }

  /// 获取地图图层类型
  int getMapLayerType() {
    return getInt('map_layer_type', 0); // 默认影像图(0)
  }

  /// 保存地图图层类型
  Future<bool> saveMapLayerType(int layerType) async {
    await init();
    return await setInt('map_layer_type', layerType);
  }

  /// 任务规划：上次使用的 HOME 点（类似 MP 的 TXT_homelat/lng/alt）
  static const String _keyMissionPlanningHomeLat = 'mission_planning_home_lat';
  static const String _keyMissionPlanningHomeLng = 'mission_planning_home_lng';
  static const String _keyMissionPlanningHomeAlt = 'mission_planning_home_alt';
  static const String _keyMissionPlanningHomeUserModified =
      'mission_planning_home_user_modified';

  /// 加载上次保存的 HOME 点，无效或未设置时返回 null
  (double? lat, double? lng, double? alt) loadMissionPlanningHome() {
    final lat = _prefs?.getDouble(_keyMissionPlanningHomeLat);
    final lng = _prefs?.getDouble(_keyMissionPlanningHomeLng);
    final alt = _prefs?.getDouble(_keyMissionPlanningHomeAlt);
    if (lat == null || lng == null) return (null, null, alt);
    if (lat.abs() > 90 || lng.abs() > 180) return (null, null, null);
    return (lat, lng, alt ?? 0.0);
  }

  /// 保存任务规划 HOME 点
  Future<bool> saveMissionPlanningHome(
      double lat, double lng, double alt) async {
    await init();
    final ok1 = await setDouble(_keyMissionPlanningHomeLat, lat);
    final ok2 = await setDouble(_keyMissionPlanningHomeLng, lng);
    final ok3 = await setDouble(_keyMissionPlanningHomeAlt, alt);
    return ok1 && ok2 && ok3;
  }

  /// 用户是否已手动修改任务规划 HOME（拖动/编辑/设为我的位置等）
  bool loadMissionPlanningHomeUserModified() =>
      getBool(_keyMissionPlanningHomeUserModified, false);

  Future<bool> saveMissionPlanningHomeUserModified(bool modified) async {
    await init();
    return setBool(_keyMissionPlanningHomeUserModified, modified);
  }

  static const String _keyMissionAltMode = 'mission_alt_mode';
  static const String _keyMissionDefaultAltM = 'mission_default_alt_m';
  static const String _keyMissionVerifyHeight = 'mission_verify_height';
  static const String _keyGuidedAltM = 'guided_alt_m';
  static const String _keyGuidedAltFrame = 'guided_alt_frame';

  int getMissionAltModeIndex() =>
      getInt(_keyMissionAltMode, 0).clamp(0, 2); // relative default

  Future<bool> saveMissionAltModeIndex(int index) async {
    await init();
    return setInt(_keyMissionAltMode, index.clamp(0, 2));
  }

  double getMissionDefaultAltM() => getDouble(_keyMissionDefaultAltM, 50.0);

  Future<bool> saveMissionDefaultAltM(double meters) async {
    await init();
    return setDouble(_keyMissionDefaultAltM, meters);
  }

  bool getMissionVerifyHeight() => getBool(_keyMissionVerifyHeight, false);

  Future<bool> saveMissionVerifyHeight(bool enabled) async {
    await init();
    return setBool(_keyMissionVerifyHeight, enabled);
  }

  double getGuidedAltM() => getDouble(_keyGuidedAltM, -1);

  Future<bool> saveGuidedAltM(double meters) async {
    await init();
    return setDouble(_keyGuidedAltM, meters);
  }

  int getGuidedAltFrameIndex() =>
      getInt(_keyGuidedAltFrame, 1).clamp(0, 2); // relative default

  Future<bool> saveGuidedAltFrameIndex(int index) async {
    await init();
    return setInt(_keyGuidedAltFrame, index.clamp(0, 2));
  }

  // 主界面布局（姿态球+底部状态栏 绑定为一个整体）
  static const String _keyMainLayoutScale = 'main_layout_scale';
  static const String _keyMainLayoutBottom = 'main_layout_bottom';
  static const String _keyMainLayoutLeft =
      'main_layout_left'; // -1 表示未设置，使用水平居中
  static const String _keyMainLayoutGeometry = 'main_layout_geometry_v1';
  static const String _keyAttitudeIndicatorStyle =
      'attitude_indicator_style'; // 0=经典默认 1=MP 2=HUD（罗盘+ALT/V.S）
  static const String _keyInterfaceOrientationMode = 'interface_orientation_mode';

  /// 加载主界面布局设置（整体：大小+位置）
  Map<String, dynamic> loadMainLayoutSettings() {
    final packed = getString(_keyMainLayoutGeometry);
    if (packed != null && packed.isNotEmpty) {
      final parts = packed.split(',');
      if (parts.length >= 3) {
        return {
          'scale': (double.tryParse(parts[0]) ?? 1.0).clamp(0.6, 2.5),
          'bottom': double.tryParse(parts[1]) ?? 8.0,
          'left': double.tryParse(parts[2]) ?? -1,
          'attitudeStyle':
              getInt(_keyAttitudeIndicatorStyle, 2).clamp(0, 2),
        };
      }
    }
    return {
      'scale': getDouble(_keyMainLayoutScale, 1.0).clamp(0.6, 2.5),
      'bottom': getDouble(_keyMainLayoutBottom, 8.0),
      'left': getDouble(_keyMainLayoutLeft, -1), // -1 表示水平居中
      'attitudeStyle':
          getInt(_keyAttitudeIndicatorStyle, 2).clamp(0, 2), // 0=经典 1=MP 2=HUD
    };
  }

  /// 保存主界面布局设置
  Future<bool> saveMainLayoutSettings({
    double? scale,
    double? bottom,
    double? left,
    int? attitudeStyle,
  }) async {
    await init();
    bool ok = true;
    if (scale != null) ok = ok && await setDouble(_keyMainLayoutScale, scale);
    if (bottom != null)
      ok = ok && await setDouble(_keyMainLayoutBottom, bottom);
    if (left != null) ok = ok && await setDouble(_keyMainLayoutLeft, left);
    if (attitudeStyle != null)
      ok = ok && await setInt(_keyAttitudeIndicatorStyle, attitudeStyle);
    return ok;
  }

  /// 主界面 MP 块布局：单键写入，避免 Windows 上多次 setDouble 刷盘卡住 UI。
  Future<void> saveMainLayoutGeometry({
    required double scale,
    required double bottom,
    required double left,
  }) async {
    await init();
    await setString(
      _keyMainLayoutGeometry,
      '${scale.clamp(0.6, 2.5)},$bottom,$left',
    );
  }

  /// 界面方向模式：0=自动旋转，1=仅竖屏，2=仅横屏
  int getInterfaceOrientationMode() {
    return getInt(_keyInterfaceOrientationMode, 0);
  }

  Future<bool> setInterfaceOrientationMode(int mode) async {
    return setInt(_keyInterfaceOrientationMode, mode.clamp(0, 2));
  }

  static const String _keyMissionTargetSystemIdOverride =
      'mission_target_system_id_override';
  static const String _keyMissionTargetComponentIdOverride =
      'mission_target_component_id_override';

  /// 获取任务目标 ID 手动覆盖（0 表示自动从遥测获取，用于 MLRS 等需指定 57/1 的场景）
  (int systemId, int componentId) getMissionTargetOverrides() {
    return (
      getInt(_keyMissionTargetSystemIdOverride, 0),
      getInt(_keyMissionTargetComponentIdOverride, 0),
    );
  }

  /// 保存任务目标 ID 手动覆盖（0 = 自动）
  Future<bool> setMissionTargetOverrides(int systemId, int componentId) async {
    await init();
    final ok1 =
        await setInt(_keyMissionTargetSystemIdOverride, systemId.clamp(0, 255));
    final ok2 = await setInt(
        _keyMissionTargetComponentIdOverride, componentId.clamp(0, 255));
    return ok1 && ok2;
  }

  static const String _keyDisplayVehicleConnectionId =
      'display_vehicle_connection_id';

  /// 主界面当前显示载具的连接 ID（空 = 主连接）。
  String? getDisplayVehicleConnectionId() {
    final id = getString(_keyDisplayVehicleConnectionId);
    if (id == null || id.isEmpty) return null;
    return id;
  }

  Future<bool> setDisplayVehicleConnectionId(String? connectionId) async {
    await init();
    return setString(_keyDisplayVehicleConnectionId, connectionId ?? '');
  }

  /// 获取地图缓存是否启用（默认开启）。
  /// 用户曾显式关闭则保留关闭；从未设置过的新用户默认开启，保证离线能力随手可用。
  bool isMapCacheEnabled() {
    return getBool('map_cache_enabled', true);
  }

  /// 保存地图缓存是否启用
  Future<bool> setMapCacheEnabled(bool enabled) async {
    await init();
    return await setBool('map_cache_enabled', enabled);
  }

  static const String _keyMapOfflineMode = 'map_offline_mode';

  /// 获取地图离线工作模式（默认 auto 智能模式）
  MapOfflineMode getMapOfflineMode() {
    return MapOfflineModeStorage.fromStorage(getString(_keyMapOfflineMode));
  }

  /// 保存地图离线工作模式
  Future<bool> setMapOfflineMode(MapOfflineMode mode) async {
    await init();
    return await setString(_keyMapOfflineMode, mode.storageValue);
  }

  /// 主地图是否叠加“已下载区域覆盖”图层（默认关闭）
  bool getMapOfflineCoverageOverlayEnabled() {
    return getBool('map_offline_coverage_overlay', false);
  }

  Future<bool> setMapOfflineCoverageOverlayEnabled(bool enabled) async {
    await init();
    return await setBool('map_offline_coverage_overlay', enabled);
  }

  /// 获取视频后端类型：gstreamer | exoplayer | vlc | ios_native | auto（遗留）
  /// 未设置时由 [VideoBackendTypeExtension.fromStorage] 按平台默认为 gstreamer（iOS 为 ios_native）
  String? getVideoBackend() {
    return getString('video_backend');
  }

  /// 设置视频后端类型
  Future<bool> setVideoBackend(String backend) async {
    return await setString('video_backend', backend);
  }

  /// 获取视频源类型
  String? getVideoSourceType() {
    return getString('video_source_type');
  }

  /// 保存视频源类型
  Future<bool> setVideoSourceType(String type) async {
    return await setString('video_source_type', type);
  }

  String? getUvcDeviceId() {
    return getString('video_uvc_device_id');
  }

  Future<bool> setUvcDeviceId(String? deviceId) async {
    if (deviceId == null || deviceId.trim().isEmpty) {
      await _prefs?.remove('video_uvc_device_id');
      await _prefs?.remove('video_uvc_playback_id');
      await _prefs?.remove('video_uvc_playback_candidates');
      return true;
    }
    return await setString('video_uvc_device_id', deviceId.trim());
  }

  String? getUvcPlaybackDeviceId() {
    return getString('video_uvc_playback_id');
  }

  Future<bool> setUvcPlaybackDeviceId(String? deviceId) async {
    if (deviceId == null || deviceId.trim().isEmpty) {
      await _prefs?.remove('video_uvc_playback_id');
      return true;
    }
    return await setString('video_uvc_playback_id', deviceId.trim());
  }

  List<String> getUvcPlaybackCandidates() {
    final raw = getString('video_uvc_playback_candidates');
    if (raw == null || raw.trim().isEmpty) return const [];
    return raw
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  Future<bool> setUvcPlaybackCandidates(List<String> candidates) async {
    final cleaned = candidates.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (cleaned.isEmpty) {
      await _prefs?.remove('video_uvc_playback_candidates');
      return true;
    }
    return await setString('video_uvc_playback_candidates', cleaned.join(','));
  }

  /// 获取RTSP地址
  String? getVideoRtspUrl() {
    return getString('video_rtsp_url');
  }

  /// 获取 RTSP 初始化超时（秒），默认 8 秒，与 QGC rtspTimeout 一致
  int getVideoRtspTimeout() {
    final v = getInt('video_rtsp_timeout', 8);
    return v.clamp(3, 60);
  }

  /// 设置 RTSP 初始化超时（秒）
  Future<bool> setVideoRtspTimeout(int seconds) async {
    return await setInt('video_rtsp_timeout', seconds.clamp(3, 60));
  }

  /// Android 纯 RTSP 是否强制走 GStreamer（默认 false：与 QGC 一致，auto/默认已为 GStreamer）
  bool getAndroidRtspForceGstreamer() {
    return getBool('android_rtsp_force_gstreamer', false);
  }

  Future<bool> setAndroidRtspForceGstreamer(bool force) async {
    return await setBool('android_rtsp_force_gstreamer', force);
  }

  /// 是否强制 RTSP over TCP（默认 false，使用默认协商；若 UDP 不可用可开启）
  bool getVideoRtspForceTcp() {
    return getBool('video_rtsp_force_tcp', false);
  }

  /// 设置是否强制 RTSP over TCP
  Future<bool> setVideoRtspForceTcp(bool force) async {
    return await setBool('video_rtsp_force_tcp', force);
  }

  /// 是否启用低延迟模式（默认 true，对齐 QGC lowLatencyMode 效果）
  bool getVideoRtspLowLatency() {
    return getBool('video_rtsp_low_latency', true);
  }

  /// 设置是否启用低延迟模式
  Future<bool> setVideoRtspLowLatency(bool enabled) async {
    return await setBool('video_rtsp_low_latency', enabled);
  }

  /// RTSP 断流/无帧时自动重连（默认开启，行为对齐 QGC VideoManager）
  bool getVideoAutoReconnect() {
    return getBool('video_auto_reconnect', true);
  }

  Future<bool> setVideoAutoReconnect(bool enabled) async {
    return await setBool('video_auto_reconnect', enabled);
  }

  /// 用户自定义视频录制保存目录；未设置时使用默认 Documents/AGC_Videos
  String? getVideoRecordingSaveDir() {
    return getString('video_recording_save_dir');
  }

  Future<bool> setVideoRecordingSaveDir(String? dirPath) async {
    await init();
    if (dirPath == null || dirPath.trim().isEmpty) {
      await _prefs?.remove('video_recording_save_dir');
      return true;
    }
    return await setString('video_recording_save_dir', dirPath.trim());
  }

  /// USB 飞控自动连接（QGC 式，默认开启）
  bool getUsbAutoConnectEnabled() {
    return getBool('usb_auto_connect', true);
  }

  Future<bool> setUsbAutoConnectEnabled(bool enabled) async {
    await init();
    return await setBool('usb_auto_connect', enabled);
  }

  /// USB SiK 数传自动连接（默认开启）
  bool getUsbAutoConnectSikRadioEnabled() {
    return getBool('usb_auto_connect_sik_radio', true);
  }

  Future<bool> setUsbAutoConnectSikRadioEnabled(bool enabled) async {
    await init();
    return await setBool('usb_auto_connect_sik_radio', enabled);
  }

  /// 获取OpenIpc设置
  Map<String, dynamic> getOpenIpcSettings() {
    return {
      'channel': getInt('video_openipc_channel', 36),
      'bandwidth': getString('video_openipc_bandwidth') ?? '20Mhz',
      'codec': getString('video_openipc_codec') ?? 'h265', // 默认h265
    };
  }

  /// 获取OpenIpc编解码器
  String getOpenIpcCodec() {
    return getString('video_openipc_codec') ?? 'h265'; // 默认h265
  }

  /// 设置OpenIpc编解码器
  Future<void> setOpenIpcCodec(String codec) async {
    await setString('video_openipc_codec', codec);
  }

  /// 获取OpenIpc MAVLink数据开关状态
  bool getOpenIpcMavlinkEnabled() {
    return getBool('video_openipc_mavlink_enabled', false); // 默认关闭
  }

  /// 设置OpenIpc MAVLink数据开关状态
  Future<void> setOpenIpcMavlinkEnabled(bool enabled) async {
    await setBool('video_openipc_mavlink_enabled', enabled);
  }

  /// MAVLink 自动视频流（VIDEO_STREAM_INFORMATION 写 URL），默认开启（对齐 QGC）。
  bool getMavlinkAutostreamEnabled() {
    return getBool('video_mavlink_autostream_enabled', true);
  }

  Future<void> setMavlinkAutostreamEnabled(bool enabled) async {
    await init();
    await setBool('video_mavlink_autostream_enabled', enabled);
  }

  /// 收到 MAVLink 相机 URL 后是否自动开启视频窗口。
  bool getMavlinkAutostreamAutoEnableVideo() {
    return getBool('video_mavlink_autostream_auto_enable', true);
  }

  Future<void> setMavlinkAutostreamAutoEnableVideo(bool enabled) async {
    await init();
    await setBool('video_mavlink_autostream_auto_enable', enabled);
  }

  /// 获取视频是否启用（运行时内存，与 [loadVideoEnabledFromStorage] 同步）
  bool isVideoEnabled() {
    return _runtimeVideoEnabled;
  }

  /// 从持久化存储恢复视频开关（App 启动或进入地面站时调用）
  Future<void> loadVideoEnabledFromStorage() async {
    await init();
    _runtimeVideoEnabled = _prefs?.getBool('video_enabled') ?? false;
  }

  /// 设置视频是否启用（持久化，供 Android 端与下次进入地面站读取）
  Future<void> setVideoEnabled(bool enabled) async {
    await init();
    _runtimeVideoEnabled = enabled;
    await _prefs?.setBool('video_enabled', enabled);
  }

  /// 重置视频开关为默认值（false）
  Future<void> resetVideoEnabled() async {
    _runtimeVideoEnabled = false;
    await init();
    await _prefs?.remove('video_enabled');
  }

  static const String _keyVideoWindowGeometry = 'video_window_geometry_v1';

  /// 视频小窗几何（逻辑像素，锚点为左下角）
  Future<void> setVideoWindowGeometry({
    required double width,
    required double height,
    required double left,
    required double bottom,
  }) async {
    await init();
    await setString(
      _keyVideoWindowGeometry,
      '$width,$height,$left,$bottom',
    );
  }

  ({double width, double height, double left, double bottom})?
      getVideoWindowGeometry() {
    final packed = getString(_keyVideoWindowGeometry);
    if (packed != null && packed.isNotEmpty) {
      final parts = packed.split(',');
      if (parts.length >= 4) {
        final w = double.tryParse(parts[0]) ?? 0;
        final h = double.tryParse(parts[1]) ?? 0;
        if (w > 0 && h > 0) {
          return (
            width: w,
            height: h,
            left: double.tryParse(parts[2]) ?? 0,
            bottom: double.tryParse(parts[3]) ?? 0,
          );
        }
      }
    }
    final w = getDouble('video_window_width', 0);
    final h = getDouble('video_window_height', 0);
    if (w <= 0 || h <= 0) return null;
    return (
      width: w,
      height: h,
      left: getDouble('video_window_left', 0),
      bottom: getDouble('video_window_bottom', 0),
    );
  }

  /// 是否强制禁用 Impeller（改用 Skia 渲染）。
  /// 原生 `getFlutterShellArgs()` 在启动时读取此持久化标志（键 flutter.force_disable_impeller）；
  /// 用于在个别机型上排查/规避 Impeller 首帧卡顿。修改后需重启 App 生效。
  bool getForceDisableImpeller() => getBool('force_disable_impeller', false);

  /// 设置是否强制禁用 Impeller（重启后生效，仅 Android 启动参数读取）。
  Future<void> setForceDisableImpeller(bool value) async {
    await setBool('force_disable_impeller', value);
  }

  /// 保存当前任务（用于在航点列表中显示）
  Future<bool> saveCurrentMission(Mission mission) async {
    await init();
    final jsonString = jsonEncode(mission.toJson());
    return await setString('current_mission', jsonString);
  }

  /// 保存当前任务（调用方已得到 JSON 字符串时使用，便于在后台 isolate 中 [jsonEncode]）。
  Future<bool> saveCurrentMissionJson(String jsonString) async {
    await init();
    return await setString('current_mission', jsonString);
  }

  /// 加载当前任务（用于在航点列表中显示）
  Mission? loadCurrentMission() {
    final jsonString = getString('current_mission');
    if (jsonString == null) {
      return null;
    }
    try {
      final json = jsonDecode(jsonString) as Map<String, dynamic>;
      return Mission.fromJson(json);
    } catch (e) {
      return null;
    }
  }

  static const String _keyGeofencePlan = 'mission_planning_geofence';

  Future<bool> saveGeofencePlan(GeofencePlan plan) async {
    await init();
    return setString(_keyGeofencePlan, jsonEncode(plan.toJson()));
  }

  GeofencePlan? loadGeofencePlan() {
    final jsonString = getString(_keyGeofencePlan);
    if (jsonString == null) return null;
    try {
      return GeofencePlan.fromJson(jsonDecode(jsonString) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<bool> clearGeofencePlan() async {
    await init();
    return remove(_keyGeofencePlan);
  }

  /// 保存自定义OSD预设列表
  Future<bool> saveCustomOsdPresets(List<Map<String, dynamic>> presets) async {
    await init();
    final jsonString = jsonEncode(presets);
    return await setString('osd_custom_presets', jsonString);
  }

  /// 加载自定义OSD预设列表
  List<Map<String, dynamic>> loadCustomOsdPresets() {
    final jsonString = getString('osd_custom_presets');
    if (jsonString == null) {
      return [];
    }
    try {
      final json = jsonDecode(jsonString) as List<dynamic>;
      return json.cast<Map<String, dynamic>>();
    } catch (e) {
      return [];
    }
  }

  /// 删除自定义OSD预设
  Future<bool> deleteCustomOsdPreset(String presetId) async {
    final presets = loadCustomOsdPresets();
    presets.removeWhere((preset) => preset['id'] == presetId);
    return await saveCustomOsdPresets(presets);
  }

  // --- 登录相关（对接后端 API）---
  String? getToken() => getString(AppConfig.keyToken);
  Future<bool> setToken(String value) => setString(AppConfig.keyToken, value);
  String? getRefreshToken() => getString(AppConfig.keyRefreshToken);
  Future<bool> setRefreshToken(String value) =>
      setString(AppConfig.keyRefreshToken, value);
  int getTokenExpiry() => getInt(AppConfig.keyTokenExpiry, 0);
  Future<bool> setTokenExpiry(int timestampMs) =>
      setInt(AppConfig.keyTokenExpiry, timestampMs);
  Map<String, dynamic>? getUserInfo() {
    final raw = getString(AppConfig.keyUserInfo);
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<bool> setUserInfo(Map<String, dynamic> info) =>
      setString(AppConfig.keyUserInfo, jsonEncode(info));

  /// 未登录时使用腾讯元气 `visitor_biz_id`：持久化、与账号无关（[clearAuth] 不删除此键）。
  Future<String> getOrCreateYuanqiAnonymousVisitorBizId() async {
    await init();
    final existing = getString(AppConfig.keyYuanqiAnonymousVisitorBizId);
    if (existing != null &&
        existing.isNotEmpty &&
        existing.length >= 2 &&
        existing.length <= 64) {
      return existing;
    }
    final created = generateYuanqiStyleId();
    await setString(AppConfig.keyYuanqiAnonymousVisitorBizId, created);
    return created;
  }

  Future<void> clearAuth() async {
    await init();
    await remove(AppConfig.keyToken);
    await remove(AppConfig.keyRefreshToken);
    await remove(AppConfig.keyUserInfo);
    await remove(AppConfig.keyTokenExpiry);
  }

  // --- UOM 报送配置 ---
  static const String _keyUomConfig = 'uom_config_v1';
  static const String _keyUomTestcase = 'uom_test_profile_v1';

  UomConfig loadUomConfig() {
    final raw = getString(_keyUomConfig);
    if (raw == null || raw.isEmpty) {
      return UomConfig.defaultValue();
    }
    try {
      return UomConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return UomConfig.defaultValue();
    }
  }

  Future<bool> saveUomConfig(UomConfig config) async {
    return setString(_keyUomConfig, jsonEncode(config.toJson()));
  }

  UomTestcaseProfile loadUomTestcaseProfile() {
    final raw = getString(_keyUomTestcase);
    if (raw == null || raw.isEmpty) {
      return UomTestcaseProfile.defaultValue();
    }
    try {
      return UomTestcaseProfile.fromJson(
          jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return UomTestcaseProfile.defaultValue();
    }
  }

  Future<bool> saveUomTestcaseProfile(UomTestcaseProfile profile) {
    return setString(_keyUomTestcase, jsonEncode(profile.toJson()));
  }
}
