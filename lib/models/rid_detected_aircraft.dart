/// 观测来源（广播路径）。
enum RidObservationSource {
  ble,
  wifiBeacon,
  wifiNan,
}

/// ASTM F3411 / opendroneid-core-c [ODID_idtype]。
abstract final class RidOdidIdType {
  static const int none = 0;
  static const int serialNumber = 1;
  static const int caaRegistrationId = 2;
  static const int utmAssignedUuid = 3;
  static const int specificSessionId = 4;
}

/// 单条 Basic ID 槽位（对齐 ODID_UAS_Data.BasicID[2]）。
class RidBasicIdSlot {
  const RidBasicIdSlot({required this.idType, required this.uasId});

  final int idType;
  final String uasId;

  @override
  bool operator ==(Object other) =>
      other is RidBasicIdSlot && other.idType == idType && other.uasId == uasId;

  @override
  int get hashCode => Object.hash(idType, uasId);
}

/// 单次解码得到的附近航空器快照（可多消息合并）。
class RidDetectedAircraft {
  const RidDetectedAircraft({
    required this.source,
    this.sourceMask,
    required this.lastSeen,
    this.deviceKey,
    this.basicId1,
    this.basicId2,
    this.uaType,
    this.latitude,
    this.longitude,
    this.status,
    this.directionDeg,
    this.altitudeGeoM,
    this.heightM,
    this.operatorLatitude,
    this.operatorLongitude,
    this.operatorLocationType,
    this.operatorAltitudeGeoM,
    this.operatorIdText,
    this.rssi,
    this.bssid,
  });

  /// 出现过的射频路径位掩码；为 null 时由 [source] 推导。
  final int? sourceMask;

  final RidObservationSource source;
  final DateTime lastSeen;

  /// BLE 为 MAC 大写；Wi‑Fi 为 BSSID。
  final String? deviceKey;

  /// Basic ID 槽位 1 / 2（receiver-android identification1/2）。
  final RidBasicIdSlot? basicId1;
  final RidBasicIdSlot? basicId2;

  final int? uaType;
  final double? latitude;
  final double? longitude;
  final int? status;
  final double? directionDeg;
  final double? altitudeGeoM;
  final double? heightM;
  final double? operatorLatitude;
  final double? operatorLongitude;
  final int? operatorLocationType;
  final double? operatorAltitudeGeoM;
  final String? operatorIdText;
  final int? rssi;
  final String? bssid;

  static const int kMaskBle = 1;
  static const int kMaskWifiBeacon = 2;
  static const int kMaskWifiNan = 4;

  static int maskForSource(RidObservationSource s) => switch (s) {
        RidObservationSource.ble => kMaskBle,
        RidObservationSource.wifiBeacon => kMaskWifiBeacon,
        RidObservationSource.wifiNan => kMaskWifiNan,
      };

  /// 合并展示用：曾出现在哪些路径上（BLE / Wi‑Fi Beacon / Wi‑Fi NaN）。
  int get observedSourceMask => (sourceMask ?? 0) | maskForSource(source);

  /// 列表 / 地图标题：优先 CAA 注册号，其次 Session/UTM，再序列号。
  String? get displayUasId {
    for (final slot in [basicId1, basicId2]) {
      if (slot != null &&
          slot.idType == RidOdidIdType.caaRegistrationId &&
          slot.uasId.trim().isNotEmpty) {
        return slot.uasId.trim();
      }
    }
    for (final slot in [basicId1, basicId2]) {
      if (slot == null || slot.uasId.trim().isEmpty) continue;
      if (slot.idType == RidOdidIdType.specificSessionId ||
          slot.idType == RidOdidIdType.utmAssignedUuid) {
        return slot.uasId.trim();
      }
    }
    for (final slot in [basicId1, basicId2]) {
      if (slot != null &&
          slot.idType == RidOdidIdType.serialNumber &&
          slot.uasId.trim().isNotEmpty) {
        return slot.uasId.trim();
      }
    }
    for (final slot in [basicId1, basicId2]) {
      if (slot != null && slot.uasId.trim().isNotEmpty) {
        return slot.uasId.trim();
      }
    }
    return null;
  }

  /// 兼容旧字段：等同 [displayUasId]。
  String? get uasId => displayUasId;

  RidBasicIdSlot? get registrationBasicId {
    for (final slot in [basicId1, basicId2]) {
      if (slot != null &&
          slot.idType == RidOdidIdType.caaRegistrationId &&
          slot.uasId.trim().isNotEmpty) {
        return slot;
      }
    }
    return null;
  }

  RidBasicIdSlot? get serialBasicId {
    for (final slot in [basicId1, basicId2]) {
      if (slot != null &&
          slot.idType == RidOdidIdType.serialNumber &&
          slot.uasId.trim().isNotEmpty) {
        return slot;
      }
    }
    return null;
  }

  /// 按 idType 写入 Basic ID 双槽（对齐 receiver-android handleBasicId）。
  static (RidBasicIdSlot?, RidBasicIdSlot?) mergeBasicIdSlotPair(
    RidBasicIdSlot? s1,
    RidBasicIdSlot? s2,
    RidBasicIdSlot incoming,
  ) {
    if (incoming.idType == RidOdidIdType.none ||
        incoming.uasId.trim().isEmpty) {
      return (s1, s2);
    }
    final t1 = s1?.idType ?? RidOdidIdType.none;
    final t2 = s2?.idType ?? RidOdidIdType.none;
    if (t1 == RidOdidIdType.none || t1 == incoming.idType) {
      return (incoming, s2);
    }
    if (t2 == RidOdidIdType.none || t2 == incoming.idType) {
      return (s1, incoming);
    }
    return (s1, s2);
  }

  static (RidBasicIdSlot?, RidBasicIdSlot?) mergeAllBasicIdSlots(
    RidBasicIdSlot? s1,
    RidBasicIdSlot? s2,
    RidBasicIdSlot? a,
    RidBasicIdSlot? b,
  ) {
    var out1 = s1;
    var out2 = s2;
    for (final slot in [a, b]) {
      if (slot == null) continue;
      final merged = mergeBasicIdSlotPair(out1, out2, slot);
      out1 = merged.$1;
      out2 = merged.$2;
    }
    return (out1, out2);
  }

  /// 仅按射频地址区分（含路径前缀，无地址时 fallback）。
  String get radioMergeKey {
    final addr = (deviceKey ?? bssid ?? '').trim().toUpperCase();
    final path = switch (source) {
      RidObservationSource.ble => 'ble',
      RidObservationSource.wifiBeacon => 'wifi',
      RidObservationSource.wifiNan => 'nan',
    };
    if (addr.isEmpty) return 'dev:$path:unknown';
    return 'dev:$path:$addr';
  }

  static bool _validWgs84(double la, double lo) =>
      la >= -90.0 && la <= 90.0 && lo >= -180.0 && lo <= 180.0;

  /// 主地图与列表展示用 WGS84：合法坐标优先；常见 **经纬互易** 时交换再判；仍不合法或缺失时 **(0,0)**，
  /// 与多数地面站在广播无有效 GPS / 解码异常时的占位一致，便于在地图上标出目标。
  (double lat, double lon) get wgs84ForMapDisplay {
    final la = latitude;
    final lo = longitude;
    if (la == null || lo == null || !la.isFinite || !lo.isFinite) {
      return (0.0, 0.0);
    }
    if (la == 0.0 && lo == 0.0) return (0.0, 0.0);
    if (_validWgs84(la, lo)) return (la, lo);
    if (_validWgs84(lo, la)) return (lo, la);
    return (0.0, 0.0);
  }

  /// 稳定主键：始终按射频地址（BLE MAC / BSSID）归并，对齐 receiver-android。
  String get mergeKey {
    final addr = (deviceKey ?? bssid ?? '').trim().toUpperCase();
    if (addr.isNotEmpty) return 'dev:addr:$addr';
    return radioMergeKey;
  }

  RidDetectedAircraft mergePreferNewer(RidDetectedAircraft other) {
    String? pickStr(String? a, String? b) =>
        (b != null && b.isNotEmpty) ? b : a;
    double? pickD(double? a, double? b) => b ?? a;
    int? pickI(int? a, int? b) => b ?? a;

    final basicMerged = mergeAllBasicIdSlots(
      basicId1,
      basicId2,
      other.basicId1,
      other.basicId2,
    );

    return RidDetectedAircraft(
      source: other.lastSeen.isAfter(lastSeen) ? other.source : source,
      sourceMask: observedSourceMask | other.observedSourceMask,
      lastSeen: other.lastSeen.isAfter(lastSeen) ? other.lastSeen : lastSeen,
      deviceKey: pickStr(deviceKey, other.deviceKey),
      basicId1: basicMerged.$1,
      basicId2: basicMerged.$2,
      uaType: pickI(uaType, other.uaType),
      latitude: pickD(latitude, other.latitude),
      longitude: pickD(longitude, other.longitude),
      status: pickI(status, other.status),
      directionDeg: pickD(directionDeg, other.directionDeg),
      altitudeGeoM: pickD(altitudeGeoM, other.altitudeGeoM),
      heightM: pickD(heightM, other.heightM),
      operatorLatitude: pickD(operatorLatitude, other.operatorLatitude),
      operatorLongitude: pickD(operatorLongitude, other.operatorLongitude),
      operatorLocationType:
          pickI(operatorLocationType, other.operatorLocationType),
      operatorAltitudeGeoM:
          pickD(operatorAltitudeGeoM, other.operatorAltitudeGeoM),
      operatorIdText: pickStr(operatorIdText, other.operatorIdText),
      rssi: pickI(rssi, other.rssi) != null
          ? (other.rssi != null && (rssi == null || other.rssi! > rssi!))
              ? other.rssi
              : rssi
          : other.rssi,
      bssid: pickStr(bssid, other.bssid),
    );
  }
}
