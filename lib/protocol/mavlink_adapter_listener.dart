import 'package:flutter/foundation.dart';
import 'dart:async';
import 'dart:typed_data';
import '../firmware/firmware_plugin_registry.dart';
import '../models/telemetry_data.dart';
import '../services/mavlink_network.dart';
import 'mavlink_data_decoder.dart' hide TelemetryData;
import 'mavlink_envelope.dart';
import 'dart:math' as math;

/// MAVLink适配器监听器
/// 将DataDecoderListener的回调转换为TelemetryData更新和自定义回调
class MavlinkAdapterListener implements DataDecoderListener {
  final TelemetryData telemetryData;
  TelemetryData? targetTelemetryData; // 目标TelemetryData（用于直接更新，避免数据复制）
  MAVLinkDataDecoder? dataDecoderRef;

  /// 带完整 source/link 身份的消息总线。允许参数、任务、围栏等多个消费者并存，
  /// 不再通过单值回调互相覆盖。
  final StreamController<MavlinkEnvelope<Object>> _envelopes =
      StreamController<MavlinkEnvelope<Object>>.broadcast(sync: true);
  Stream<MavlinkEnvelope<Object>> get envelopes => _envelopes.stream;
  MavlinkEnvelope<Object>? _currentEnvelope;
  MavlinkEnvelope<Object>? get currentEnvelope => _currentEnvelope;

  void dispatchEnvelope(MavlinkEnvelope<Object> envelope) {
    _currentEnvelope = envelope;
    _envelopes.add(envelope);
  }

  // 回调函数
  Function(int count, int index)? onParameterReceived;
  Function(String paramId, double paramValue, int paramType)?
      onParameterValueReceived;
  Function(int systemId, int componentId, int severity, String text, int id,
      int chunkSeq)? onStatustext;
  Function(int command, int result, int resultParam1, int resultParam2)?
      onCommandAckReceived; // 命令确认回调
  void Function(
    MavlinkEnvelope<Object> envelope,
    int command,
    int result,
    int progress,
    int resultParam2,
  )? onCommandAckEnvelope;
  Function(bool isCritical)? onDataUpdated; // 数据更新回调，传递isCritical标志
  Function(bool armed, FlyMode? firstFlightMode)?
      onFlyModeChanged; // 飞行模式变化回调（用于语音播报）
  Function(Uint8List payload)? onFileTransferProtocolReceived; // FTP响应回调
  Function()? onAttitudeMessageReceived; // ATTITUDE消息接收回调（用于频率统计）
  Function()?
      onRcChannelsMessageReceived; // RC_CHANNELS/RC_CHANNELS_RAW消息接收回调（用于丢控判定）
  DateTime? _lastParamUiNotifyAt;
  static const Duration _paramUiNotifyThrottle = Duration(milliseconds: 300);
  bool _dataUpdateMicrotaskScheduled = false;
  bool _pendingDataUpdateCritical = false;

  // 任务相关回调（使用不同的名称避免与方法冲突）
  Function(int seq, int missionType)? onMissionRequestIntCallback;
  Function(List<int> rawData)? onMissionItemtIntCallback;
  Function(List<int> rawData)? onMissionAcceptedCallback;
  Function(int count, int missionType)? onMissionCountCallback;
  final List<void Function(MavlinkEnvelope<Object>, int seq, int missionType)>
      _missionRequestListeners = [];
  final List<void Function(MavlinkEnvelope<Object>, List<int> rawData)>
      _missionItemListeners = [];
  final List<void Function(MavlinkEnvelope<Object>, List<int> rawData)>
      _missionAckListeners = [];
  final List<void Function(MavlinkEnvelope<Object>, int count, int missionType)>
      _missionCountListeners = [];

  void addMissionRequestListener(
    void Function(MavlinkEnvelope<Object>, int, int) listener,
  ) =>
      _missionRequestListeners.add(listener);
  void addMissionItemListener(
    void Function(MavlinkEnvelope<Object>, List<int>) listener,
  ) =>
      _missionItemListeners.add(listener);
  void addMissionAckListener(
    void Function(MavlinkEnvelope<Object>, List<int>) listener,
  ) =>
      _missionAckListeners.add(listener);
  void addMissionCountListener(
    void Function(MavlinkEnvelope<Object>, int, int) listener,
  ) =>
      _missionCountListeners.add(listener);

  /// Normalize MAVLink 1 MISSION_ITEM payloads to the 37-byte layout consumed
  /// by MissionService for MISSION_ITEM_INT.
  static List<int>? normalizeLegacyMissionItemPayload(List<int> rawData) {
    if (rawData.length < 37) return null;
    final source = ByteData.sublistView(Uint8List.fromList(rawData));
    final normalized = ByteData(37);
    normalized.setUint16(0, source.getUint16(28, Endian.little), Endian.little);
    normalized.setUint8(2, source.getUint8(34));
    normalized.setUint16(3, source.getUint16(30, Endian.little), Endian.little);
    normalized.setUint8(5, source.getUint8(35));
    normalized.setUint8(6, source.getUint8(36));
    normalized.setFloat32(7, source.getFloat32(0, Endian.little), Endian.little);
    normalized.setFloat32(11, source.getFloat32(4, Endian.little), Endian.little);
    normalized.setFloat32(15, source.getFloat32(8, Endian.little), Endian.little);
    normalized.setFloat32(19, source.getFloat32(12, Endian.little), Endian.little);
    normalized.setInt32(23,
        (source.getFloat32(16, Endian.little) * 1e7).round(), Endian.little);
    normalized.setInt32(27,
        (source.getFloat32(20, Endian.little) * 1e7).round(), Endian.little);
    normalized.setFloat32(31, source.getFloat32(24, Endian.little), Endian.little);
    normalized.setUint8(35, rawData.length > 37 ? source.getUint8(37) : 0);
    return normalized.buffer.asUint8List().toList();
  }

  /// MAVLink Terrain Protocol
  void Function(int systemId, int componentId, List<int> rawData)?
      onTerrainRequestCallback;
  void Function(int systemId, int componentId, List<int> rawData)?
      onTerrainReportCallback;

  // HOME_POSITION回调
  Function(double latitude, double longitude, double altitude)?
      onHomePositionCallback;

  /// 与 [onHomePositionCallback] 并行调用，不因任务规划页覆盖后者而丢失；用于缓存遥测 HOME（下载回退等）。
  void Function(double latitude, double longitude, double altitude)?
      onHomePositionMirror;

  /// AUTOPILOT_VERSION 解析结果回调（main, sub, rev, type, uid），供 TelemetryProvider 写回 TelemetryData
  void Function(int main, int sub, int rev, int type, int uid)?
      onAutopilotVersionParsed;

  /// ArduPilot 六面校准：飞控发来的 MAV_CMD_ACCELCAL_VEHICLE_POS(42429)
  void Function(int vehiclePos)? onAccelCalVehiclePosReceived;

  /// 参数导入/重启期间为 true 时，在更新 baseMode 前强制清除 armed 位，避免误显示「已解锁」
  bool Function()? isSuppressLockStateUpdate;

  /// 阶段二：每次收到 HEARTBEAT（已过滤 GCS/compid0）时回调 (systemId, componentId)，供连接后窗口统计
  void Function(int systemId, int componentId)? onHeartbeatSeen;

  /// 阶段三：已见 (sysid, compid) 集合（仅由 HEARTBEAT 登记，过滤 GCS 190、compid 0 在 parser 侧完成）
  final Set<String> _knownDeviceIdKeys = {};
  static String _deviceKey(int sysid, int compid) => '${sysid}_$compid';

  MavlinkAdapterListener(
      this.telemetryData, MAVLinkDataDecoder initialDecoder) {
    // 初始化时设置dataDecoderRef
    dataDecoderRef = initialDecoder;
  }

  /// 获取当前使用的TelemetryData（优先使用targetTelemetryData）
  TelemetryData get _currentTelemetryData =>
      targetTelemetryData ?? telemetryData;

  /// 参数导入期间 suppress 时强制清除 armed 位，从数据源层面避免误显示「已解锁」
  int _effectiveBaseMode(int rawBaseMode) {
    if (isSuppressLockStateUpdate != null &&
        isSuppressLockStateUpdate!() &&
        (rawBaseMode & 0x80) != 0) {
      return rawBaseMode & ~0x80;
    }
    return rawBaseMode;
  }

  /// 清除当前 TelemetryData 的 armed 位。参数导入期间 suppress 开始时调用，确保 parser 侧数据与 UI 一致。
  void clearArmedStateForSuppress() {
    _currentTelemetryData.baseMode = _currentTelemetryData.baseMode & ~0x80;
  }

  /// 仅同步 HEARTBEAT 中的 systemId/componentId 到 TelemetryData（用于任务上传/下载的目标）。
  /// 粘性逻辑：
  /// 1) 已识别非 1 的 systemId 时，不再用后续 HEARTBEAT 的 1 覆盖（MLRS 等）；
  /// 2) 已锁定 AUTOPILOT1 目标后，不再被同链路其他 SYSID 的飞控心跳改写。
  /// 用户/选主窗口切换请走 [setSystemTargetFromSelection]。
  void syncHeartbeatSystemTarget(int systemId, int componentId) {
    final cur = _currentTelemetryData;
    const int mavCompIdAutopilot1 = 1;
    if (cur.systemId > 0 &&
        cur.componentId == mavCompIdAutopilot1 &&
        componentId == mavCompIdAutopilot1 &&
        systemId != cur.systemId) {
      return;
    }
    if (systemId > 0 && !(systemId == 1 && cur.systemId > 1)) {
      cur.systemId = systemId;
    }
    if (componentId > 0 && !(componentId == 1 && cur.componentId > 1)) {
      cur.componentId = componentId;
    }
  }

  /// 阶段二：连接后窗口选主设备时，将统计结果写入当前目标（无条件覆盖，无粘性）
  void setSystemTargetFromSelection(int systemId, int componentId) {
    if (systemId <= 0 || componentId <= 0) return;
    final cur = _currentTelemetryData;
    cur.systemId = systemId;
    cur.componentId = componentId;
  }

  /// 阶段三：HEARTBEAT 时登记 (sysid, compid)，供 knownDeviceIds 使用
  void registerDeviceSeen(int systemId, int componentId) {
    if (systemId <= 0 && componentId <= 0) return;
    _knownDeviceIdKeys.add(_deviceKey(systemId, componentId));
  }

  /// 阶段三：已见设备列表（仅 HEARTBEAT 登记），用于设备下拉等 UI
  List<(int sysid, int compid)> get knownDeviceIds {
    return _knownDeviceIdKeys
        .map((key) {
          final parts = key.split('_');
          if (parts.length != 2) return (0, 0);
          final sys = int.tryParse(parts[0]) ?? 0;
          final comp = int.tryParse(parts[1]) ?? 0;
          return (sys, comp);
        })
        .where((e) => e.$1 > 0 || e.$2 > 0)
        .toList();
  }

  /// 阶段三：断开或重置时清空已见列表（可选，连接建立后可重新积累）
  void clearKnownDeviceIds() {
    _knownDeviceIdKeys.clear();
  }

  /// GPS_RTK / GPS2_RTK 上行摘要（与 RTK 注入无关）。
  void applyGpsRtkSummary({
    required bool isGps2,
    required int nsats,
    required int health,
    required int accuracyMm,
  }) {
    final d = _currentTelemetryData;
    final now = DateTime.now();
    if (isGps2) {
      d.rtkGps2Nsats = nsats;
      d.rtkGps2Health = health;
      d.rtkGps2AccuracyMm = accuracyMm;
      d.rtkGps2LastUpdate = now;
    } else {
      d.rtkGps1Nsats = nsats;
      d.rtkGps1Health = health;
      d.rtkGps1AccuracyMm = accuracyMm;
      d.rtkGps1LastUpdate = now;
    }
    _notifyDataUpdated(isCritical: false);
  }

  @override
  void onConnectionFailed() {
    // 连接失败处理
  }

  @override
  void onConnected() {
    // Connection successful处理
  }

  @override
  void onDisconnected() {
    // 断开连接处理
  }

  @override
  void onFuelData(int fuel) {
    // 注意：在SYS_STATUS消息中，FUEL字段实际上是batteryRemaining（电池剩余百分比）
    // 参考：MAVLink协议，SYS_STATUS消息的battery_remaining字段在偏移30处（uint8_t）
    // 修复：只有当新值大于0时才更新，避免用0覆盖有效值（解决电量在0%和实际值之间跳动的问题）
    if (fuel > 0 || _currentTelemetryData.batteryRemaining == 0) {
      // 如果新值大于0，或者当前值为0（初始化），则更新
      _currentTelemetryData.batteryRemaining =
          fuel.clamp(0, 100); // 确保在0-100范围内
      // debugPrint('🔋 [电池] batteryRemaining更新: $fuel%'); // 已关闭：频繁日志
      _notifyDataUpdated(isCritical: false); // 电池剩余百分比使用节流机制
    } else {
      // 如果新值为0但当前值不为0，说明可能是无效数据，不更新
      debugPrint(
          '🔋 [电池] 忽略无效的batteryRemaining值: $fuel% (当前值: ${_currentTelemetryData.batteryRemaining}%)');
    }
  }

  @override
  void onGPSData(double latitude, double longitude) {
    // 小于 1 不算有效值：纬/经度绝对值至少有一个 >= 1 才视为有效
    final bool isNewValid = latitude.abs() >= 1.0 || longitude.abs() >= 1.0;
    final bool hasValidCurrent = _currentTelemetryData.latitude.abs() >= 1.0 ||
        _currentTelemetryData.longitude.abs() >= 1.0;
    if (!isNewValid && hasValidCurrent) {
      return; // 新值无效且当前有效，不覆盖
    }
    if (latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      return; // 超出合法范围不更新
    }
    _currentTelemetryData.latitude = latitude;
    _currentTelemetryData.longitude = longitude;
    _notifyDataUpdated(
        isCritical: true); // GPS数据是关键数据，立即更新UI（参考aet-groundstation）
  }

  /// 最小有效电压（mV），低于此值且当前已有有效电压时视为无效更新，不覆盖（避免电压在实际值与0之间闪烁）
  static const int _minValidVoltageMv = 3000;

  @override
  void onVBATData(double voltage) {
    final newVoltageBattery = (voltage * 1000).toInt(); // 转换为mV
    // MAVLink SYS_STATUS uses UINT16_MAX to mean battery voltage unknown.
    if (newVoltageBattery >= 0xFFFF) {
      return;
    }
    // 修复电压闪烁：当新值为 0 或过低且当前已有有效电压时，不覆盖，避免部分设备间歇上报 0 导致界面闪烁
    if (newVoltageBattery < _minValidVoltageMv &&
        _currentTelemetryData.voltageBattery > _minValidVoltageMv) {
      return;
    }
    // 修复：即使值相同也要更新，确保UI能正常显示（特别是首次连接时）
    // debugPrint('🔋 [电池电压] onVBATData被调用: voltage=${voltage}V, newVoltageBattery=${newVoltageBattery}mV, 当前值=${_currentTelemetryData.voltageBattery}mV'); // 已关闭：频繁日志
    _currentTelemetryData.voltageBattery = newVoltageBattery;
    _notifyDataUpdated(isCritical: true); // 电池电压数据标记为关键数据，立即更新UI（修复电压不刷新问题）
  }

  @override
  void onCurrentData(double current) {
    // 修复电流数据更新：确保正确转换为cA（百分之一安培）
    // 修复：过滤负值，电池电流应该是正值（放电）或0（无电流）
    if (current < 0) {
      debugPrint('⚠️ [电池电流] 忽略负值: ${current}A');
      return; // 忽略负值
    }

    final newCurrentBattery = (current * 100).toInt(); // 转换为cA
    // 修复：即使值相同也要更新，确保UI能正常显示（特别是首次连接时）
    // debugPrint('⚡ [电池电流] onCurrentData被调用: current=${current}A, newCurrentBattery=${newCurrentBattery}cA, 当前值=${_currentTelemetryData.currentBattery}cA'); // 已关闭：频繁日志
    _currentTelemetryData.currentBattery = newCurrentBattery;
    _notifyDataUpdated(
        isCritical: false); // 电流数据使用节流机制（参考aet-groundstation，不立即更新UI）
  }

  @override
  void onHeadingData(double heading) {
    // heading（单位：度）用于罗盘显示。不要在此处更新 yaw（姿态），避免多数据源互相覆盖造成跳动。
    if (heading.isNaN || heading.isInfinite) {
      return;
    }
    final oldHeading = _currentTelemetryData.heading;
    // 归一化到 [0, 360)
    double normalized = heading % 360.0;
    if (normalized < 0) normalized += 360.0;
    final newHeading = (normalized * 100).round(); // cdeg
    _currentTelemetryData.heading = newHeading;
    // 低噪声告警：0 覆盖非 0（节流），用于定位“罗盘0↔实际值跳动”
    if (newHeading == 0 && oldHeading != 0) {
      final now = DateTime.now();
      if (_lastHeadingZeroWarnTime == null ||
          now.difference(_lastHeadingZeroWarnTime!) >=
              _headingZeroWarnThrottle) {
        _lastHeadingZeroWarnTime = now;
        debugPrint(
            '⚠️ [HEADING] 0值覆盖非0: old=${oldHeading}cdeg -> new=${newHeading}cdeg');
      }
    }
    _notifyDataUpdated(isCritical: true); // Heading数据是关键数据，立即更新UI
  }

  @override
  void onYawData(double yawDeg) {
    // yaw（单位：度）用于姿态/地平仪显示，存储为弧度。
    if (yawDeg.isNaN || yawDeg.isInfinite) {
      return;
    }
    // 归一化到 (-180, 180] 更利于姿态显示（可选，但保持与原始一致，这里仅做简单归一化）
    double normalized = yawDeg % 360.0;
    if (normalized > 180.0) normalized -= 360.0;
    if (normalized <= -180.0) normalized += 360.0;
    _currentTelemetryData.yaw = normalized * math.pi / 180.0;
    _notifyDataUpdated(isCritical: true); // 姿态是关键数据，立即更新UI
  }

  @override
  void onRSSIData(int rssi) {
    _currentTelemetryData.rssi = rssi;
    // debugPrint('📡 [RC] RSSI更新: $rssi%');
    _notifyDataUpdated(isCritical: false); // RSSI数据使用节流机制（参考aet-groundstation）
  }

  @override
  void onLQData(int lq) {
    _currentTelemetryData.lq = lq;
    // debugPrint('📡 [RC] LQ更新: $lq%');
    _notifyDataUpdated(isCritical: false); // LQ数据使用节流机制
  }

  @override
  void onGPSState(int satellites, bool gpsFix, [int? fixType]) {
    _currentTelemetryData.satellitesVisible = satellites;
    // 使用传入的fixType参数（如果可用），否则使用gpsFix布尔值作为后备
    if (fixType != null && fixType >= 0) {
      _currentTelemetryData.gpsFixType = fixType;
    } else {
      // 后备方案：使用gpsFix布尔值
      _currentTelemetryData.gpsFixType = gpsFix ? 3 : 0; // 3表示3D定位
    }
    _notifyDataUpdated(isCritical: true); // GPS状态数据是关键数据，立即更新UI（底部状态栏需要实时显示）
  }

  @override
  void onGPSAccuracy(double eph, double epv) {
    _currentTelemetryData.gpsEph = eph;
    _currentTelemetryData.gpsEpv = epv;
    _notifyDataUpdated(isCritical: false); // GPS精度数据使用节流机制
  }

  @override
  void onVSpeedData(double vspeed) {
    _currentTelemetryData.vz = vspeed;
    _notifyDataUpdated(isCritical: false);
  }

  @override
  void onAltitudeData(double altitude) {
    // 仅更新相对高度（相对于起飞点）。海拔由 onGPSAltitudeData 更新。
    _currentTelemetryData.relativeAltitude = altitude * 1000.0; // 转换为毫米
    _notifyDataUpdated(isCritical: true); // 高度数据是关键数据，立即更新UI
  }

  @override
  void onRelativeAltitudeData(double relativeAltitude) {
    _currentTelemetryData.relativeAltitude = relativeAltitude * 1000.0; // 转换为毫米
    _notifyDataUpdated(isCritical: true);
  }

  @override
  void onGPSAltitudeData(double altitude) {
    // 海拔高度（MSL，相对于海平面）
    _currentTelemetryData.altitude = altitude * 1000.0; // 转换为毫米
    _notifyDataUpdated(isCritical: true); // GPS高度数据是关键数据，立即更新UI
  }

  @override
  void onDistanceData(int distance) {
    if (distance <= 0 || distance >= 65535) return;
    _currentTelemetryData.distanceSensorDistance = distance / 100.0;
    _notifyDataUpdated(isCritical: false);
  }

  @override
  void onRollData(double rollAngle) {
    // rollAngle是度数，需要转换为弧度（地平仪使用弧度）
    final newRoll = rollAngle * 3.141592653589793 / 180.0;

    // 修复：移除变化阈值检查，确保地平仪数据实时更新
    // 地平仪需要实时显示姿态变化，即使变化很小也要更新
    _currentTelemetryData.roll = newRoll;
    // debugPrint('🎯 [地平仪] Roll更新: ${rollAngle.toStringAsFixed(2)}° (${newRoll.toStringAsFixed(4)}rad)'); // 减少日志输出

    // 通知ATTITUDE消息接收（用于频率统计）
    onAttitudeMessageReceived?.call();

    _notifyDataUpdated(isCritical: true); // Roll数据是关键数据，立即更新UI（地平仪需要实时显示）
  }

  @override
  void onPitchData(double pitchAngle) {
    // pitchAngle是度数，需要转换为弧度（地平仪使用弧度）
    final newPitch = pitchAngle * 3.141592653589793 / 180.0;

    // 修复：移除变化阈值检查，确保地平仪数据实时更新
    // 地平仪需要实时显示姿态变化，即使变化很小也要更新
    _currentTelemetryData.pitch = newPitch;
    // debugPrint('🎯 [地平仪] Pitch更新: ${pitchAngle.toStringAsFixed(2)}° (${newPitch.toStringAsFixed(4)}rad)'); // 减少日志输出
    _notifyDataUpdated(isCritical: true); // Pitch数据是关键数据，立即更新UI（地平仪需要实时显示）
  }

  @override
  void onGSpeedData(double speed) {
    _currentTelemetryData.groundSpeed = speed; // m/s
    // debugPrint('🚀 [速度] groundSpeed更新: ${speed.toStringAsFixed(2)} m/s (${(speed * 3.6).toStringAsFixed(2)} km/h)');
    _notifyDataUpdated(isCritical: true); // 速度数据是关键数据，立即更新UI（底部状态栏需要实时显示）
  }

  @override
  void onCourseOverGround(double courseDeg) {
    if (courseDeg.isNaN || courseDeg.isInfinite) return;
    double deg = courseDeg % 360.0;
    if (deg < 0) deg += 360.0;
    _currentTelemetryData.courseOverGround = deg;
    _notifyDataUpdated(isCritical: false);
  }

  @override
  void onFlyModeData(bool armed, bool heading, FlyMode? firstFlightMode) {
    // 完全移植自Android：保存解析后的FlyMode枚举值（由_decodeFlyMode解析）
    // 参考：aet-groundstation MAVLinkDataDecoder.java 第144-238行

    // 修复：如果识别到null，不更新飞行模式，保持之前的值
    if (firstFlightMode == null) {
      debugPrint(
          '⚠️ [AdapterListener] firstFlightMode为null，保持当前飞行模式不变: ${_currentTelemetryData.currentFlyMode}');
      // 不更新飞行模式，但可以更新其他信息（如armed状态）
      // 只更新baseMode的ARMED位（suppress 时强制清除 armed）
      final rawBase = armed
          ? (_currentTelemetryData.baseMode | 0x80)
          : (_currentTelemetryData.baseMode & ~0x80);
      _currentTelemetryData.baseMode = _effectiveBaseMode(rawBase);
      return; // 保持之前的飞行模式，不更新
    }

    // 修复飞行模式闪烁问题：只有当飞行模式真正改变时才更新UI
    final previousFlyMode = _currentTelemetryData.currentFlyMode;
    if (previousFlyMode == firstFlightMode) {
      // 飞行模式没有变化，跳过更新（避免闪烁）
      // debugPrint('🔄 [飞行模式] 飞行模式未变化: $firstFlightMode，跳过UI更新');
      // 仍然更新其他信息（如armed状态）（suppress 时强制清除 armed）
      final rawBase = armed
          ? (_currentTelemetryData.baseMode | 0x80)
          : (_currentTelemetryData.baseMode & ~0x80);
      _currentTelemetryData.baseMode = _effectiveBaseMode(rawBase);
      // 修复：即使飞行模式未变化，HEARTBEAT消息也表示连接正常，应该更新lastUpdate
      // 避免误报"数据更新延迟"
      _currentTelemetryData.lastUpdate = DateTime.now();
      return;
    }

    _currentTelemetryData.currentFlyMode = firstFlightMode;

    // 触发飞行模式变化回调（用于语音播报，参考TelemetryService.java的onFlyModeData方法）
    // debugPrint('🔊 [飞行模式] 飞行模式变化: $previousFlyMode -> $firstFlightMode, armed=$armed');
    // debugPrint('🔊 [飞行模式] onFlyModeChanged回调: ${onFlyModeChanged != null ? "已设置" : "未设置"}');
    onFlyModeChanged?.call(armed, firstFlightMode);

    // 从dataDecoderRef获取最新的HEARTBEAT数据（完全移植自Android）
    if (dataDecoderRef != null) {
      // 更新baseMode（使用HEARTBEAT消息中的完整baseMode值）（suppress 时强制清除 armed）
      final lastBaseMode = dataDecoderRef!.getLastHeartbeatBaseMode();
      if (lastBaseMode > 0) {
        _currentTelemetryData.baseMode = _effectiveBaseMode(lastBaseMode);
      } else {
        // 如果没有保存的baseMode，只更新ARMED位
        final rawBase = armed
            ? (_currentTelemetryData.baseMode | 0x80)
            : (_currentTelemetryData.baseMode & ~0x80);
        _currentTelemetryData.baseMode = _effectiveBaseMode(rawBase);
      }

      // 更新customMode（用于后备计算，但优先使用currentFlyMode）
      // 注意：MANUAL模式的customMode=0，所以不能只检查>0，需要检查>=0
      final lastCustomMode = dataDecoderRef!.getLastHeartbeatCustomMode();
      if (lastCustomMode >= 0) {
        // 允许customMode=0（MANUAL模式）
        _currentTelemetryData.customMode = lastCustomMode;
        // debugPrint('🔄 [飞行模式] 更新customMode=$lastCustomMode, baseMode=${_currentTelemetryData.baseMode}, currentFlyMode=$firstFlightMode');
      }

      // 更新systemId和componentId
      final lastSystemId = dataDecoderRef!.getLastHeartbeatSystemId();
      final lastComponentId = dataDecoderRef!.getLastHeartbeatComponentId();
      if (lastSystemId > 0) {
        _currentTelemetryData.systemId = lastSystemId;
      }
      if (lastComponentId > 0) {
        _currentTelemetryData.componentId = lastComponentId;
      }

      // 更新autopilotType和mavType
      // 关键修复：即使lastType=0或lastAutopilot=0，也要更新（因为0可能是有效值）
      // 但是，如果lastType或lastAutopilot从未被设置（仍然是初始值），则不更新
      final lastAutopilot = dataDecoderRef!.getLastHeartbeatAutopilot();
      final lastType = dataDecoderRef!.getLastHeartbeatType();

      // 注意：lastType的初始值是1（固定翼），lastAutopilot的初始值是3（ArduPilot）
      // 如果HEARTBEAT消息被正确解析，这些值会被更新
      // 如果HEARTBEAT消息没有被解析，这些值会保持初始值
      // 为了确保正确更新，我们总是更新这些值（即使它们可能是初始值）
      _currentTelemetryData.autopilotType = lastAutopilot;
      _currentTelemetryData.mavType = lastType;
      FirmwarePluginRegistry.updateFromHeartbeat(
        autopilot: lastAutopilot,
        mavType: lastType,
      );

      // debugPrint('🔄 [飞行模式] 更新mavType=$lastType, autopilotType=$lastAutopilot, '
      //     'customMode=$lastCustomMode, baseMode=${_currentTelemetryData.baseMode}, currentFlyMode=$firstFlightMode');

      // 更新systemStatus（即使为0也要更新，因为0可能是有效值）
      final lastSystemStatus = dataDecoderRef!.getLastHeartbeatSystemStatus();
      _currentTelemetryData.systemStatus = lastSystemStatus;
    } else {
      // 如果没有dataDecoderRef，只更新ARMED位（suppress 时强制清除 armed）
      final rawBase = armed
          ? (_currentTelemetryData.baseMode | 0x80)
          : (_currentTelemetryData.baseMode & ~0x80);
      _currentTelemetryData.baseMode = _effectiveBaseMode(rawBase);
    }

    // 更新lastUpdate时间戳（HEARTBEAT消息表示连接正常，应该更新lastUpdate）
    // 修复：即使只收到HEARTBEAT消息，也应该更新lastUpdate，避免误报"数据更新延迟"
    _currentTelemetryData.lastUpdate = DateTime.now();

    // 通知数据更新（飞行模式是关键数据，立即更新UI）
    _notifyDataUpdated(isCritical: true); // 参考aet-groundstation，飞行模式立即更新UI
  }

  @override
  void onFlyModeData2(bool armed, bool heading, FlyMode? firstFlightMode,
      FlyMode? secondFlightMode) {
    onFlyModeData(armed, heading, firstFlightMode);
  }

  @override
  void onAirSpeed(double speed) {
    // 空速 (m/s)
    _currentTelemetryData.airSpeed = speed;
    // debugPrint('✈️ [空速] airSpeed更新: ${speed.toStringAsFixed(2)} m/s (${(speed * 3.6).toStringAsFixed(2)} km/h)');
    _notifyDataUpdated(isCritical: false); // 空速数据使用节流机制
  }

  @override
  void onSuccessDecode() {
    _notifyDataUpdated(isCritical: false); // 解码成功通知使用节流机制
  }

  @override
  void onMissionRequestInt(int seq, [int missionType = 0]) {
    // 任务请求
    debugPrint(
        '📋 [MISSION_REQUEST_INT] onMissionRequestInt: seq=$seq, missionType=$missionType, callback=${onMissionRequestIntCallback != null}');
    if (onMissionRequestIntCallback != null) {
      onMissionRequestIntCallback!(seq, missionType);
    } else {
      debugPrint(
          '⚠️ [MISSION_REQUEST_INT] onMissionRequestIntCallback为null，无法处理请求');
    }
    final envelope = _currentEnvelope;
    if (envelope != null) {
      for (final listener in List.of(_missionRequestListeners)) {
        listener(envelope, seq, missionType);
      }
    }
  }

  @override
  void onMissionItemtInt(List<int> rawData) {
    // 任务项
    if (onMissionItemtIntCallback != null) {
      onMissionItemtIntCallback!(rawData);
    }
    final envelope = _currentEnvelope;
    if (envelope != null) {
      for (final listener in List.of(_missionItemListeners)) {
        listener(envelope, rawData);
      }
    }
  }

  void onTerrainRequest(int systemId, int componentId, List<int> rawData) {
    onTerrainRequestCallback?.call(systemId, componentId, rawData);
  }

  void onTerrainReport(int systemId, int componentId, List<int> rawData) {
    onTerrainReportCallback?.call(systemId, componentId, rawData);
  }

  @override
  void onCapacityData(double data) {
    // 容量数据（实际上是batteryRemaining百分比）
    // 修复：更新电池剩余百分比，与onFuelData方法保持一致的逻辑
    final batteryRemaining = data.toInt();
    if (batteryRemaining > 0 || _currentTelemetryData.batteryRemaining == 0) {
      // 如果新值大于0，或者当前值为0（初始化），则更新
      _currentTelemetryData.batteryRemaining =
          batteryRemaining.clamp(0, 100); // 确保在0-100范围内
      // debugPrint('🔋 [电池] batteryRemaining更新（来自onCapacityData）: $batteryRemaining%'); // 已关闭：频繁日志
      _notifyDataUpdated(isCritical: false); // 电池剩余百分比使用节流机制
    } else {
      // 如果新值为0但当前值不为0，说明可能是无效数据，不更新
      // debugPrint('🔋 [电池] 忽略无效的batteryRemaining值（来自onCapacityData）: $batteryRemaining% (当前值: ${_currentTelemetryData.batteryRemaining}%)'); // 已关闭：频繁日志
    }
  }

  /// SYS_STATUS.load：0–1000 表示主循环占用 0%–100%（与 Mission Planner / QGC 一致）。
  @override
  void onLoadData(int rawLoad) {
    final loadPercent = (rawLoad / 10).round().clamp(0, 100);
    if (_currentTelemetryData.load == loadPercent) return;
    _currentTelemetryData.load = loadPercent;
    _notifyDataUpdated(isCritical: false);
  }

  @override
  void onBatteryStatus(List<int> rawData) {
    // BATTERY_STATUS消息格式（36字节）：
    // current_consumed (int32_t, 偏移0-3)
    // energy_consumed (int16_t, 偏移4-5)
    // temperature (int16_t, 偏移6-7)
    // voltages (uint16_t[10], 偏移8-27) - 电池电压数组（mV，每个cell）
    // current_battery (int16_t, 偏移28-29) - 电流（cA，百分之一安培）
    // battery_remaining (int8_t, 偏移30) - 剩余百分比（-1表示未知）
    // time_remaining (int32_t, 偏移31-34)
    // charge_state (uint8_t, 偏移35)

    if (rawData.length >= 31) {
      try {
        final byteData = ByteData.sublistView(Uint8List.fromList(rawData));

        // 提取电池电压（从voltages数组中获取第一个有效值，或计算总和）
        int voltageBattery = 0;
        int validCellCount = 0;
        for (int i = 0; i < 10; i++) {
          final cellVoltage = byteData.getUint16(8 + i * 2, Endian.little);
          if (cellVoltage > 0 && cellVoltage < 65535) {
            // 过滤无效值
            voltageBattery += cellVoltage;
            validCellCount++;
          }
        }

        // 如果没有有效cell电压，尝试使用第一个值（可能是总电压）
        if (validCellCount == 0 && rawData.length >= 10) {
          final firstVoltage = byteData.getUint16(8, Endian.little);
          if (firstVoltage > 0) {
            voltageBattery = firstVoltage;
            validCellCount = 1;
          }
        }

        final currentConsumed = byteData.getInt32(0, Endian.little);
        if (currentConsumed >= 0) {
          onCurrentConsumed(currentConsumed);
        }

        // 提取电池电流（int16_t，偏移28-29，单位：cA）
        final currentBattery = byteData.getInt16(28, Endian.little);

        // 提取电池剩余百分比（int8_t，偏移30）
        final batteryRemaining = byteData.getInt8(30);

        // 更新电压数据（避免无效 0 覆盖有效值，防止电压闪烁）
        if (voltageBattery >= 0) {
          if (voltageBattery >= _minValidVoltageMv ||
              _currentTelemetryData.voltageBattery <= _minValidVoltageMv) {
            _currentTelemetryData.voltageBattery = voltageBattery;
            _notifyDataUpdated(isCritical: false); // 电池电压数据使用节流机制
          }
        }

        // 更新电流数据（允许0值，过滤负值）
        if (currentBattery >= 0) {
          final current = currentBattery / 100.0; // 转换为安培
          final newCurrentBattery = (current * 100).toInt(); // 转换为cA
          // 修复：即使值相同也要更新，确保UI能正常显示
          _currentTelemetryData.currentBattery = newCurrentBattery;
          _notifyDataUpdated(isCritical: false); // 电流数据使用节流机制
        }

        // 更新电池剩余百分比（-1表示未知，不更新）
        if (batteryRemaining >= 0 && batteryRemaining <= 100) {
          if (batteryRemaining > 0 ||
              _currentTelemetryData.batteryRemaining == 0) {
            _currentTelemetryData.batteryRemaining = batteryRemaining;
            _notifyDataUpdated(isCritical: false); // 电池状态使用节流机制
          }
        }
      } catch (e) {
        // debugPrint('❌ [BATTERY_STATUS] 解析异常: $e');
      }
    }
  }

  @override
  void onMissionAccepted(List<int> rawData) {
    if (onMissionAcceptedCallback != null) {
      onMissionAcceptedCallback!(rawData);
    }
    final envelope = _currentEnvelope;
    if (envelope != null) {
      for (final listener in List.of(_missionAckListeners)) {
        listener(envelope, rawData);
      }
    }
    // 任务接受
  }

  @override
  void onParamValueData(List<int> data) {
    // 参数值数据解析 - 完全移植自Android工程
    // 参考：原Android工程中MavlinkParser.java onParamValueData方法
    // PARAM_VALUE消息格式（25字节）：
    // param_value (float, 4字节, 偏移0)
    // param_count (uint16_t, 2字节, 偏移4)
    // param_index (uint16_t, 2字节, 偏移6)
    // param_id (char[16], 16字节, 偏移8)
    // param_type (uint8_t, 1字节, 偏移24)
    try {
      if (data.length < 25) {
        // debugPrint('⚠️ [参数解析] PARAM_VALUE payload长度不足: ${data.length}字节，需要25字节');
        return;
      }

      // 使用ByteData进行解析（小端序）
      final byteData = ByteData.sublistView(Uint8List.fromList(data));

      // 解析param_value (float, 4字节, 偏移0)
      final paramValueFloat = byteData.getFloat32(0, Endian.little);

      // 解析param_count (uint16_t, 2字节, 偏移4)
      int paramCount = byteData.getUint16(4, Endian.little);

      // 解析param_index (uint16_t, 2字节, 偏移6)
      int paramIndex = byteData.getUint16(6, Endian.little);

      // 解析param_id (char[16], 16字节, 偏移8)，先解析以便判断是否为按名响应
      final paramIdBytes = data.sublist(8, 24);
      String paramId =
          String.fromCharCodes(paramIdBytes.where((b) => b != 0)).trim();

      // 验证 paramIndex：65535(0xFFFF) 为按名请求时飞控常见回包，若 param_id 有效则接受
      const int maxReasonableParamIndex = 5000;
      const int invalidParamIndexThreshold = 65535;
      final bool isByNameResponse = paramIndex >= invalidParamIndexThreshold ||
          paramIndex > maxReasonableParamIndex;
      if (isByNameResponse && paramId.isEmpty) {
        debugPrint('⚠️ [参数解析] paramIndex异常($paramIndex)且param_id为空，跳过此参数');
        return;
      }

      // 验证paramId是否有效（不能为空）
      if (paramId.isEmpty) {
        debugPrint('⚠️ [参数解析] paramId为空，index=$paramIndex，跳过此参数');
        return; // 跳过无效的参数
      }

      // 解析param_type (uint8_t, 1字节, 偏移24)
      final paramType = data[24] & 0xFF;

      // 按名响应时 param_index 常为 -1(0xFFFF)；若报文里 param_count 合理则保留，避免误把全量回包当成 count=1
      const int maxReasonableParamCount = 5000;
      const int invalidParamCountThreshold = 65535;
      if (isByNameResponse) {
        if (paramCount == 0 ||
            paramCount > maxReasonableParamCount ||
            paramCount >= invalidParamCountThreshold) {
          paramCount = 1;
        }
      } else if (paramCount > maxReasonableParamCount ||
          paramCount >= invalidParamCountThreshold ||
          paramCount == 65536) {
        if (paramIndex == 0) {
          paramCount = 1;
          debugPrint(
              '⚠️ [参数解析] paramCount异常(${byteData.getUint16(4, Endian.little)})，使用初始值1');
        } else {
          paramCount = paramIndex + 1;
          debugPrint(
              '⚠️ [参数解析] paramCount异常(${byteData.getUint16(4, Endian.little)})，基于index估算为$paramCount');
        }
      }

      // 参数解析日志（按名响应或每100个/前10个输出，避免刷屏）
      if (isByNameResponse || paramIndex % 100 == 0 || paramIndex < 10) {
        debugPrint(
            '📋 [参数解析] index=$paramIndex/$paramCount, paramId="$paramId", value=$paramValueFloat, type=$paramType');
      }

      // 触发参数接收回调（用于进度跟踪）
      // 参考：原Android工程中onParameterReceived回调
      if (onParameterReceived != null && paramId.isNotEmpty) {
        onParameterReceived!(paramCount, paramIndex);
      }

      // 触发参数值接收回调（用于存储参数）
      // 参考：原Android工程中onParameterValueReceived回调
      if (onParameterValueReceived != null && paramId.isNotEmpty) {
        onParameterValueReceived!(paramId, paramValueFloat, paramType);
      } else {
        if (onParameterValueReceived == null) {
          debugPrint('⚠️ [参数存储] onParameterValueReceived回调未设置');
        }
        if (paramId.isEmpty) {
          debugPrint('⚠️ [参数存储] paramId为空，跳过存储');
        }
      }

      final envelope = _currentEnvelope;
      if (envelope != null && envelope.messageId == 22) {
        final context =
            MavlinkNetwork.instance.vehicleForSource(envelope.source);
        context?.parameters.put(
          componentId: envelope.sourceComponent,
          paramId: paramId,
          value: paramValueFloat,
          type: paramType,
          count: paramCount,
          index: paramIndex,
          generation: context.generation,
          receivedAt: envelope.receivedAt,
        );
      }

      // 参数洪峰（全量拉参）期间，避免每条 PARAM_VALUE 触发整份遥测同步与 UI 回调。
      // 这里做适度节流；参数表本身仍由 TelemetryProvider 的参数回调驱动刷新。
      final now = DateTime.now();
      if (_lastParamUiNotifyAt == null ||
          now.difference(_lastParamUiNotifyAt!) >= _paramUiNotifyThrottle) {
        _lastParamUiNotifyAt = now;
        _notifyDataUpdated(isCritical: false);
      }
    } catch (e) {
      // debugPrint('❌ [参数解析] PARAM_VALUE解析异常: $e');
      // debugPrint('堆栈: $stackTrace');
    }
  }

  @override
  void onStatusText(int severity, String text, int id, int chunkSeq) {
    // 状态文本 - 触发onStatustext回调
    if (onStatustext != null) {
      onStatustext!(_currentTelemetryData.systemId,
          _currentTelemetryData.componentId, severity, text, id, chunkSeq);
    }
  }

  @override
  void onThrottle(int data) {
    final next = data.clamp(0, 100);
    if (_currentTelemetryData.throttle == next) return;
    _currentTelemetryData.throttle = next;
    _notifyDataUpdated(isCritical: false);
  }

  void onCurrentConsumed(int mah) {
    if (mah < 0) return;
    if (_currentTelemetryData.currentConsumedMah == mah) return;
    _currentTelemetryData.currentConsumedMah = mah;
    _notifyDataUpdated(isCritical: false);
  }

  // 新增方法实现
  @override
  void onCommandAck(List<int> rawData) {
    // 命令确认解析 - 使用NUS版本解析后的数据
    // 注意：rawData是由NUS版本的MavlinkOfficialParser._handleCommandAck()构造的字节数组
    // 格式：小端序，13字节 [command(2), result(1), progress(4), resultParam2(4), targetSystem(1), targetComponent(1)]
    try {
      if (rawData.length < 13) {
        debugPrint('⚠️ [COMMAND_ACK] payload长度不足: ${rawData.length}字节，需要13字节');
        return;
      }

      // 解析NUS版本构造的字节数组（小端序格式）
      final byteData = ByteData.sublistView(Uint8List.fromList(rawData));
      int command = byteData.getUint16(0, Endian.little);
      int result = byteData.getUint8(2);
      int progress = byteData.getUint32(3, Endian.little);
      int resultParam2 = byteData.getUint32(7, Endian.little);
      int targetSystem = byteData.getUint8(11);
      int targetComponent = byteData.getUint8(12);

      debugPrint(
          '✅ [COMMAND_ACK] 解析成功: command=$command, result=$result, progress=$progress, '
          'resultParam2=$resultParam2, targetSystem=$targetSystem, targetComponent=$targetComponent');

      // 验证command值的有效性
      // MAVLink标准命令ID范围：0-600
      // MAVLink扩展命令ID范围：2000-3000（如WINCH命令）
      // ArduPilot扩展命令ID范围：40000+（如42424=MAV_CMD_DO_START_MAG_CAL, 42425, 42426）
      // 排除明显无效的范围：600-2000之间的空白区域
      if ((command > 600 && command < 2000) ||
          (command > 3000 && command < 40000)) {
        debugPrint('⚠️ [COMMAND_ACK] command值不在合理范围内($command)，跳过处理');
        return;
      }

      // 调用回调
      if (onCommandAckReceived != null) {
        onCommandAckReceived!(
            command, result, 0, resultParam2); // resultParam1通常为0
      }
      final envelope = _currentEnvelope;
      if (envelope != null) {
        MavlinkNetwork.instance
            .vehicleForSource(envelope.source)
            ?.commands
            .acceptAck(
              sourceComponent: envelope.sourceComponent,
              command: command,
              result: result,
              progress: progress,
            );
        onCommandAckEnvelope?.call(
          envelope,
          command,
          result,
          progress,
          resultParam2,
        );
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [COMMAND_ACK] 解析异常: $e');
      debugPrint('堆栈: $stackTrace');
    }
  }

  /// 获取命令名称（用于日志显示）
  // ignore: unused_element
  String _getCommandName(int command) {
    switch (command) {
      case 176:
        return 'MAV_CMD_DO_SET_MODE';
      case 400:
        return 'MAV_CMD_COMPONENT_ARM_DISARM';
      default:
        return 'UNKNOWN($command)';
    }
  }

  /// 获取结果文本（用于日志显示）
  // ignore: unused_element
  String _getResultText(int result) {
    switch (result) {
      case 0:
        return 'ACCEPTED';
      case 1:
        return 'TEMPORARILY_REJECTED';
      case 2:
        return 'DENIED';
      case 3:
        return 'UNSUPPORTED';
      case 4:
        return 'FAILED';
      case 5:
        return 'IN_PROGRESS';
      case 6:
        return 'CANCELLED';
      default:
        return 'UNKNOWN($result)';
    }
  }

  @override
  void onCommandLong(List<int> rawData) {
    try {
      if (rawData.length < 33) return;
      final byteData = ByteData.sublistView(Uint8List.fromList(rawData));
      final param1 = byteData.getFloat32(0, Endian.little);
      final command = byteData.getUint16(28, Endian.little);
      if (command != 42429) return;
      final vehiclePos = param1.round();
      debugPrint(
          '📥 [ACCEL_CAL_POS] 收到飞控 ACCELCAL_VEHICLE_POS: param1=$vehiclePos');
      onAccelCalVehiclePosReceived?.call(vehiclePos);
    } catch (e, stackTrace) {
      debugPrint('❌ [ACCEL_CAL_POS] COMMAND_LONG 解析异常: $e');
      debugPrint('堆栈: $stackTrace');
    }
  }

  @override
  void onCommandInt(List<int> rawData) {
    // COMMAND_INT消息
  }

  @override
  void onParamSet(List<int> rawData) {
    // 参数设置
  }

  @override
  void onParamRequestRead(List<int> rawData) {
    // 参数请求读取
  }

  @override
  void onMissionCount(int count, [int missionType = 0]) {
    _currentTelemetryData.missionCount = count;
    _notifyDataUpdated(isCritical: false); // 任务数据使用节流机制
    if (onMissionCountCallback != null) {
      onMissionCountCallback!(count, missionType);
    }
    final envelope = _currentEnvelope;
    if (envelope != null) {
      for (final listener in List.of(_missionCountListeners)) {
        listener(envelope, count, missionType);
      }
    }
  }

  @override
  void onMissionCurrent(int seq) {
    _currentTelemetryData.missionCurrent = seq;
    _notifyDataUpdated(isCritical: false); // 任务数据使用节流机制
  }

  @override
  void onMissionSetCurrent(List<int> rawData) {
    // 设置当前任务
  }

  @override
  void onMissionItem(List<int> rawData) {
    final normalized = normalizeLegacyMissionItemPayload(rawData);
    if (normalized == null) return;
    onMissionItemtInt(normalized);
    // 任务项
  }

  @override
  void onMissionRequestList(List<int> rawData) {
    // 请求任务列表
  }

  @override
  void onMissionClearAll(List<int> rawData) {
    // 清除所有任务
  }

  @override
  void onMissionItemReached(int seq) {
    _currentTelemetryData.missionItemReached = true;
    _notifyDataUpdated(isCritical: false); // 任务数据使用节流机制
  }

  @override
  void onGpsStatus(List<int> rawData) {
    // GPS状态
  }

  @override
  void onGps2Raw(List<int> rawData) {
    // GPS2原始数据
  }

  @override
  void onAttitudeQuaternion(List<int> rawData) {
    // 四元数姿态
  }

  @override
  void onLocalPositionNed(List<int> rawData) {
    // 本地位置NED
  }

  @override
  void onAttitudeTarget(List<int> rawData) {
    // 姿态目标
  }

  @override
  void onManualControl(List<int> rawData) {
    // 手动控制
  }

  @override
  void onRcChannelsOverride(List<int> rawData) {
    // RC通道覆盖
  }

  @override
  void onRcChannelsScaled(List<int> rawData) {
    // RC通道缩放
  }

  @override
  void onRequestDataStream(List<int> rawData) {
    // 请求数据流
  }

  @override
  void onDataStream(List<int> rawData) {
    // 数据流
  }

  @override
  void onNavControllerOutput(List<int> rawData) {
    if (rawData.length < 26) return;
    try {
      final bytes = ByteData.sublistView(Uint8List.fromList(rawData));
      applyNavControllerOutput(
        navRoll: bytes.getFloat32(0, Endian.little),
        navPitch: bytes.getFloat32(4, Endian.little),
        altError: bytes.getFloat32(8, Endian.little),
        aspdError: bytes.getFloat32(12, Endian.little),
        xtrackError: bytes.getFloat32(16, Endian.little),
        navBearing: bytes.getInt16(20, Endian.little).toDouble(),
        targetBearing: bytes.getInt16(22, Endian.little).toDouble(),
        wpDist: bytes.getUint16(24, Endian.little).toDouble(),
      );
    } catch (_) {}
  }

  void applyNavControllerOutput({
    required double navRoll,
    required double navPitch,
    required double altError,
    required double aspdError,
    required double xtrackError,
    required double navBearing,
    required double targetBearing,
    required double wpDist,
  }) {
    _currentTelemetryData.navRoll = navRoll;
    _currentTelemetryData.navPitch = navPitch;
    _currentTelemetryData.navAltError = altError;
    _currentTelemetryData.navAspdError = aspdError;
    _currentTelemetryData.navXtrackError = xtrackError;
    _currentTelemetryData.navBearing = navBearing;
    _currentTelemetryData.navTargetBearing = targetBearing;
    _currentTelemetryData.navWpDist = wpDist;
    _notifyDataUpdated(isCritical: false);
  }

  @override
  void onPositionTargetLocalNed(List<int> rawData) {
    // 位置目标本地NED
  }

  @override
  void onPositionTargetGlobalInt(List<int> rawData) {
    // 位置目标全局INT
  }

  @override
  void onPowerStatus(List<int> rawData) {
    // 电源状态
  }

  @override
  void onSystemTime(List<int> rawData) {
    // 系统时间
  }

  @override
  void onSetMode(List<int> rawData) {
    // 设置模式
  }

  @override
  void onScaledImu(List<int> rawData) {
    // 缩放IMU
  }

  @override
  void onRawImu(List<int> rawData) {
    // 原始IMU
  }

  @override
  void onHighresImu(List<int> rawData) {
    // 高分辨率IMU
  }

  @override
  void onServoOutputRaw(List<int> rawData) {
    // 舵机输出原始数据解析
    // SERVO_OUTPUT_RAW消息格式（参考MAVLink规范）:
    // time_usec: uint32_t (4字节) - 时间戳
    // port: uint8_t (1字节) - Port号
    // servo1_raw ~ servo16_raw: uint16_t (每个2字节，共32字节) - 16个舵机输出值
    if (rawData.length < 37) return; // 至少需要37字节（4+1+32）

    try {
      // 跳过前5字节（time_usec和port）
      int offset = 5;

      // 解析16个舵机输出值（每个2字节，小端序）
      for (int i = 0; i < 16 && offset + 1 < rawData.length; i++) {
        final lowByte = rawData[offset];
        final highByte = rawData[offset + 1];
        final servoValue = (highByte << 8) | lowByte; // 小端序组合

        // 更新对应的舵机输出值
        if (i < telemetryData.servoOutputs.length) {
          telemetryData.servoOutputs[i] = servoValue;
        }

        offset += 2;
      }

      // 通知数据更新（舵机输出降级为非关键数据，使用100ms节流而非16ms，避免输出界面性能问题）
      // 优化：输出界面有16个Selector监听servoOutputs，如果使用60fps会导致960次/秒重建
      // 降级为10fps（100ms节流）足以满足输出界面的显示需求
      _notifyDataUpdated(isCritical: false);
    } catch (e) {
      // 解析失败，忽略
      debugPrint('⚠️ [ServoOutput] 解析失败: $e');
    }
  }

  @override
  void onDistanceSensor(List<int> rawData) {
    // 距离传感器
  }

  @override
  void onAutopilotVersion(List<int> rawData) {
    if (rawData.length < 36) return;
    try {
      final b = Uint8List.fromList(rawData);
      final view = ByteData.view(b.buffer, b.offsetInBytes, b.lengthInBytes);
      final flightSwVersion = view.getUint32(8, Endian.little);
      final uid = view.getUint64(28, Endian.little);
      final main = (flightSwVersion >> 24) & 0xff;
      final sub = (flightSwVersion >> 16) & 0xff;
      final rev = (flightSwVersion >> 8) & 0xff;
      final type = flightSwVersion & 0xff;
      onAutopilotVersionParsed?.call(main, sub, rev, type, uid);
    } catch (_) {}
  }

  @override
  void onHomePosition(
      double latitude, double longitude, double altitude, List<int> rawData) {
    // HOME_POSITION消息处理
    debugPrint(
        '🏠 [MavlinkAdapterListener] 收到HOME_POSITION: 纬度=${latitude.toStringAsFixed(6)}, 经度=${longitude.toStringAsFixed(6)}, 高度=${altitude.toStringAsFixed(1)}m');

    onHomePositionMirror?.call(latitude, longitude, altitude);
    // 调用回调通知外部
    onHomePositionCallback?.call(latitude, longitude, altitude);
    if (latitude != 0.0 || longitude != 0.0) {
      _currentTelemetryData.homeLatitude = latitude;
      _currentTelemetryData.homeLongitude = longitude;
      _notifyDataUpdated(isCritical: false);
    }
  }

  // 日志相关回调函数
  Function(int id, int numLogs, int lastLogNum, int timeUtc, int size)?
      onLogEntryCallback;
  Function(int id, int ofs, int count, List<int> data)? onLogDataCallback;

  @override
  void onLogEntry(int id, int numLogs, int lastLogNum, int timeUtc, int size) {
    // LOG_ENTRY消息处理
    if (onLogEntryCallback != null) {
      onLogEntryCallback!(id, numLogs, lastLogNum, timeUtc, size);
    }
  }

  @override
  void onLogData(int id, int ofs, int count, List<int> data) {
    // LOG_DATA消息处理
    if (onLogDataCallback != null) {
      onLogDataCallback!(id, ofs, count, data);
    }
  }

  @override
  void onFileTransferProtocol(Uint8List payload) {
    // FILE_TRANSFER_PROTOCOL消息处理
    if (onFileTransferProtocolReceived != null) {
      onFileTransferProtocolReceived!(payload);
    }
  }




  // 移除节流机制，让TelemetryProvider统一处理节流
  // 这样可以避免双重节流导致的延迟累积

  // 回调统计（用于诊断）
  static bool enableCallbackStats = false; // 默认关闭，避免高频栈追踪开销
  static int _totalCallbackCount = 0;
  static Map<String, int> _callbackCountByType = {};
  static DateTime? _lastCallbackStatsTime;
  static const Duration _callbackStatsInterval = Duration(seconds: 10);
  static DateTime? _lastHeadingZeroWarnTime;
  static const Duration _headingZeroWarnThrottle = Duration(seconds: 2);

  void _notifyDataUpdated({bool isCritical = false}) {
    if (onDataUpdated == null) {
      // debugPrint('⚠️ [数据更新] onDataUpdated回调未设置，无法通知UI更新'); // 减少日志输出
      return;
    }

    if (enableCallbackStats) {
      // 统计回调（用于诊断）
      _totalCallbackCount++;
      final stackTrace = StackTrace.current;
      final stackLines = stackTrace.toString().split('\n');
      if (stackLines.length > 2) {
        // 从堆栈中提取调用者信息
        final callerLine = stackLines[1];
        String callbackType = 'unknown';
        if (callerLine.contains('onRollData'))
          callbackType = 'ATTITUDE.roll';
        else if (callerLine.contains('onPitchData'))
          callbackType = 'ATTITUDE.pitch';
        else if (callerLine.contains('onYawData'))
          callbackType = 'ATTITUDE.yaw';
        else if (callerLine.contains('onHeadingData'))
          callbackType = 'HEADING';
        else if (callerLine.contains('onVBATData'))
          callbackType = 'SYS_STATUS.voltage';
        else if (callerLine.contains('onCurrentData'))
          callbackType = 'SYS_STATUS.current';
        else if (callerLine.contains('onFuelData'))
          callbackType = 'SYS_STATUS.fuel';
        else if (callerLine.contains('onGPSData'))
          callbackType = 'GPS.position';
        else if (callerLine.contains('onGPSState'))
          callbackType = 'GPS.state';
        else if (callerLine.contains('onAltitudeData'))
          callbackType = 'GPS.altitude';
        else if (callerLine.contains('onGSpeedData'))
          callbackType = 'VFR_HUD.speed';
        else if (callerLine.contains('onRSSIData'))
          callbackType = 'RC.rssi';
        else {
          // 尝试从堆栈中提取更多信息
          for (int i = 0; i < stackLines.length && i < 5; i++) {
            if (stackLines[i].contains('on') &&
                stackLines[i].contains('Data')) {
              final match = RegExp(r'on(\w+)Data').firstMatch(stackLines[i]);
              if (match != null) {
                callbackType = match.group(1) ?? 'unknown';
                break;
              }
            }
          }
        }
        _callbackCountByType[callbackType] =
            (_callbackCountByType[callbackType] ?? 0) + 1;
      }

      // 定期报告回调统计
      final now = DateTime.now();
      if (_lastCallbackStatsTime == null ||
          now.difference(_lastCallbackStatsTime!) >= _callbackStatsInterval) {
        if (_totalCallbackCount > 0) {
          debugPrint('📊 [回调统计] 总回调次数: $_totalCallbackCount, 各类型回调:');
          final sortedTypes = _callbackCountByType.entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value));
          for (final entry in sortedTypes.take(10)) {
            debugPrint('   - ${entry.key}: ${entry.value}次');
          }
          _lastCallbackStatsTime = now;
        }
      }
    }

    _pendingDataUpdateCritical = _pendingDataUpdateCritical || isCritical;
    if (_dataUpdateMicrotaskScheduled) return;
    _dataUpdateMicrotaskScheduled = true;
    scheduleMicrotask(() {
      _dataUpdateMicrotaskScheduled = false;
      final critical = _pendingDataUpdateCritical;
      _pendingDataUpdateCritical = false;
      onDataUpdated?.call(critical);
    });
  }
  /// 关闭内部广播流（解析器释放时调用）。未关闭时每次新建解析器都会多一个
  /// 永不结束的 StreamController，订阅者也就永远不会收到 onDone。
  void dispose() {
    if (!_envelopes.isClosed) {
      unawaited(_envelopes.close());
    }
  }

}
