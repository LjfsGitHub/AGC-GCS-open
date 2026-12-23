import 'dart:typed_data';

import '../../models/inav/inav_output_mapping.dart';
import '../../protocol/msp/msp_frame.dart';
import '../msp/msp_client.dart';
import '../msp/msp_codes.dart';

class InavOutputMappingService {
  final MspClient _client;
  InavOutputMappingService(this._client);

  /// 读「哪些 timer 已映射成舵机/电机」。
  ///
  /// 两代固件的命令和载荷都不同，必须按固件能力退化：
  /// - **9.x**：`MSP2_INAV_OUTPUT_MAPPING_EXT2`(0x210D)，每项 **6 字节**
  ///   `timerId(u8) + usageFlags(u32) + label(u8)`（`fc_msp.c:1679`）。
  /// - **7.x**：只有 `MSP2_INAV_OUTPUT_MAPPING_EXT`(0x200D)，每项 **2 字节**
  ///   `timerId(u8) + usageFlags(u8)`（`fc_msp.c:1547`）。
  ///
  /// 以前只发 0x210D：7.0/7.1 没有这条命令 → 映射永远为空，混控页一直显示
  /// 「未读取输出映射（或固件未返回可用 timer）」、映射表整块空白。
  Future<InavOutputMapping> loadOutputMappingExt2() async {
    // EXT2 在 7.x 会回「不支持」，短超时 + 不重试，避免每次进页面多等 3 秒。
    try {
      final resp = await _client.request(
        code: MspCodes.mspv2InavOutputMappingExt2,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 800),
        retries: 0,
      );
      final data = resp.payload;
      if (data.isNotEmpty && data.length % 6 == 0) {
        return _parseEntries(data, stride: 6);
      }
    } catch (_) {
      // 落到 7.x 的 EXT。
    }
    final resp = await _client.request(
      code: MspCodes.mspv2InavOutputMappingExt,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );
    return _parseEntries(resp.payload, stride: 2);
  }

  InavOutputMapping _parseEntries(Uint8List data,
      {required int stride}) {
    final bd = ByteData.sublistView(data);
    final entries = <InavOutputMappingEntry>[];
    for (var i = 0; i + stride <= data.length; i += stride) {
      final timerId = bd.getUint8(i);
      final usageFlags = stride >= 6
          ? bd.getUint32(i + 1, Endian.little)
          : bd.getUint8(i + 1);
      final specialLabels = stride >= 6 ? bd.getUint8(i + 5) : 0;
      entries.add(InavOutputMappingEntry(
          timerId: timerId,
          usageFlags: usageFlags,
          specialLabels: specialLabels));
    }
    return InavOutputMapping(entries: entries);
  }

  Future<Map<int, int>> loadTimerOutputModes() async {
    final resp = await _client.request(
      code: MspCodes.msp2InavTimerOutputMode,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 2,
    );
    final data = resp.payload;
    final map = <int, int>{};
    for (var i = 0; i + 1 < data.length; i += 2) {
      final timerId = data[i] & 0xFF;
      final mode = data[i + 1] & 0xFF;
      map[timerId] = mode;
    }
    return map;
  }

  Future<void> setTimerOutputMode(
      {required int timerId, required int mode}) async {
    final payload = Uint8List.fromList([timerId & 0xFF, mode & 0xFF]);
    await _client.request(
      code: MspCodes.msp2InavSetTimerOutputMode,
      payload: payload,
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

  Future<void> reboot() => _client
      .request(
        code: MspCodes.mspSetReboot,
        version: MspProtocolVersion.v2,
        timeout: const Duration(seconds: 5),
        retries: 1,
      )
      .then((_) {});
}
