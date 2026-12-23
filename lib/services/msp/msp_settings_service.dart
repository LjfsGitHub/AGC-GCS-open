import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../../protocol/msp/msp_frame.dart';
import 'msp_byte_reader.dart';
import 'msp_client.dart';
import 'msp_codes.dart';
import 'msp_settings_models.dart';
import 'msp_setting_info_cache.dart';

class MspSettingsService {
  static const int _modeLookup = 1 << 6; // 与 INAV Configurator 保持一致

  /// 固件大版本之间的设置改名。键=本 App 里保留的稳定名，值=按优先级排列的候选名。
  ///
  /// INAV 10.0 把 `nav_fw_wp_turn_smoothing` 改名为 `nav_fw_wp_turn_mode`，
  /// 直接按旧名查会返回 null → UI 静默隐藏该行、用户以为保存了其实没保存。
  /// 这里统一兜底：优先查新名，再查旧名；返回的 info 携带固件上的真实名字，
  /// 读写都用 info（而不是这里的稳定名），因此无需改动页面与保存链路。
  static const Map<String, List<String>> nameAliases = {
    'nav_fw_wp_turn_smoothing': [
      'nav_fw_wp_turn_mode', // INAV 10.0+
      'nav_fw_wp_turn_smoothing', // INAV 9.x 及更早
    ],
  };

  /// 按候选名依次查询，返回第一个命中的元信息；都没有则返回 null。
  Future<MspSettingInfo?> getSettingInfoByNameAnyOf(Iterable<String> names,
      {bool allowCache = true}) async {
    for (final name in names) {
      final info = await getSettingInfoByName(name, allowCache: allowCache);
      if (info != null) return info;
    }
    return null;
  }

  /// 取某个稳定名在当前固件上的候选名（含别名），未登记别名时就是它自己。
  List<String> candidatesFor(String name) => nameAliases[name] ?? [name];

  final MspClient _client;

  MspSettingsService(this._client);

  Future<MspSettingInfo?> getSettingInfoByName(String name,
      {bool allowCache = true}) async {
    // 元信息按连接会话缓存（官方 settingsCache.js 的等价物）：
    // 命中后只发读值命令，把「每项 2 次往返」降为 1 次。
    if (allowCache && MspSettingInfoCache.contains(name)) {
      return MspSettingInfoCache.get(name);
    }
    // INAV Configurator: payload = `${name}\0` (no leading 0/index bytes)
    final bytes = Uint8List.fromList([...name.codeUnits, 0]);
    final resp = await _client.request(
      code: MspCodes.msp2CommonSettingInfo,
      payload: bytes,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );

    final r = MspByteReader(resp.payload);
    // 空应答 = 固件上确实没有这个 setting → 负缓存（重试也没用）。
    if (r.remaining <= 0) {
      if (kDebugMode) {
        debugPrint('[MSP setting] $name 空应答（unsupported=${resp.isUnsupported}）');
      }
      MspSettingInfoCache.put(name, null);
      return null;
    }
    final settingName = r.readString();
    if (settingName.isEmpty) {
      MspSettingInfoCache.put(name, null);
      return null;
    }

    final pgId = r.readU16();
    final typeId = r.readU8();
    final type = _mapType(typeId);
    if (type == null) {
      MspSettingInfoCache.put(name, null);
      return null;
    }

    // discard section
    if (r.remaining < 1) return null;
    r.readU8();

    final mode = r.readU8();
    final min = r.readI32();
    final max = r.readU32();
    final idx = r.readU16();

    // discard profile info (2 bytes)
    if (r.remaining >= 2) {
      r.readU8();
      r.readU8();
    }

    List<String>? lookup;
    if (mode == _modeLookup) {
      lookup = <String>[];
      for (var ii = min; ii <= max; ii++) {
        if (r.remaining <= 0) break;
        lookup.add(r.readString());
      }
    }

    final info = MspSettingInfo(
      name: settingName,
      pgId: pgId,
      type: type,
      mode: mode,
      min: min,
      max: max,
      index: idx,
      lookupValues: lookup,
    );
    MspSettingInfoCache.put(name, info);
    return info;
  }

  Future<dynamic> getValueByName(String name) async {
    final info = await getSettingInfoByName(name);
    if (info == null) return null;
    return getSettingValue(info);
  }

  Future<void> setValueByName(String name, dynamic value) async {
    final info = await getSettingInfoByName(name);
    if (info == null) {
      throw StateError('Setting 不存在或固件不支持：$name');
    }
    await setSettingValue(info, value);
  }

  Future<List<MspParameterGroup>> loadParameterGroups() async {
    final resp = await _client.request(
      code: MspCodes.msp2CommonPgList,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );
    final r = MspByteReader(resp.payload);
    final groups = <MspParameterGroup>[];
    while (r.remaining >= 6) {
      final id = r.readU16();
      final start = r.readU16();
      final end = r.readU16();
      groups.add(MspParameterGroup(id: id, startIndex: start, endIndex: end));
    }
    return groups;
  }

  Future<MspSettingInfo?> getSettingInfoByIndex(int index) async {
    final payload = Uint8List(3);
    payload[0] = 0; // 表示按 index 引用
    payload[1] = index & 0xFF;
    payload[2] = (index >> 8) & 0xFF;

    final resp = await _client.request(
      code: MspCodes.msp2CommonSettingInfo,
      payload: payload,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );

    final r = MspByteReader(resp.payload);
    if (r.remaining <= 0) return null;

    final name = r.readString();
    if (name.isEmpty) return null;

    final pgId = r.readU16();
    final typeId = r.readU8();
    final type = _mapType(typeId);
    if (type == null) return null;

    // discard section
    if (r.remaining < 1) return null;
    r.readU8();

    final mode = r.readU8();
    final min = r.readI32();
    final max = r.readU32();
    final idx = r.readU16();

    // discard profile info (2 bytes)
    if (r.remaining >= 2) {
      r.readU8();
      r.readU8();
    }

    List<String>? lookup;
    if (mode == _modeLookup) {
      lookup = <String>[];
      // min..max 是枚举索引范围
      for (var ii = min; ii <= max; ii++) {
        if (r.remaining <= 0) break;
        lookup.add(r.readString());
      }
    }

    return MspSettingInfo(
      name: name,
      pgId: pgId,
      type: type,
      mode: mode,
      min: min,
      max: max,
      index: idx,
      lookupValues: lookup,
    );
  }

  Future<dynamic> getSettingValue(MspSettingInfo info) async {
    final payload = Uint8List(3);
    payload[0] = 0;
    payload[1] = info.index & 0xFF;
    payload[2] = (info.index >> 8) & 0xFF;

    final resp = await _client.request(
      code: MspCodes.mspv2Setting,
      payload: payload,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );

    final bytes = resp.payload;
    final bd = ByteData.sublistView(bytes);
    switch (info.type) {
      case MspSettingType.uint8:
        return bytes.isEmpty ? 0 : bytes[0];
      case MspSettingType.int8:
        return bytes.isEmpty ? 0 : bd.getInt8(0);
      case MspSettingType.uint16:
        return bytes.length < 2 ? 0 : bd.getUint16(0, Endian.little);
      case MspSettingType.int16:
        return bytes.length < 2 ? 0 : bd.getInt16(0, Endian.little);
      case MspSettingType.uint32:
        return bytes.length < 4 ? 0 : bd.getUint32(0, Endian.little);
      case MspSettingType.float32:
        return bytes.length < 4 ? 0.0 : bd.getFloat32(0, Endian.little);
      case MspSettingType.string:
        return MspByteReader(bytes).readString();
    }
  }

  Future<void> setSettingValue(MspSettingInfo info, dynamic value) async {
    final builder = BytesBuilder(copy: false);
    // 引用：按 index
    builder.addByte(0);
    builder.addByte(info.index & 0xFF);
    builder.addByte((info.index >> 8) & 0xFF);

    if (info.isLookup && value is String) {
      final idx = info.lookupValues!.indexOf(value);
      if (idx < 0) throw ArgumentError('无效枚举值: $value');
      value = idx;
    }

    final bd4 = ByteData(4);
    switch (info.type) {
      case MspSettingType.uint8:
      case MspSettingType.int8:
        builder.addByte((value as num).toInt() & 0xFF);
        break;
      case MspSettingType.uint16:
      case MspSettingType.int16:
        final v = (value as num).toInt() & 0xFFFF;
        builder.addByte(v & 0xFF);
        builder.addByte((v >> 8) & 0xFF);
        break;
      case MspSettingType.uint32:
        bd4.setUint32(0, (value as num).toInt(), Endian.little);
        builder.add(bd4.buffer.asUint8List());
        break;
      case MspSettingType.float32:
        bd4.setFloat32(0, (value as num).toDouble(), Endian.little);
        builder.add(bd4.buffer.asUint8List());
        break;
      case MspSettingType.string:
        final s = (value ?? '').toString();
        builder.add(s.codeUnits);
        break;
    }

    await _client.request(
      code: MspCodes.mspv2SetSetting,
      payload: builder.takeBytes(),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 2000),
      retries: 2,
    );
  }

  Future<void> commitToEeprom() async {
    await _client.request(
      code: MspCodes.mspEepromWrite,
      version: MspProtocolVersion.v2,
      timeout: const Duration(seconds: 5),
      retries: 1,
    );
  }

  Future<void> reboot() async {
    await _client.request(
      code: MspCodes.mspSetReboot,
      version: MspProtocolVersion.v2,
      timeout: const Duration(seconds: 5),
      retries: 1,
    );
  }

  MspSettingType? _mapType(int typeId) {
    switch (typeId) {
      case 0:
        return MspSettingType.uint8;
      case 1:
        return MspSettingType.int8;
      case 2:
        return MspSettingType.uint16;
      case 3:
        return MspSettingType.int16;
      case 4:
        return MspSettingType.uint32;
      case 5:
        return MspSettingType.float32;
      case 6:
        return MspSettingType.string;
      default:
        return null;
    }
  }
}
