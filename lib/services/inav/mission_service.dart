import 'dart:typed_data';

import '../../models/inav/inav_mission_models.dart';
import '../../protocol/msp/msp_frame.dart';
import '../msp/msp_client.dart';
import '../msp/msp_codes.dart';

class InavMissionService {
  final MspClient _client;
  InavMissionService(this._client);

  Future<InavMissionInfo> getInfo() async {
    final resp = await _client.request(
        code: 20,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 1200),
        retries: 2);
    final b = resp.payload;
    // [0]=reserved, [1]=max, [2]=valid, [3]=busy
    final maxWp = b.length > 1 ? b[1] : 0;
    final valid = b.length > 2 ? b[2] : 0;
    final busy = b.length > 3 ? b[3] : 0;
    return InavMissionInfo(
        maxWaypoints: maxWp, validMission: valid, busyPoints: busy);
  }

  Future<List<InavWaypoint>> loadWaypoints(
      {bool loadFromEeprom = false}) async {
    if (loadFromEeprom) {
      await _client.request(
          code: 18,
          payload: Uint8List.fromList(const [0]),
          version: MspProtocolVersion.v2,
          timeout: const Duration(seconds: 2),
          retries: 1);
    }

    final info = await getInfo();
    final list = <InavWaypoint>[];
    for (var id = 1; id <= info.busyPoints; id++) {
      final resp = await _client.request(
          code: 118,
          payload: Uint8List.fromList([id & 0xFF]),
          version: MspProtocolVersion.v2,
          timeout: const Duration(milliseconds: 1200),
          retries: 2);
      list.add(_parseWaypoint(resp.payload));
    }
    return list;
  }

  /// 末航点标志（navigation.h:578 `NAV_WP_FLAG_LAST`）。
  /// 固件只在收到 flag==0xA5 时才把 waypointListValid 置真（navigation.c:5542），
  /// 否则任务在飞控侧被视为「无效」，表现为保存成功但任务不生效。
  static const int _flagLast = 0xA5;

  Future<void> saveWaypoints(List<InavWaypoint> waypoints,
      {bool saveToEeprom = false, bool preserveEndFlags = false}) async {
    if (waypoints.isEmpty) {
      if (saveToEeprom) await _commitMissionToEeprom();
      return;
    }
    for (var i = 0; i < waypoints.length; i++) {
      final isLast = i == waypoints.length - 1;
      final wp = waypoints[i];
      // ① 重新编号 1..N：固件只接受 wpNumber == count+1 或 1（navigation.c:5524），
      //    删除中间点后若不重排，后续航点会被静默拒绝，写回的任务被截断。
      // ② 段末标记：
      //    - 单任务（`preserveEndFlags == false`）：只有最后一条打 0xA5，其余清零。
      //      否则「在已有任务末尾追加」时，原来那条带 0xA5 的航点会留在中间，
      //      固件把它当成任务结束，后半段被丢弃。
      //    - 多任务：保留每段自带的 0xA5（`kInavMissionEndFlag`），只强制最后一条
      //      一定是 0xA5 —— 尾段没有标记时固件会把整条任务判为无效。
      final flag = preserveEndFlags
          ? (isLast ? _flagLast : (wp.endMission == _flagLast ? _flagLast : 0))
          : (isLast ? _flagLast : 0);
      final payload = _encodeWaypoint(wp.copyWith(
        number: i + 1,
        endMission: flag,
      ));
      await _client.request(
          code: 209,
          payload: payload,
          version: MspProtocolVersion.v2,
          timeout: const Duration(milliseconds: 1500),
          retries: 2);
    }
    if (saveToEeprom) {
      await _commitMissionToEeprom();
    }
  }

  /// 把**航点表**落盘：`MSP_WP_MISSION_SAVE`(19)。
  ///
  /// 官方 `mission_control.js:4560` 在 `saveWaypoints` 之后发这条，
  /// 回调里再写 `nav_wp_multi_mission_index`，最后才 `MSP_EEPROM_WRITE`。
  /// 注意 19 只作用于航点表，**不会**把围栏/返航点/FW 进近写进 EEPROM
  /// —— 之前 `commitToEeprom()` 错用了 19，导致围栏改完重启即丢。
  Future<void> saveMissionTable() async {
    await _client.request(
        code: MspCodes.mspWpMissionSave,
        payload: Uint8List.fromList(const [0]),
        version: MspProtocolVersion.v2,
        timeout: const Duration(seconds: 3),
        retries: 1);
  }

  /// 写 EEPROM：`MSP_EEPROM_WRITE`(250)。
  /// 官方 Safehome / Geozone / FW 进近的保存按钮走的都是这一条
  /// （`mission_control.js:3743` `saveGeozones → saveToEeprom → reboot`）。
  Future<void> commitToEeprom() async {
    await _client.request(
        code: MspCodes.mspEepromWrite,
        payload: Uint8List(0),
        version: MspProtocolVersion.v2,
        timeout: const Duration(seconds: 3),
        retries: 1);
  }

  /// 航点「存到 EEPROM」的完整链：19 → 250。
  Future<void> _commitMissionToEeprom() async {
    await saveMissionTable();
    await commitToEeprom();
  }

  InavWaypoint _parseWaypoint(Uint8List payload) {
    final bd = ByteData.sublistView(payload);
    final number = bd.getUint8(0);
    final action = bd.getUint8(1);
    final lat = bd.getInt32(2, Endian.little);
    final lon = bd.getInt32(6, Endian.little);
    final alt = bd.getInt32(10, Endian.little);
    final p1 = bd.getInt16(14, Endian.little);
    final p2 = bd.getInt16(16, Endian.little);
    final p3 = bd.getInt16(18, Endian.little);
    final endMission = bd.getUint8(20);
    return InavWaypoint(
        number: number,
        action: action,
        latE7: lat,
        lonE7: lon,
        altCm: alt,
        p1: p1,
        p2: p2,
        p3: p3,
        endMission: endMission);
  }

  Uint8List _encodeWaypoint(InavWaypoint wp) {
    final b = Uint8List(21);
    final bd = ByteData.sublistView(b);
    bd.setUint8(0, wp.number & 0xFF);
    bd.setUint8(1, wp.action & 0xFF);
    bd.setInt32(2, wp.latE7, Endian.little);
    bd.setInt32(6, wp.lonE7, Endian.little);
    bd.setInt32(10, wp.altCm, Endian.little);
    bd.setInt16(14, wp.p1, Endian.little);
    bd.setInt16(16, wp.p2, Endian.little);
    bd.setInt16(18, wp.p3, Endian.little);
    bd.setUint8(20, wp.endMission & 0xFF);
    return b;
  }

  // ---------------------------------------------------------------------------
  // Safehome（MSP2_INAV_SAFEHOME 0x2038 / MSP2_INAV_SET_SAFEHOME 0x2039）
  // ---------------------------------------------------------------------------

  /// 读当前 GPS 坐标（E7）。Safehome/围栏顶点都靠它「取当前位置」，
  /// 与官方 `mission_control.js` 读 `MSP_RAW_GPS` 的做法一致。
  /// 返回 null 表示没定位（`fix == 0`）。
  Future<({int latE7, int lonE7})?> readCurrentPosition() async {
    try {
      final resp = await _client.request(
          code: 106,
          version: MspProtocolVersion.v2,
          timeout: const Duration(milliseconds: 800),
          retries: 1);
      final p = resp.payload;
      if (p.length < 9 || p[0] == 0) return null;
      final bd = ByteData.sublistView(p);
      return (latE7: bd.getInt32(3, Endian.little), lonE7: bd.getInt32(7, Endian.little));
    } catch (_) {
      return null;
    }
  }

  static const int _msp2Safehome = 0x2038;
  static const int _msp2SetSafehome = 0x2039;

  /// 读满 `MAX_SAFE_HOMES`（8）个槽位。
  ///
  /// 飞控对空槽也回完整的 10 字节（`mspFcSafeHomeOutCommand` 只要编号合法就回包），
  /// 所以不能靠「回包为空」提前结束——官方也是老老实实读 8 次。
  Future<List<InavSafehome>> readSafehomes() async {
    final list = <InavSafehome>[];
    for (var i = 0; i < InavMissionLimits.maxSafehomes; i++) {
      try {
        final resp = await _client.request(
            code: _msp2Safehome,
            payload: Uint8List.fromList([i & 0xFF]),
            version: MspProtocolVersion.v2,
            timeout: const Duration(milliseconds: 800),
            retries: 1);
        list.add(_parseSafehome(i, resp.payload));
      } catch (_) {
        // 单个槽位失败不影响其余槽位（老固件可能没有 USE_SAFE_HOME）。
        list.add(InavSafehome(index: i, enabled: false, latE7: 0, lonE7: 0));
      }
    }
    return list;
  }

  InavSafehome _parseSafehome(int index, Uint8List payload) {
    if (payload.length < 10) {
      return InavSafehome(index: index, enabled: false, latE7: 0, lonE7: 0);
    }
    final bd = ByteData.sublistView(payload);
    return InavSafehome(
      index: index,
      enabled: bd.getUint8(1) == 1,
      latE7: bd.getInt32(2, Endian.little),
      lonE7: bd.getInt32(6, Endian.little),
    );
  }

  Future<void> writeSafehomes(List<InavSafehome> safehomes) async {
    for (final sh in safehomes) {
      final b = Uint8List(10);
      final bd = ByteData.sublistView(b);
      bd.setUint8(0, sh.index & 0xFF);
      bd.setUint8(1, sh.enabled ? 1 : 0);
      bd.setInt32(2, sh.latE7, Endian.little);
      bd.setInt32(6, sh.lonE7, Endian.little);
      await _client.request(
          code: _msp2SetSafehome,
          payload: b,
          version: MspProtocolVersion.v2,
          timeout: const Duration(milliseconds: 1200),
          retries: 2);
    }
  }

  // ---------------------------------------------------------------------------
  // FW Approach（MSP2_INAV_FW_APPROACH 0x204A / SET 0x204B）
  //
  // 官方头文件 src/main/msp/msp_protocol_v2_inav.h 自 7.1.2 起就是 0x204A/0x204B。
  // 之前误写成 0x203A/0x203B（分别是 MSP2_INAV_MISC2 与 LOGIC_CONDITIONS_SINGLE），
  // 导致读回 10 字节 MISC2 被长度校验丢弃、固定翼进场功能全版本静默失效。
  // ---------------------------------------------------------------------------

  static const int _msp2FwApproach = MspCodes.msp2InavFwApproach;
  static const int _msp2SetFwApproach = MspCodes.msp2InavSetFwApproach;

  /// 读全部进场槽位（`MAX_FW_LAND_APPOACH_SETTINGS = MAX_SAFE_HOMES + 9 = 17`）。
  /// 固件对合法编号总是回 15 字节，没法靠短包提前结束，只能读满。
  Future<List<InavFwApproach>> readFwApproaches() async {
    final list = <InavFwApproach>[];
    for (var i = 0; i < InavMissionLimits.maxFwApproaches; i++) {
      try {
        final resp = await _client.request(
            code: _msp2FwApproach,
            payload: Uint8List.fromList([i & 0xFF]),
            version: MspProtocolVersion.v2,
            timeout: const Duration(milliseconds: 800),
            retries: 1);
        final p = resp.payload;
        if (p.length < 15) break;
        final bd = ByteData.sublistView(p);
        list.add(InavFwApproach(
          index: i,
          approachAltitude: bd.getInt32(1, Endian.little),
          landAltitude: bd.getInt32(5, Endian.little),
          direction: bd.getUint8(9),
          heading1: bd.getInt16(10, Endian.little),
          heading2: bd.getInt16(12, Endian.little),
          seaLevelRef: bd.getUint8(14),
        ));
      } catch (_) {
        break;
      }
    }
    return list;
  }

  Future<void> writeFwApproaches(List<InavFwApproach> items) async {
    for (final a in items) {
      final b = Uint8List(15);
      final bd = ByteData.sublistView(b);
      bd.setUint8(0, a.index & 0xFF);
      bd.setInt32(1, a.approachAltitude, Endian.little);
      bd.setInt32(5, a.landAltitude, Endian.little);
      bd.setUint8(9, a.direction & 0xFF);
      bd.setInt16(10, a.heading1, Endian.little);
      bd.setInt16(12, a.heading2, Endian.little);
      bd.setUint8(14, a.seaLevelRef & 0xFF);
      await _client.request(
          code: _msp2SetFwApproach,
          payload: b,
          version: MspProtocolVersion.v2,
          timeout: const Duration(milliseconds: 1200),
          retries: 2);
    }
  }
  // ---------------------------------------------------------------------------
  // Geozone（MSP2_INAV_GEOZONE 0x2210 / SET 0x2211 / VERTEX 0x2212 / SET_VERTEX 0x2213）
  // ---------------------------------------------------------------------------

  static const int _msp2Geozone = 0x2210;
  static const int _msp2SetGeozone = 0x2211;
  static const int _msp2GeozoneVertex = 0x2212;
  static const int _msp2SetGeozoneVertex = 0x2213;

  /// 读全部围栏。
  ///
  /// **省往返**：官方固定循环 `MAX_GEOZONES(63)` 次（一次就是 63 + N 个包），
  /// 而固件对未使用的围栏回 **0 字节** 载荷。围栏编号是连续分配的，所以读到
  /// 空包就能停——实战里 2~3 个围栏时只需 4 次往返而不是 66 次。
  Future<List<InavGeozone>> readGeozones() async {
    final zones = <InavGeozone>[];
    for (var i = 0; i < InavMissionLimits.maxGeozones; i++) {
      MspResponse resp;
      try {
        resp = await _client.request(
            code: _msp2Geozone,
            payload: Uint8List.fromList([i & 0xFF]),
            version: MspProtocolVersion.v2,
            timeout: const Duration(milliseconds: 800),
            retries: 1);
      } catch (_) {
        break;
      }
      if (resp.payload.isEmpty) break;
      final zone = _parseGeozone(i, resp.payload);
      if (zone.vertexCount == 0) {
        // 官方同样在顶点数为 0 时跳过（`if (verticesCount == 0) break;`）。
        break;
      }
      final vertices = <InavGeozoneVertex>[];
      var radius = 0;
      final need = zone.isCircular ? 1 : zone.vertexCount;
      for (var v = 0; v < need; v++) {
        try {
          final vr = await _client.request(
              code: _msp2GeozoneVertex,
              payload: Uint8List.fromList([i & 0xFF, v & 0xFF]),
              version: MspProtocolVersion.v2,
              timeout: const Duration(milliseconds: 800),
              retries: 1);
          final p = vr.payload;
          if (p.length < 10) break;
          final vbd = ByteData.sublistView(p);
          vertices.add(InavGeozoneVertex(
            number: vbd.getUint8(1),
            latE7: vbd.getInt32(2, Endian.little),
            lonE7: vbd.getInt32(6, Endian.little),
          ));
          // 圆形的半径跟在顶点 0 后面（第 10..13 字节）。
          if (zone.isCircular && p.length >= 14) {
            radius = vbd.getUint32(10, Endian.little);
          }
        } catch (_) {
          break;
        }
      }
      zones.add(zone.copyWith(vertices: vertices, radius: radius));
    }
    return zones;
  }

  InavGeozone _parseGeozone(int index, Uint8List payload) {
    final bd = ByteData.sublistView(payload);
    final count = payload.length > 13 ? bd.getUint8(13) : 0;
    return InavGeozone(
      index: index,
      type: bd.getUint8(1),
      shape: bd.getUint8(2),
      minAltitude: bd.getInt32(3, Endian.little),
      maxAltitude: bd.getInt32(7, Endian.little),
      seaLevelRef: bd.getUint8(11),
      fenceAction: bd.getUint8(12),
      vertices: List<InavGeozoneVertex>.generate(
          count, (i) => InavGeozoneVertex(number: i, latE7: 0, lonE7: 0),
          growable: false),
      radius: 0,
    );
  }

  Future<void> writeGeozones(List<InavGeozone> zones) async {
    for (final z in zones) {
      // zone 载荷 14 字节；圆形必须写 2 个顶点（固件按 vertexId+1 存半径）。
      final zb = Uint8List(14);
      final zbd = ByteData.sublistView(zb);
      zbd.setUint8(0, z.index & 0xFF);
      zbd.setUint8(1, z.type & 0xFF);
      zbd.setUint8(2, z.shape & 0xFF);
      zbd.setInt32(3, z.minAltitude, Endian.little);
      zbd.setInt32(7, z.maxAltitude, Endian.little);
      zbd.setUint8(11, z.seaLevelRef & 0xFF);
      zbd.setUint8(12, z.fenceAction & 0xFF);
      zbd.setUint8(13, z.isCircular ? 2 : z.vertices.length);
      await _client.request(
          code: _msp2SetGeozone,
          payload: zb,
          version: MspProtocolVersion.v2,
          timeout: const Duration(milliseconds: 1200),
          retries: 2);

      if (z.isCircular) {
        final vb = Uint8List(14);
        final vbd = ByteData.sublistView(vb);
        vbd.setUint8(0, z.index & 0xFF);
        vbd.setUint8(1, 0);
        final v0 = z.vertices.isNotEmpty
            ? z.vertices.first
            : const InavGeozoneVertex(number: 0, latE7: 0, lonE7: 0);
        vbd.setInt32(2, v0.latE7, Endian.little);
        vbd.setInt32(6, v0.lonE7, Endian.little);
        vbd.setUint32(10, z.radius, Endian.little);
        await _client.request(
            code: _msp2SetGeozoneVertex,
            payload: vb,
            version: MspProtocolVersion.v2,
            timeout: const Duration(milliseconds: 1200),
            retries: 2);
        continue;
      }

      for (var v = 0; v < z.vertices.length; v++) {
        final vb = Uint8List(10);
        final vbd = ByteData.sublistView(vb);
        vbd.setUint8(0, z.index & 0xFF);
        vbd.setUint8(1, v & 0xFF);
        vbd.setInt32(2, z.vertices[v].latE7, Endian.little);
        vbd.setInt32(6, z.vertices[v].lonE7, Endian.little);
        await _client.request(
            code: _msp2SetGeozoneVertex,
            payload: vb,
            version: MspProtocolVersion.v2,
            timeout: const Duration(milliseconds: 1200),
            retries: 2);
      }
    }
  }
}
