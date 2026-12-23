import 'dart:typed_data';

import '../../models/inav/inav_osd.dart';
import '../../models/inav/inav_osd_custom_element.dart';
import '../../protocol/msp/msp_frame.dart';
import '../msp/msp_client.dart';
import '../msp/msp_codes.dart';

class InavOsdService {
  final MspClient _client;
  InavOsdService(this._client);

  Future<InavOsdLayoutCounts> loadLayoutCounts() async {
    final resp = await _client.request(
      code: MspCodes.msp2InavOsdLayouts,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 2,
    );
    final d = resp.payload;
    if (d.length < 2) {
      throw StateError('OSD_LAYOUTS: invalid payload length=${d.length}');
    }
    return InavOsdLayoutCounts(layoutCount: d[0], itemCount: d[1]);
  }

  Future<List<InavOsdItemPosition>> loadLayout(
      {required int layoutIndex, required int itemCount}) async {
    final resp = await _client.request(
      code: MspCodes.msp2InavOsdLayouts,
      payload: Uint8List.fromList(<int>[layoutIndex & 0xFF]),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );
    final d = resp.payload;
    final expected = itemCount * 2;
    if (d.length < expected) {
      throw StateError(
          'OSD_LAYOUTS[$layoutIndex]: invalid payload length=${d.length}, expected>=$expected');
    }
    final bd = ByteData.sublistView(d);
    final items = <InavOsdItemPosition>[];
    for (var i = 0; i < itemCount; i++) {
      final bits = bd.getUint16(i * 2, Endian.little);
      items.add(InavOsdItemPosition.unpack(bits));
    }
    return items;
  }

  Future<void> setLayoutItem({
    required int layoutIndex,
    required int itemId,
    required InavOsdItemPosition pos,
  }) async {
    final bits = InavOsdItemPosition.pack(pos);
    final bd = ByteData(4);
    bd.setUint8(0, layoutIndex & 0xFF);
    bd.setUint8(1, itemId & 0xFF);
    bd.setUint16(2, bits & 0xFFFF, Endian.little);

    await _client.request(
      code: MspCodes.msp2InavOsdSetLayoutItem,
      payload: bd.buffer.asUint8List(),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 2,
    );
  }

  Future<InavOsdAlarms> loadAlarms() async {
    final resp = await _client.request(
      code: MspCodes.msp2InavOsdAlarms,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 2,
    );
    return InavOsdAlarms.decode(resp.payload);
  }

  Future<void> setAlarms(InavOsdAlarms alarms) async {
    await _client.request(
      code: MspCodes.msp2InavOsdSetAlarms,
      payload: alarms.encode(),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );
  }

  Future<InavOsdPreferences> loadPreferences() async {
    final resp = await _client.request(
      code: MspCodes.msp2InavOsdPreferences,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 2,
    );
    return InavOsdPreferences.decode(resp.payload);
  }

  Future<void> setPreferences(InavOsdPreferences prefs) async {
    await _client.request(
      code: MspCodes.msp2InavOsdSetPreferences,
      payload: prefs.encode(),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );
  }

  Future<void> commit() => _client
      .request(
        code: MspCodes.mspEepromWrite,
        version: MspProtocolVersion.v2,
        timeout: const Duration(seconds: 5),
        retries: 1,
      )
      .then((_) {});

  // ── 自定义 OSD 元素 ────────────────────────────────────────────────

  /// `MSP2_INAV_CUSTOM_OSD_ELEMENTS`（0x2100）：3 个 u8 → 数量 / 文本长度 / 段数。
  ///
  /// 旧固件不支持时返回 `null`（官方拿到空包也会把三个值清 0，
  /// `MSPHelper.js:1637-1645`）。
  Future<InavOsdCustomElementsInfo?> loadCustomElementsInfo() async {
    try {
      final resp = await _client.request(
        code: MspCodes.msp2InavCustomOsdElements,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 1200),
        retries: 1,
      );
      final d = resp.payload;
      if (d.length < 3) return null;
      return InavOsdCustomElementsInfo(
        count: d[0],
        textSize: d[1],
        parts: d[2],
      );
    } catch (_) {
      return null;
    }
  }

  /// `MSP2_INAV_CUSTOM_OSD_ELEMENT`（0x2101）：payload 一个下标。
  Future<InavOsdCustomElement> loadCustomElement(
    int index, {
    required int partCount,
    required int textSize,
  }) async {
    final resp = await _client.request(
      code: MspCodes.msp2InavCustomOsdElement,
      payload: Uint8List.fromList(<int>[index & 0xFF]),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 1,
    );
    return decodeInavCeElement(
      resp.payload,
      partCount: partCount,
      textSize: textSize,
    );
  }

  /// `MSP2_INAV_SET_CUSTOM_OSD_ELEMENTS`（0x2102）：整行写回。
  Future<void> setCustomElement({
    required int index,
    required InavOsdCustomElement element,
    required int textSize,
  }) async {
    await _client.request(
      code: MspCodes.msp2InavSetCustomOsdElements,
      payload: encodeInavCeRow(
        row: index,
        element: element,
        textSize: textSize,
      ),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 1,
    );
  }

  /// 「哪些逻辑条件槽位配过」的 64 位掩码（`0x203C`）。
  ///
  /// 自定义元素的 LC 下拉只列已配置的槽位（官方 `getLCoptions`，
  /// `osd.js:4497-4512`）。读不到返回 `null`。
  Future<int?> loadLogicConditionsMask() async {
    try {
      final resp = await _client.request(
        code: MspCodes.msp2InavLogicConditionsConfigured,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 800),
        retries: 1,
      );
      final d = resp.payload;
      if (d.length < 8) return null;
      final bd = ByteData.sublistView(d);
      return bd.getUint32(0, Endian.little) |
          (bd.getUint32(4, Endian.little) << 32);
    } catch (_) {
      return null;
    }
  }

  Future<void> reboot() => _client
      .request(
        code: MspCodes.mspSetReboot,
        version: MspProtocolVersion.v2,
        timeout: const Duration(seconds: 5),
        retries: 1,
      )
      .then((_) {});
}
