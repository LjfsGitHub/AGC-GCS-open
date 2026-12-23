import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import '../models/flight_log_entry.dart';
import '../services/dataflash_parser.dart';

/// DataFlash数据条目模型
/// 用于存储从.bin文件解析出的数据
class DataFlashEntryModel {
  final String messageType;
  final int timestamp; // 微秒
  final Map<String, dynamic> data;

  // 调试计数器
  static int _gpsDebugCount = 0;

  DataFlashEntryModel({
    required this.messageType,
    required this.timestamp,
    required this.data,
  });

  /// 从DataFlashEntry创建
  factory DataFlashEntryModel.fromDataFlashEntry(DataFlashEntry entry) {
    return DataFlashEntryModel(
      messageType: entry.messageType,
      timestamp: entry.timestamp,
      data: entry.data,
    );
  }

  /// 将 GPS 状态/修复类型规范化为 0-6 的整数，避免解析错误导致异常显示
  static int _normalizeGpsFixType(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value.clamp(0, 6);
    if (value is num) return value.toInt().clamp(0, 6);
    final parsed = int.tryParse(value.toString());
    return (parsed ?? 0).clamp(0, 6);
  }

  /// 转换为FlightLogEntry
  /// 注意：需要合并多个DataFlashEntry（GPS、ATT、BAT等）才能创建完整的FlightLogEntry
  /// 这个方法用于从单个DataFlashEntry提取部分数据
  Map<String, dynamic> toPartialFlightLogData() {
    final partial = <String, dynamic>{};

    switch (messageType) {
      case 'GPS':
        // GPS消息字段名可能不同，尝试多种可能的字段名
        // 根据格式可能的变化，字段顺序可能是：TimeUS, Status, GMS, GWk, NSats, HDop, Lat, Lng, RAlt, Alt, Spd, GCrs, VZ, U
        // 注意：有些版本可能有 RAlt (相对高度) 和 Alt (绝对高度) 两个字段
        final lat = data['Lat'] ?? data['latitude'] ?? 0.0;
        final lng = data['Lng'] ?? data['longitude'] ?? 0.0;

        // Alt字段：优先使用Alt，如果不存在或异常，尝试RAlt
        double alt = 0.0;
        if (data.containsKey('Alt')) {
          alt = (data['Alt'] as num).toDouble();
        } else if (data.containsKey('RAlt')) {
          alt = (data['RAlt'] as num).toDouble();
        } else if (data.containsKey('altitude')) {
          alt = (data['altitude'] as num).toDouble();
        }

        // 如果Alt值异常小（可能是解析错误），尝试其他字段
        if (alt.abs() < 0.001) {
          if (data.containsKey('RAlt')) {
            final rAlt = (data['RAlt'] as num).toDouble();
            if (rAlt.abs() > 0.001) {
              alt = rAlt;
            }
          }
          if (alt.abs() < 0.001 && data.containsKey('AltMSL')) {
            alt = (data['AltMSL'] as num).toDouble();
          }
          if (alt.abs() < 0.001 && data.containsKey('AltAGL')) {
            alt = (data['AltAGL'] as num).toDouble();
          }
        }

        final spd = data['Spd'] ?? data['Speed'] ?? data['groundSpeed'] ?? 0.0;
        final gCrs = data['GCrs'] ?? data['courseOverGround'] ?? 0.0;
        final statusRaw =
            data['Status'] ?? data['Fix'] ?? data['gpsFixType'] ?? 0;
        final nSats = data['NSats'] ?? data['satellitesVisible'] ?? 0;
        // 规范化为 0-6 的整数（MAVLink GPS_FIX_TYPE：0=无,1=无锁定,2=2D,3=3D,4=DGPS,5=RTK浮点,6=RTK固定）
        // ArduPilot DataFlash 通常为 0-3，避免解析错误或错误类型导致异常显示
        final status = DataFlashEntryModel._normalizeGpsFixType(statusRaw);

        // 提取HDop值（水平精度因子），可能是数字或字符串）
        dynamic hdopValue = data['HDop'];
        if (hdopValue != null) {
          partial['HDop'] = hdopValue; // 保存原始值，后续会检查类型
        }

        partial['latitude'] = lat;
        partial['longitude'] = lng;
        partial['altitude'] = alt;
        partial['groundSpeed'] = spd;
        partial['courseOverGround'] = gCrs;
        partial['gpsFixType'] = status;
        partial['satellitesVisible'] = nSats;

        // 调试输出（仅前5条GPS消息）
        if (_gpsDebugCount < 5 && data.isNotEmpty) {
          debugPrint(
              '🔍 [DataFlashEntryModel] GPS原始数据字段: ${data.keys.join(", ")}');
          debugPrint(
              '   Lat=$lat, Lng=$lng, Alt=$alt, RAlt=${data['RAlt'] ?? "N/A"}, Spd=$spd, Status=$status, NSats=$nSats');
          if (alt.abs() < 0.001) {
            debugPrint('   ⚠️ Alt字段值异常小，可能解析错误或GPS未锁定');
          }
          _gpsDebugCount++;
        }
        break;
      case 'ATT':
        partial['roll'] = data['Roll'] ?? 0.0;
        partial['pitch'] = data['Pitch'] ?? 0.0;
        partial['yaw'] = data['Yaw'] ?? 0.0;
        break;
      case 'BAT':
        partial['voltageBattery'] =
            ((data['Volt'] ?? 0.0) * 1000).toInt(); // 转换为mV
        partial['currentBattery'] =
            ((data['Curr'] ?? 0.0) * 100).toInt(); // 转换为cA
        break;
      case 'IMU':
      case 'IMU2':
        // IMU数据可用于计算速度等
        partial['accX'] = data['AccX'] ?? 0.0;
        partial['accY'] = data['AccY'] ?? 0.0;
        partial['accZ'] = data['AccZ'] ?? 0.0;
        partial['gyrX'] = data['GyrX'] ?? 0.0;
        partial['gyrY'] = data['GyrY'] ?? 0.0;
        partial['gyrZ'] = data['GyrZ'] ?? 0.0;
        break;
      case 'BAR':
      case 'BARO':
        partial['altitude'] = data['Alt'] ?? 0.0;
        if (data.containsKey('AltAMSL')) {
          partial['altitudeAmsl'] = data['AltAMSL'] ?? 0.0;
        }
        partial['pressure'] = data['Press'] ?? 0.0;
        if (data.containsKey('Temp')) {
          partial['temperature'] = data['Temp'] ?? 0.0;
        }
        break;
      case 'POS':
        // ArduPilot POS is a fused navigation position stream. It is often
        // logged at the attitude/control rate, so use it to densify replay
        // frames instead of relying only on lower-rate GPS messages.
        partial['latitude'] = data['Lat'] ?? 0.0;
        partial['longitude'] = data['Lng'] ?? 0.0;
        partial['altitude'] = data['Alt'] ?? 0.0;
        partial['relativeAltitude'] =
            data['RelHomeAlt'] ?? data['RelOriginAlt'] ?? 0.0;
        break;
      case 'MAG':
        partial['magX'] = data['MagX'] ?? 0.0;
        partial['magY'] = data['MagY'] ?? 0.0;
        partial['magZ'] = data['MagZ'] ?? 0.0;
        break;
      case 'MODE':
        partial['mode'] = data['Mode'] ?? data['ModeNum'] ?? 0;
        // 模式切换原因（Rsn字段）
        if (data.containsKey('Rsn')) {
          partial['modeReason'] = data['Rsn'];
        }
        break;
      case 'CTUN':
        // 控制调参数据（参考MP源码）
        partial['navRoll'] = data['NavRoll'] ?? data['NavR'] ?? 0.0;
        partial['navPitch'] = data['NavPitch'] ?? data['NavP'] ?? 0.0;
        partial['throttleOut'] =
            data['ThO'] ?? data['ThrOut'] ?? data['ThrottleOut'] ?? 0.0;
        partial['throttleIn'] =
            data['ThI'] ?? data['ThrIn'] ?? data['ThrottleIn'] ?? 0.0;
        partial['baroAlt'] = data['BAlt'] ?? data['BarAlt'] ?? 0.0;
        partial['sonarAlt'] =
            data['SonAlt'] ?? data['SAlt'] ?? data['Rng'] ?? 0.0;
        break;
      case 'NTUN':
      case 'PSC':
        // 导航调参数据（参考MP源码，新版本使用PSC替代NTUN）
        partial['navDistance'] = data['Dist'] ?? data['Dis'] ?? 0.0;
        partial['navBearing'] = data['NavBrg'] ?? data['NavB'] ?? 0.0;
        partial['targetBearing'] = data['TBrg'] ?? data['TB'] ?? 0.0;
        partial['altitudeError'] = data['AltE'] ?? data['AltErr'] ?? 0.0;
        partial['crosstrackError'] = data['XT'] ?? data['XTrack'] ?? 0.0;
        partial['airspeedError'] = data['AsE'] ?? data['AspErr'] ?? 0.0;
        partial['targetLatitude'] = data['TLat'] ?? data['TLat'] ?? 0.0;
        partial['targetLongitude'] = data['TLng'] ?? data['TLng'] ?? 0.0;
        partial['targetAltitude'] =
            data['TAW'] ?? data['TAlt'] ?? data['TAr'] ?? 0.0;
        partial['targetAirspeed'] = data['TAsp'] ?? data['TAS'] ?? 0.0;
        break;
      case 'RCIN':
        // 遥控输入通道（C1-C16，参考MP源码）
        final rcChannels = <int>[];
        for (int i = 1; i <= 16; i++) {
          final channelValue = data['C$i'] ?? data['Ch$i'] ?? 0;
          rcChannels.add((channelValue as num).toInt());
        }
        partial['rcInputChannels'] = rcChannels;
        break;
      case 'RCOU':
        // 遥控输出通道（C1-C16，参考MP源码）
        final rcChannels = <int>[];
        for (int i = 1; i <= 16; i++) {
          final channelValue = data['C$i'] ?? data['Ch$i'] ?? 0;
          rcChannels.add((channelValue as num).toInt());
        }
        partial['rcOutputChannels'] = rcChannels;
        break;
      case 'CURR':
        // 电流数据（可能比BAT更详细，参考MP源码）
        partial['currentBattery'] =
            ((data['Curr'] ?? data['Cur'] ?? 0.0) * 100).toInt(); // 转换为cA
        if (data.containsKey('CurrTot')) {
          partial['currentTotal'] = data['CurrTot'];
        }
        break;
      case 'POWR':
        // 功率数据（参考MP源码）
        partial['power'] = data['Powr'] ?? data['Power'] ?? 0.0;
        partial['energy'] = data['Enrg'] ?? data['Energy'] ?? 0.0;
        break;
      case 'RATE':
        // 角速度数据（参考MP源码，可能比从IMU计算更准确）
        partial['rollSpeed'] =
            data['R'] ?? data['Roll'] ?? data['RollRate'] ?? 0.0;
        partial['pitchSpeed'] =
            data['P'] ?? data['Pitch'] ?? data['PitchRate'] ?? 0.0;
        partial['yawSpeed'] =
            data['Y'] ?? data['Yaw'] ?? data['YawRate'] ?? 0.0;
        // 期望角速度
        if (data.containsKey('DR')) {
          partial['desiredRollRate'] = data['DR'];
        }
        if (data.containsKey('DP')) {
          partial['desiredPitchRate'] = data['DP'];
        }
        if (data.containsKey('DY')) {
          partial['desiredYawRate'] = data['DY'];
        }
        break;
    }

    return partial;
  }
}

/// DataFlash条目集合
/// 用于将多个DataFlashEntry合并为一个FlightLogEntry
/// 使用最近邻匹配算法实现GPS和ATT消息的精确对齐
class DataFlashEntryCollection {
  // 分别存储不同类型的消息，按时间戳排序
  final List<DataFlashEntryModel> _gpsEntries = [];
  final List<DataFlashEntryModel> _posEntries = [];
  final List<DataFlashEntryModel> _attEntries = [];
  final List<DataFlashEntryModel> _batEntries = [];
  final List<DataFlashEntryModel> _barEntries = [];
  final List<DataFlashEntryModel> _modeEntries = [];
  final List<DataFlashEntryModel> _imuEntries = []; // IMU数据
  final List<DataFlashEntryModel> _magEntries = []; // 罗盘数据
  final List<DataFlashEntryModel> _ctunEntries = []; // 控制调参数据
  final List<DataFlashEntryModel> _ntunEntries = []; // 导航调参数据（NTUN/PSC）
  final List<DataFlashEntryModel> _rcinEntries = []; // 遥控输入
  final List<DataFlashEntryModel> _rcouEntries = []; // 遥控输出
  final List<DataFlashEntryModel> _currEntries = []; // 电流数据
  final List<DataFlashEntryModel> _powrEntries = []; // 功率数据
  final List<DataFlashEntryModel> _rateEntries = []; // 角速度数据（RATE消息）
  final List<DataFlashEntryModel> _parmEntries =
      []; // 参数（PARM），用于检测机型 FRAME_CLASS→多旋翼

  int _debugCount = 0; // 调试计数器
  int _manualDebugCount = 0; // MANUAL模式调试计数器

  /// 从 PARM 消息推断 MAV_TYPE：存在 FRAME_CLASS 为多旋翼(2)，否则为固定翼(1)
  /// 兼容 'Name' / 'name' 等字段名（不同解析器可能大小写不同）
  int _detectMavTypeFromParms() {
    const kFrameClass = 'FRAME_CLASS';
    for (final e in _parmEntries) {
      final name = e.data['Name'] ?? e.data['name'];
      final s = name?.toString().trim();
      if (s == kFrameClass) {
        return 2; // 多旋翼（ArduCopter）
      }
    }
    return 1; // 固定翼（ArduPlane，无 FRAME_CLASS）
  }

  /// 添加条目
  void addEntry(DataFlashEntryModel entry) {
    switch (entry.messageType) {
      case 'GPS':
        _gpsEntries.add(entry);
        break;
      case 'POS':
        _posEntries.add(entry);
        break;
      case 'ATT':
        _attEntries.add(entry);
        break;
      case 'BAT':
        _batEntries.add(entry);
        break;
      case 'BAR':
      case 'BARO':
        _barEntries.add(entry);
        break;
      case 'MODE':
        _modeEntries.add(entry);
        break;
      case 'IMU':
      case 'IMU2':
        _imuEntries.add(entry);
        break;
      case 'MAG':
        _magEntries.add(entry);
        break;
      case 'CTUN':
        _ctunEntries.add(entry);
        break;
      case 'NTUN':
      case 'PSC':
        _ntunEntries.add(entry);
        break;
      case 'RCIN':
        _rcinEntries.add(entry);
        break;
      case 'RCOU':
        _rcouEntries.add(entry);
        break;
      case 'CURR':
        _currEntries.add(entry);
        break;
      case 'POWR':
        _powrEntries.add(entry);
        break;
      case 'RATE':
        _rateEntries.add(entry);
        break;
      case 'PARM':
        _parmEntries.add(entry);
        break;
    }
  }

  /// 在排序列表中查找最接近时间戳的条目
  /// 使用二分查找提高效率
  DataFlashEntryModel? _findNearestEntry(
      List<DataFlashEntryModel> entries, int targetTimestamp,
      {int maxTimeDiff = 100000}) {
    if (entries.isEmpty) return null;

    // 二分查找
    int left = 0;
    int right = entries.length - 1;
    int closestIndex = 0;
    int minDiff = (entries[0].timestamp - targetTimestamp).abs();

    while (left <= right) {
      int mid = (left + right) ~/ 2;
      int diff = (entries[mid].timestamp - targetTimestamp).abs();

      if (diff < minDiff) {
        minDiff = diff;
        closestIndex = mid;
      }

      if (entries[mid].timestamp < targetTimestamp) {
        left = mid + 1;
      } else {
        right = mid - 1;
      }
    }

    // 检查时间差是否在允许范围内（默认100ms）
    if (minDiff <= maxTimeDiff) {
      return entries[closestIndex];
    }

    return null;
  }

  /// 转换为FlightLogEntry列表
  /// 使用最近邻匹配算法，以姿态/融合位置消息为基准，避免只按低频 GPS 抽稀回放数据
  List<FlightLogEntry> toFlightLogEntries() {
    // 保存上一个有效的飞行模式和模式值，用于填充没有MODE消息的记录（参考MP的实现）
    String lastFlightMode = '';
    int lastModeValue = 0;
    final flightEntries = <FlightLogEntry>[];

    // 按时间戳排序所有消息列表
    _gpsEntries.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    _posEntries.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    _attEntries.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    _batEntries.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    _barEntries.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    _modeEntries.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    _imuEntries.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    _magEntries.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    _ctunEntries.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    _ntunEntries.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    _rcinEntries.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    _rcouEntries.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    _currEntries.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    _powrEntries.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    _rateEntries.sort((a, b) => a.timestamp.compareTo(b.timestamp));

    // 统计信息
    final gpsCount = _gpsEntries.length;
    final posCount = _posEntries.length;
    final attCount = _attEntries.length;
    int validGpsCount = 0;

    // 用于跟踪最后一个有效的GPS位置（用于填充无效GPS数据）
    double? lastValidLat;
    double? lastValidLon;

    // 从 PARM 推断机型：FRAME_CLASS 存在→多旋翼(2)，否则→固定翼(1)
    final detectedMavType = _detectMavTypeFromParms();

    // 如果没有可形成回放时间轴的消息，直接返回。
    if (_attEntries.isEmpty && _posEntries.isEmpty && _gpsEntries.isEmpty) {
      debugPrint('⚠️ [DataFlashEntryCollection] 没有ATT、POS或GPS消息');
      return flightEntries;
    }

    // 确定基准时间戳列表：优先使用 ATT 保留姿态回放密度；无 ATT 时用 POS，再无则回退 GPS。
    final List<DataFlashEntryModel> baseEntries = _attEntries.isNotEmpty
        ? _attEntries
        : (_posEntries.isNotEmpty ? _posEntries : _gpsEntries);

    // 为每个基准消息找到对应的其他类型消息
    for (final baseEntry in baseEntries) {
      final baseTimestamp = baseEntry.timestamp;

      // 查找最接近的其他类型消息（允许最大100ms的时间差）
      final gpsEntry = baseEntry.messageType == 'GPS'
          ? baseEntry
          : _findNearestEntry(_gpsEntries, baseTimestamp,
              maxTimeDiff: 150000); // 150ms，兼容GPS低频日志
      final posEntry = baseEntry.messageType == 'POS'
          ? baseEntry
          : _findNearestEntry(_posEntries, baseTimestamp,
              maxTimeDiff: 100000); // 100ms
      final attEntry = baseEntry.messageType == 'ATT'
          ? baseEntry
          : _findNearestEntry(_attEntries, baseTimestamp,
              maxTimeDiff: 100000); // 100ms

      final batEntry = _findNearestEntry(_batEntries, baseTimestamp,
          maxTimeDiff: 500000); // 500ms
      final barEntry = _findNearestEntry(_barEntries, baseTimestamp,
          maxTimeDiff: 500000); // 500ms
      final modeEntry = _findNearestEntry(_modeEntries, baseTimestamp,
          maxTimeDiff: 1000000); // 1s
      final imuEntry = _findNearestEntry(_imuEntries, baseTimestamp,
          maxTimeDiff: 100000); // 100ms
      final magEntry = _findNearestEntry(_magEntries, baseTimestamp,
          maxTimeDiff: 100000); // 100ms
      final ctunEntry = _findNearestEntry(_ctunEntries, baseTimestamp,
          maxTimeDiff: 100000); // 100ms
      final ntunEntry = _findNearestEntry(_ntunEntries, baseTimestamp,
          maxTimeDiff: 100000); // 100ms
      final rcinEntry = _findNearestEntry(_rcinEntries, baseTimestamp,
          maxTimeDiff: 100000); // 100ms
      final rcouEntry = _findNearestEntry(_rcouEntries, baseTimestamp,
          maxTimeDiff: 100000); // 100ms
      final currEntry = _findNearestEntry(_currEntries, baseTimestamp,
          maxTimeDiff: 500000); // 500ms
      final powrEntry = _findNearestEntry(_powrEntries, baseTimestamp,
          maxTimeDiff: 500000); // 500ms
      final rateEntry = _findNearestEntry(_rateEntries, baseTimestamp,
          maxTimeDiff: 100000); // 100ms

      // 合并消息
      final List<DataFlashEntryModel> matchedEntries = [baseEntry];
      if (gpsEntry != null && baseEntry.messageType != 'GPS') {
        matchedEntries.add(gpsEntry);
      }
      if (posEntry != null && baseEntry.messageType != 'POS') {
        matchedEntries.add(posEntry);
      }
      if (attEntry != null && baseEntry.messageType != 'ATT') {
        matchedEntries.add(attEntry);
      }
      if (batEntry != null) matchedEntries.add(batEntry);
      if (barEntry != null) matchedEntries.add(barEntry);
      if (modeEntry != null) matchedEntries.add(modeEntry);
      if (imuEntry != null) matchedEntries.add(imuEntry);
      if (magEntry != null) matchedEntries.add(magEntry);
      if (ctunEntry != null) matchedEntries.add(ctunEntry);
      if (ntunEntry != null) matchedEntries.add(ntunEntry);
      if (rcinEntry != null) matchedEntries.add(rcinEntry);
      if (rcouEntry != null) matchedEntries.add(rcouEntry);
      if (currEntry != null) matchedEntries.add(currEntry);
      if (powrEntry != null) matchedEntries.add(powrEntry);
      if (rateEntry != null) matchedEntries.add(rateEntry);

      // 合并为FlightLogEntry（传递上一个有效的模式值与机型，参考MP的实现）
      final merged = _mergeEntries(
          matchedEntries, lastModeValue, lastFlightMode, detectedMavType);
      if (merged != null) {
        // 如果找到了新的MODE消息，更新保留的模式值
        if (modeEntry != null && merged.flightMode.isNotEmpty) {
          lastFlightMode = merged.flightMode;
          final modeData = modeEntry.toPartialFlightLogData();
          final currentModeValue = ((modeData['mode'] ?? 0) as num).toInt();
          if (currentModeValue != 0 || modeData.isNotEmpty) {
            lastModeValue = currentModeValue;
          }
        } else if (merged.flightMode.isNotEmpty) {
          // 使用当前记录的飞行模式更新保留值
          lastFlightMode = merged.flightMode;
        }

        // 如果GPS无效，尝试使用最后一个有效位置
        if (merged.latitude == 0.0 && merged.longitude == 0.0) {
          if (lastValidLat != null && lastValidLon != null) {
            // 使用最后一个有效位置（创建一个新的FlightLogEntry）
            flightEntries.add(FlightLogEntry(
              timestamp: merged.timestamp,
              roll: merged.roll,
              pitch: merged.pitch,
              yaw: merged.yaw,
              quaternionW: merged.quaternionW,
              quaternionX: merged.quaternionX,
              quaternionY: merged.quaternionY,
              quaternionZ: merged.quaternionZ,
              latitude: lastValidLat,
              longitude: lastValidLon,
              altitude: merged.altitude,
              relativeAltitude: merged.relativeAltitude,
              groundSpeed: merged.groundSpeed,
              airSpeed: merged.airSpeed,
              vx: merged.vx,
              vy: merged.vy,
              vz: merged.vz,
              gpsFixType: merged.gpsFixType,
              satellitesVisible: merged.satellitesVisible,
              gpsEph: merged.gpsEph,
              gpsEpv: merged.gpsEpv,
              courseOverGround: merged.courseOverGround,
              voltageBattery: merged.voltageBattery,
              currentBattery: merged.currentBattery,
              batteryRemaining: merged.batteryRemaining,
              load: merged.load,
              systemId: merged.systemId,
              componentId: merged.componentId,
              systemStatus: merged.systemStatus,
              baseMode: merged.baseMode,
              customMode: merged.customMode,
              flightMode: merged.flightMode, // 已在_mergeEntries中处理保留模式逻辑
              autopilotType: merged.autopilotType,
              mavType: merged.mavType,
              rssi: merged.rssi,
              heading: merged.heading,
              rollSpeed: merged.rollSpeed,
              pitchSpeed: merged.pitchSpeed,
              yawSpeed: merged.yawSpeed,
              localX: merged.localX,
              localY: merged.localY,
              localZ: merged.localZ,
              localVx: merged.localVx,
              localVy: merged.localVy,
              localVz: merged.localVz,
              // IMU数据
              accX: merged.accX,
              accY: merged.accY,
              accZ: merged.accZ,
              gyrX: merged.gyrX,
              gyrY: merged.gyrY,
              gyrZ: merged.gyrZ,
              // 罗盘数据
              magX: merged.magX,
              magY: merged.magY,
              magZ: merged.magZ,
              // 控制调参数据
              navRoll: merged.navRoll,
              navPitch: merged.navPitch,
              throttleOut: merged.throttleOut,
              throttleIn: merged.throttleIn,
              baroAlt: merged.baroAlt,
              sonarAlt: merged.sonarAlt,
              // 导航调参数据
              navDistance: merged.navDistance,
              navBearing: merged.navBearing,
              targetBearing: merged.targetBearing,
              altitudeError: merged.altitudeError,
              crosstrackError: merged.crosstrackError,
              airspeedError: merged.airspeedError,
              targetLatitude: merged.targetLatitude,
              targetLongitude: merged.targetLongitude,
              targetAltitude: merged.targetAltitude,
              targetAirspeed: merged.targetAirspeed,
              // 遥控输入/输出
              rcInputChannels: merged.rcInputChannels,
              rcOutputChannels: merged.rcOutputChannels,
              // 功率数据
              power: merged.power,
              energy: merged.energy,
              // 气压数据
              pressure: merged.pressure,
              temperature: merged.temperature,
            ));
          } else {
            // 如果没有有效位置，仍然添加条目（用于显示姿态等）
            flightEntries.add(merged);
          }
        } else {
          // GPS有效，更新最后有效位置
          lastValidLat = merged.latitude;
          lastValidLon = merged.longitude;
          validGpsCount++;
          flightEntries.add(merged);
        }
      }
    }

    // 输出统计信息
    debugPrint(
        '📊 [DataFlashEntryCollection] 统计: GPS消息=$gpsCount, POS消息=$posCount, ATT消息=$attCount, 有效定位条目=$validGpsCount, 总条目=${flightEntries.length}');

    return flightEntries;
  }

  /// 合并多个DataFlashEntry为一个FlightLogEntry
  /// [detectedMavType] 从 PARM FRAME_CLASS 推断：1=固定翼，2=多旋翼
  FlightLogEntry? _mergeEntries(
    List<DataFlashEntryModel> entries, [
    int lastModeValue = 0,
    String lastFlightMode = '',
    int detectedMavType = 1,
  ]) {
    if (entries.isEmpty) return null;

    // 第一条始终是外层选择的回放基准，保留 ATT/POS 的高频时间轴。
    final baseEntry = entries.first;

    // 提取各种数据
    final gpsModel = _getEntryData(entries, 'GPS');
    final posModel = _getEntryData(entries, 'POS');
    final attModel = _getEntryData(entries, 'ATT');

    // 调试：输出GPS数据的字段（仅前5条）
    if (gpsModel != null && gpsModel.data.isNotEmpty && _debugCount < 5) {
      debugPrint(
          '🔍 [DataFlashEntryCollection] GPS数据字段 (${_debugCount + 1}): ${gpsModel.data.keys.join(", ")}');
      debugPrint(
          '   时间戳: ${baseEntry.timestamp}微秒 (${baseEntry.timestamp ~/ 1000}毫秒)');
      if (gpsModel.data.containsKey('Lat')) {
        debugPrint('   Lat: ${gpsModel.data['Lat']}');
      }
      if (gpsModel.data.containsKey('Lng')) {
        debugPrint('   Lng: ${gpsModel.data['Lng']}');
      }
      if (gpsModel.data.containsKey('Status')) {
        debugPrint('   Status: ${gpsModel.data['Status']}');
      }
      if (gpsModel.data.containsKey('NSats')) {
        debugPrint('   NSats: ${gpsModel.data['NSats']}');
      }
      _debugCount++;
    }

    final gpsData = gpsModel?.toPartialFlightLogData() ?? {};
    final posData = posModel?.toPartialFlightLogData() ?? {};
    final attData = attModel?.toPartialFlightLogData() ?? {};
    final batData =
        _getEntryData(entries, 'BAT')?.toPartialFlightLogData() ?? {};
    // IMU数据（支持IMU和IMU2）
    Map<String, dynamic> imuData = {};
    try {
      final imuEntry =
          _getEntryData(entries, 'IMU') ?? _getEntryData(entries, 'IMU2');
      if (imuEntry != null) {
        imuData = imuEntry.toPartialFlightLogData();
      }
    } catch (e) {
      debugPrint('⚠️ [DataFlashEntryCollection] 解析IMU数据时出错: $e');
      imuData = {};
    }

    // 罗盘数据
    Map<String, dynamic> magData = {};
    try {
      final magEntry = _getEntryData(entries, 'MAG');
      if (magEntry != null) {
        magData = magEntry.toPartialFlightLogData();
      }
    } catch (e) {
      debugPrint('⚠️ [DataFlashEntryCollection] 解析MAG数据时出错: $e');
      magData = {};
    }
    final barData = _getEntryData(entries, 'BAR')?.toPartialFlightLogData() ??
        _getEntryData(entries, 'BARO')?.toPartialFlightLogData() ??
        {};
    final modeEntry = _getEntryData(entries, 'MODE');
    final modeData = modeEntry?.toPartialFlightLogData() ?? {};
    // 控制调参数据（CTUN）
    final ctunData =
        _getEntryData(entries, 'CTUN')?.toPartialFlightLogData() ?? {};
    // 导航调参数据（NTUN/PSC）
    final ntunData =
        (_getEntryData(entries, 'NTUN') ?? _getEntryData(entries, 'PSC'))
                ?.toPartialFlightLogData() ??
            {};
    // 遥控输入/输出
    final rcinData =
        _getEntryData(entries, 'RCIN')?.toPartialFlightLogData() ?? {};
    final rcouData =
        _getEntryData(entries, 'RCOU')?.toPartialFlightLogData() ?? {};
    // 电流数据（CURR，可能比BAT更详细）
    final currData =
        _getEntryData(entries, 'CURR')?.toPartialFlightLogData() ?? {};
    // 功率数据（POWR）
    final powrData =
        _getEntryData(entries, 'POWR')?.toPartialFlightLogData() ?? {};
    // 角速度数据（RATE，可能比从IMU计算更准确）
    final rateData =
        _getEntryData(entries, 'RATE')?.toPartialFlightLogData() ?? {};

    // 调试MODE数据（仅前5条）
    if (modeEntry != null && _debugCount < 5) {
      debugPrint(
          '🔍 [DataFlashEntryCollection] MODE数据 (${_debugCount + 1}): mode=${modeData['mode']}, 原始数据=${modeEntry.data}');
    }

    // 验证GPS数据有效性
    final gpsLatitude = _safeGetDouble(gpsData['latitude']);
    final gpsLongitude = _safeGetDouble(gpsData['longitude']);
    final posLatitude = _safeGetDouble(posData['latitude']);
    final posLongitude = _safeGetDouble(posData['longitude']);
    final gpsFixType = gpsData['gpsFixType'] ?? 0;
    final satellitesVisible = gpsData['satellitesVisible'] ?? 0;

    // 获取HDop值（水平精度因子），越小越好，通常<2.0表示良好
    double? hdop;
    final hdopValue = gpsData['HDop'];
    if (hdopValue != null) {
      if (hdopValue is String) {
        // HDop可能是字符串（char[4]），尝试解析
        hdop = double.tryParse(hdopValue.trim());
      } else if (hdopValue is num) {
        hdop = hdopValue.toDouble();
      }
    }

    // 改进GPS有效性检查（参考Mission Planner的实现）：
    // 1. 坐标必须在有效范围内（纬度 -90到90，经度 -180到180）
    // 2. 坐标不能为0（除非是特殊的测试位置，但通常不会在0,0）
    // 3. GPS锁定状态：至少2D锁定（fixType >= 2）或至少有足够的卫星数（>= 4）
    // 4. HDop值应该合理（如果存在）：通常 < 5.0 表示可用，< 2.0 表示良好
    final hasValidGpsCoordinates =
        _hasValidCoordinates(gpsLatitude, gpsLongitude);
    final hasValidPosCoordinates =
        _hasValidCoordinates(posLatitude, posLongitude);

    // GPS锁定状态检查：
    // 0 = 无锁定
    // 1 = 无锁定但可用（时间同步）
    // 2 = 2D锁定（需要至少3-4颗卫星）
    // 3 = 3D锁定（需要至少4颗卫星）
    final hasGpsLock =
        gpsFixType >= 2 || (gpsFixType >= 1 && satellitesVisible >= 4);

    // HDop检查（如果存在）：< 5.0 表示精度可用
    final hasGoodHdop = hdop == null || hdop < 5.0;

    // 综合判断：坐标有效 && (GPS锁定 || 足够的卫星) && HDop合理（如果存在）
    final isValidGps = hasValidGpsCoordinates &&
        (hasGpsLock || satellitesVisible >= 4) &&
        hasGoodHdop &&
        satellitesVisible >= 3; // 至少3颗卫星
    final hasReplayPosition = isValidGps || hasValidPosCoordinates;
    final latitude = hasValidPosCoordinates ? posLatitude : gpsLatitude;
    final longitude = hasValidPosCoordinates ? posLongitude : gpsLongitude;

    // 调试：如果GPS无效，输出详细信息
    if (gpsModel != null &&
        !isValidGps &&
        gpsModel.data.isNotEmpty &&
        _debugCount < 10) {
      debugPrint(
          '⚠️ [DataFlashEntryCollection] GPS数据无效: Lat=$gpsLatitude, Lng=$gpsLongitude, FixType=$gpsFixType, NSats=$satellitesVisible, HDop=$hdop');
      debugPrint(
          '   有效性检查: hasValidGpsCoords=$hasValidGpsCoordinates, hasValidPosCoords=$hasValidPosCoordinates, hasGpsLock=$hasGpsLock, hasGoodHdop=$hasGoodHdop, sats>=3=${satellitesVisible >= 3}');
    }

    // 如果没有有效的GPS数据，仍然创建条目（用于显示姿态等），但标记GPS为无效
    // 从roll/pitch/yaw计算四元数（简化计算）
    // 注意：DataFlash ATT消息中的Roll/Pitch/Yaw是度数（解析器已从centidegrees转换），需要转换为弧度
    final rollDeg = attData['roll'] ?? 0.0;
    final pitchDeg = attData['pitch'] ?? 0.0;
    final yawDeg = attData['yaw'] ?? 0.0;
    // 转换为弧度（FlightLogEntry使用弧度）
    const double degToRad = 3.141592653589793 / 180.0;
    final roll = rollDeg * degToRad;
    final pitch = pitchDeg * degToRad;
    final yaw = yawDeg * degToRad;
    final (qW, qX, qY, qZ) = _eulerToQuaternion(roll, pitch, yaw);

    // 合并数据并创建FlightLogEntry
    // 注意：baseEntry.timestamp是微秒，需要转换为毫秒
    // 但如果时间戳为0或无效，使用第一个条目的时间戳
    final timestampMs = baseEntry.timestamp > 0
        ? baseEntry.timestamp ~/ 1000
        : (entries.first.timestamp > 0 ? entries.first.timestamp ~/ 1000 : 0);

    // 如果GPS无效，使用0.0（地图会检查并处理）
    return FlightLogEntry(
      timestamp: timestampMs, // 转换为毫秒
      roll: roll,
      pitch: pitch,
      yaw: yaw,
      quaternionW: qW,
      quaternionX: qX,
      quaternionY: qY,
      quaternionZ: qZ,
      latitude: hasReplayPosition ? latitude : 0.0,
      longitude: hasReplayPosition ? longitude : 0.0,
      altitude: posData['altitude'] ??
          gpsData['altitude'] ??
          barData['altitude'] ??
          0.0,
      relativeAltitude: posData['relativeAltitude'] ??
          barData['altitude'] ??
          gpsData['altitude'] ??
          0.0,
      groundSpeed: gpsData['groundSpeed'] ?? 0.0,
      airSpeed: 0.0,
      vx: 0.0,
      vy: 0.0,
      vz: 0.0,
      gpsFixType: isValidGps ? (gpsData['gpsFixType'] ?? 0) : 0,
      satellitesVisible: isValidGps ? (gpsData['satellitesVisible'] ?? 0) : 0,
      gpsEph: hdop ?? 0.0, // 将HDop映射到gpsEph（水平精度）
      gpsEpv: 0.0, // 垂直精度因子通常不在GPS消息中
      courseOverGround: gpsData['courseOverGround'] ?? 0.0,
      voltageBattery: batData['voltageBattery'] ?? 0,
      currentBattery: currData['currentBattery'] ??
          batData['currentBattery'] ??
          0, // 优先使用CURR数据
      batteryRemaining: 0,
      load: 0,
      systemId: 1,
      componentId: 1,
      systemStatus: 0,
      // 获取飞行模式：如果modeData为空（没有MODE消息），使用上一个有效的模式值（参考MP的实现）
      // 这样即使MODE消息不频繁，也能保持飞行模式的一致性
      baseMode: modeEntry != null
          ? ((modeData['mode'] ?? 0) as num).toInt()
          : lastModeValue, // 如果没有MODE消息，使用上一个有效的模式值
      customMode: 0,
      flightMode: modeEntry != null
          ? _getFlightModeName(
              ((modeData['mode'] ?? 0) as num).toInt(), modeData,
              mavType: detectedMavType)
          : (lastFlightMode.isNotEmpty ? lastFlightMode : ''),
      autopilotType: 3, // ArduPilot
      mavType: detectedMavType, // 从 PARM FRAME_CLASS 推断：1=固定翼，2=多旋翼
      rssi: 0,
      heading: ((gpsData['courseOverGround'] ?? 0.0) * 100).toInt(), // 转换为cdeg
      // 角速度（优先使用RATE消息，否则使用0.0）
      rollSpeed: rateData['rollSpeed'] != null
          ? (rateData['rollSpeed'] as num).toDouble()
          : 0.0,
      pitchSpeed: rateData['pitchSpeed'] != null
          ? (rateData['pitchSpeed'] as num).toDouble()
          : 0.0,
      yawSpeed: rateData['yawSpeed'] != null
          ? (rateData['yawSpeed'] as num).toDouble()
          : 0.0,
      localX: 0.0,
      localY: 0.0,
      localZ: 0.0,
      localVx: 0.0,
      localVy: 0.0,
      localVz: 0.0,
      // IMU数据（从IMU消息中提取，安全转换）
      accX: _safeGetDouble(imuData['accX']),
      accY: _safeGetDouble(imuData['accY']),
      accZ: _safeGetDouble(imuData['accZ']),
      gyrX: _safeGetDouble(imuData['gyrX']),
      gyrY: _safeGetDouble(imuData['gyrY']),
      gyrZ: _safeGetDouble(imuData['gyrZ']),
      // 罗盘数据（从MAG消息中提取，安全转换）
      magX: _safeGetDouble(magData['magX']),
      magY: _safeGetDouble(magData['magY']),
      magZ: _safeGetDouble(magData['magZ']),
      // 控制调参数据（从CTUN消息中提取）
      navRoll: _safeGetDouble(ctunData['navRoll']),
      navPitch: _safeGetDouble(ctunData['navPitch']),
      throttleOut: _safeGetDouble(ctunData['throttleOut']),
      throttleIn: _safeGetDouble(ctunData['throttleIn']),
      baroAlt: _safeGetDouble(ctunData['baroAlt']),
      sonarAlt: _safeGetDouble(ctunData['sonarAlt']),
      // 导航调参数据（从NTUN/PSC消息中提取）
      navDistance: _safeGetDouble(ntunData['navDistance']),
      navBearing: _safeGetDouble(ntunData['navBearing']),
      targetBearing: _safeGetDouble(ntunData['targetBearing']),
      altitudeError: _safeGetDouble(ntunData['altitudeError']),
      crosstrackError: _safeGetDouble(ntunData['crosstrackError']),
      airspeedError: _safeGetDouble(ntunData['airspeedError']),
      targetLatitude: _safeGetDouble(ntunData['targetLatitude']),
      targetLongitude: _safeGetDouble(ntunData['targetLongitude']),
      targetAltitude: _safeGetDouble(ntunData['targetAltitude']),
      targetAirspeed: _safeGetDouble(ntunData['targetAirspeed']),
      // 遥控输入/输出（从RCIN/RCOU消息中提取）
      rcInputChannels: rcinData['rcInputChannels'] != null
          ? List<int>.from(rcinData['rcInputChannels'] as List)
          : const [],
      rcOutputChannels: rcouData['rcOutputChannels'] != null
          ? List<int>.from(rcouData['rcOutputChannels'] as List)
          : const [],
      // 功率数据（从POWR消息中提取）
      power: _safeGetDouble(powrData['power']),
      energy: _safeGetDouble(powrData['energy']),
      // 气压数据（从BAR/BARO消息中提取）
      pressure: _safeGetDouble(barData['pressure']),
      temperature: _safeGetDouble(barData['temperature']),
    );
  }

  /// 获取指定类型的条目
  DataFlashEntryModel? _getEntryData(
      List<DataFlashEntryModel> entries, String type) {
    try {
      return entries.firstWhere((e) => e.messageType == type);
    } catch (e) {
      return null;
    }
  }

  /// 安全地将值转换为double
  double _safeGetDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is num) return value.toDouble();
    try {
      return double.parse(value.toString());
    } catch (e) {
      return 0.0;
    }
  }

  bool _hasValidCoordinates(double latitude, double longitude) {
    return latitude >= -90 &&
        latitude <= 90 &&
        longitude >= -180 &&
        longitude <= 180 &&
        (latitude.abs() > 0.0001 && longitude.abs() > 0.0001);
  }

  /// 欧拉角转四元数（简化版本）
  (double, double, double, double) _eulerToQuaternion(
      double roll, double pitch, double yaw) {
    final cy = math.cos(yaw * 0.5);
    final sy = math.sin(yaw * 0.5);
    final cp = math.cos(pitch * 0.5);
    final sp = math.sin(pitch * 0.5);
    final cr = math.cos(roll * 0.5);
    final sr = math.sin(roll * 0.5);

    final w = cr * cp * cy + sr * sp * sy;
    final x = sr * cp * cy - cr * sp * sy;
    final y = cr * sp * cy + sr * cp * sy;
    final z = cr * cp * sy - sr * sp * cy;

    return (w, x, y, z);
  }

  /// 获取飞行模式名称（参考MP源码，支持所有固件类型）
  /// 根据MAV_TYPE选择正确的模式映射表
  String _getFlightModeName(int mode, Map<String, dynamic> modeData,
      {int? mavType}) {
    // 调试：如果mode为0且modeData不为空，可能表示数据缺失
    if (mode == 0 && modeData.isNotEmpty && modeData['mode'] == null) {
      debugPrint(
          '⚠️ [DataFlashEntryCollection] MODE消息存在但mode字段缺失，原始数据: $modeData');
    }

    // 如果没有MODE消息（mode为0且modeData为空），返回空字符串而不是MANUAL
    if (mode == 0 && modeData.isEmpty) {
      return ''; // 返回空字符串，表示模式未知
    }

    // 根据MAV_TYPE选择正确的模式映射表（参考MP源码）
    // mavType 为 0 或 null 表示未知，默认按固定翼（Plane）解析，避免固定翼日志被误用多旋翼/车映射
    Map<int, String> modeNames;

    if (mavType != null && mavType != 0) {
      // 根据MAV_TYPE选择映射表
      switch (mavType) {
        case 1: // MAV_TYPE_FIXED_WING (Plane)
          modeNames = _getPlaneModeNames();
          break;
        case 2: // MAV_TYPE_QUADROTOR (Copter)
          modeNames = _getCopterModeNames();
          break;
        case 3: // MAV_TYPE_COAXIAL (Coaxial Helicopter)
        case 4: // MAV_TYPE_HELICOPTER
          modeNames = _getHelicopterModeNames();
          break;
        case 5: // MAV_TYPE_ROVER
        case 10: // MAV_TYPE_GROUND_ROVER
        case 11: // MAV_TYPE_SURFACE_BOAT
          modeNames = _getRoverModeNames();
          break;
        default:
          modeNames = _getPlaneModeNames();
          break;
      }
    } else {
      // 没有MAV_TYPE信息（mavType 为 0 或 null），尝试智能推断
      // 固定翼/垂起日志较常见，且易被误用多旋翼映射（如 17→BRAKE），故未知时默认按固定翼解析
      if (mode == 3) {
        // mode=3 在 Copter 为 AUTO，在 Plane 为 TRAINING，仅 Copter 有 3
        modeNames = _getCopterModeNames();
      } else if (mode == 11 && modeData.isEmpty) {
        // mode=11 在 Copter 为 DRIFT，在 Plane 为 RTL，无法单值区分时用固定翼
        modeNames = _getPlaneModeNames();
      } else {
        // 默认使用固定翼（Plane）模式表，避免固定翼日志显示 BRAKE 等车/多旋翼模式
        modeNames = _getPlaneModeNames();
      }
    }

    final modeName = modeNames[mode] ?? 'UNKNOWN($mode)';

    // 调试：如果确实匹配到模式，记录一次
    if (mode == 0 && modeName != 'UNKNOWN(0)' && modeData.isNotEmpty) {
      // 只在第一次出现时打印
      if (_manualDebugCount < 3) {
        debugPrint(
            '📝 [DataFlashEntryCollection] 检测到模式 (mode=$mode, name=$modeName), 原始数据: $modeData, MAV_TYPE: $mavType');
        _manualDebugCount++;
      }
    }

    return modeName;
  }

  /// 获取固定翼（Plane）模式映射表（参考MP源码）
  static Map<int, String> _getPlaneModeNames() {
    return {
      0: 'MANUAL',
      1: 'CIRCLE',
      2: 'STABILIZE',
      3: 'TRAINING',
      4: 'ACRO',
      5: 'FBWA', // FLY_BY_WIRE_A
      6: 'FBWB', // FLY_BY_WIRE_B
      7: 'CRUISE',
      8: 'AUTOTUNE',
      10: 'AUTO',
      11: 'RTL',
      12: 'LOITER',
      13: 'TAKEOFF',
      14: 'AVOID_ADSB',
      15: 'GUIDED',
      16: 'INITIALISING',
      17: 'QSTABILIZE',
      18: 'QHOVER',
      19: 'QLOITER',
      20: 'QLAND',
      21: 'QRTL',
      22: 'QAUTOTUNE',
      23: 'QACRO',
      24: 'THERMAL',
      25: 'LOITER_ALT_QLAND',
      26: 'AUTOLAND',
    };
  }

  /// 获取多旋翼（Copter）模式映射表（参考MP源码）
  static Map<int, String> _getCopterModeNames() {
    return {
      0: 'STABILIZE',
      1: 'ACRO',
      2: 'ALT_HOLD',
      3: 'AUTO',
      4: 'GUIDED',
      5: 'LOITER',
      6: 'RTL',
      7: 'CIRCLE',
      9: 'LAND',
      11: 'DRIFT',
      13: 'SPORT',
      14: 'FLIP',
      15: 'AUTOTUNE',
      16: 'POSHOLD',
      17: 'BRAKE',
      18: 'THROW',
      19: 'AVOID_ADSB',
      20: 'GUIDED_NOGPS',
      21: 'SMART_RTL',
    };
  }

  /// 获取直升机（Helicopter）模式映射表（参考MP源码）
  static Map<int, String> _getHelicopterModeNames() {
    return {
      0: 'STABILIZE',
      1: 'ACRO',
      2: 'ALT_HOLD',
      3: 'AUTO',
      4: 'GUIDED',
      5: 'LOITER',
      6: 'RTL',
      7: 'CIRCLE',
      9: 'LAND',
      15: 'AUTOTUNE',
      16: 'POSHOLD',
      17: 'BRAKE',
      18: 'THROW',
      19: 'AVOID_ADSB',
      20: 'GUIDED_NOGPS',
      21: 'SMART_RTL',
    };
  }

  /// 获取ROVER模式映射表（参考MP源码）
  static Map<int, String> _getRoverModeNames() {
    return {
      0: 'MANUAL',
      1: 'ACRO',
      2: 'STEERING',
      3: 'HOLD',
      10: 'AUTO',
      11: 'RTL',
      12: 'SMART_RTL',
      15: 'GUIDED',
      16: 'INITIALISING',
    };
  }
}
