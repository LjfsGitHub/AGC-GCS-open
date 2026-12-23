import 'dart:typed_data';

import '../../models/inav/inav_storage_models.dart';
import '../../protocol/msp/msp_frame.dart';
import '../msp/msp_client.dart';
import '../msp/msp_codes.dart';

/// `MSP_DATAFLASH_READ` 的单块回包。
///
/// `data == null` 表示地址不匹配（固件回的是别的地址），
/// 官方 `MSPHelper.js:2766-2769` 此时回调 `null` 让上层重试同一地址。
class DataflashChunk {
  final int address;
  final Uint8List? data;

  const DataflashChunk({required this.address, required this.data});

  int get length => data?.length ?? 0;
}

class InavBlackboxService {
  final MspClient _client;
  InavBlackboxService(this._client);

  Future<InavDataflashSummary> readDataflashSummary() async {
    final resp = await _client.request(
        code: 70,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 1200),
        retries: 1);
    final b = resp.payload;
    if (b.length < 13) {
      return const InavDataflashSummary(
          ready: false,
          supported: false,
          sectors: 0,
          totalSize: 0,
          usedSize: 0);
    }
    final bd = ByteData.sublistView(b);
    final flags = bd.getUint8(0);
    final ready = (flags & 1) != 0;
    final supported = (flags & 2) != 0 || ready;
    final sectors = bd.getUint32(1, Endian.little);
    final total = bd.getUint32(5, Endian.little);
    final used = bd.getUint32(9, Endian.little);
    return InavDataflashSummary(
        ready: ready,
        supported: supported,
        sectors: sectors,
        totalSize: total,
        usedSize: used);
  }

  Future<InavSdcardSummary> readSdcardSummary() async {
    final resp = await _client.request(
        code: 79,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 1200),
        retries: 1);
    final b = resp.payload;
    if (b.length < 11) {
      return const InavSdcardSummary(
          supported: false,
          state: 0,
          filesystemLastError: 0,
          freeSizeKb: 0,
          totalSizeKb: 0);
    }
    final bd = ByteData.sublistView(b);
    final flags = bd.getUint8(0);
    final supported = (flags & 0x01) != 0;
    final state = bd.getUint8(1);
    final err = bd.getUint8(2);
    final freeKb = bd.getUint32(3, Endian.little);
    final totalKb = bd.getUint32(7, Endian.little);
    return InavSdcardSummary(
      supported: supported,
      state: state,
      filesystemLastError: err,
      freeSizeKb: freeKb,
      totalSizeKb: totalKb,
    );
  }

  Future<InavBlackboxConfig?> readBlackboxConfigV2() async {
    final resp = await _client.request(
        code: 0x201A,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 1200),
        retries: 1);
    final b = resp.payload;
    if (b.length < 10) return null;
    final bd = ByteData.sublistView(b);
    final supported = (bd.getUint8(0) & 1) != 0;
    final device = bd.getUint8(1);
    final rateNum = bd.getUint16(2, Endian.little);
    final rateDen = bd.getUint16(4, Endian.little);
    final flags = bd.getUint32(6, Endian.little);
    return InavBlackboxConfig(
        supported: supported,
        device: device,
        rateNum: rateNum,
        rateDenom: rateDen,
        includeFlags: flags);
  }

  Future<void> writeBlackboxConfigV2(InavBlackboxConfig cfg) async {
    // 固件 MSP_SET_BLACKBOX_CONFIG 只收 9 字节：device, rateNum(u16), rateDenom(u16), flags(u32)
    // （fc_msp.c:3154 `dataSize>=9` 后第一个 sbufReadU8 就是 device；官方 MSPHelper.js:2372 同）。
    // 读取 MSP2_BLACKBOX_CONFIG 返回的 10 字节首字节是 supported，写入时不能带。
    final bytes = Uint8List(9);
    final bd = ByteData.sublistView(bytes);
    bd.setUint8(0, cfg.device & 0xFF);
    bd.setUint16(1, cfg.rateNum & 0xFFFF, Endian.little);
    bd.setUint16(3, cfg.rateDenom & 0xFFFF, Endian.little);
    bd.setUint32(5, cfg.includeFlags, Endian.little);
    await _client.request(
        code: 0x201B,
        payload: bytes,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 1500),
        retries: 2);
  }

  /// `MSP_FEATURE`(36)：返回 4 字节小端 feature mask。
  /// 官方 `tabs/onboard_logging.js:46` 进页第一件事就读它，用来判断
  /// BLACKBOX 特性位（bit19）是否已开启（`JS:88` `BitHelper.bit_check(FC.FEATURES, 19)`）。
  Future<int> readFeatures() async {
    final resp = await _client.request(
        code: MspCodes.mspFeature,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 900),
        retries: 1);
    if (resp.payload.length < 4) return 0;
    return ByteData.sublistView(resp.payload).getUint32(0, Endian.little);
  }

  /// `MSP_SET_FEATURE`(37)：载荷 4 字节小端 mask。
  /// 官方 `feature_framework.js` 的 `features.execute()` 即逐条
  /// `MSP_SET_FEATURE`（onboard_logging.js:116/129 的保存前置步骤）。
  Future<void> writeFeatures(int flags) async {
    final bd = ByteData(4)..setUint32(0, flags & 0xFFFFFFFF, Endian.little);
    await _client.request(
        code: MspCodes.mspSetFeature,
        payload: bd.buffer.asUint8List(),
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 1500),
        retries: 2);
  }

  /// `MSP_DATAFLASH_READ`(71)：请求 = u32 地址 + u16 长度；
  /// 固件 `inav/src/main/fc/fc_msp.c:2163-2181` `mspFcDataFlashReadCommand`
  /// 先读 u32 地址，再读可选 u16 长度（缺省 128），回包首 4 字节回填地址，
  /// 之后才是数据（`fc_msp.c:389` `serializeDataflashReadReply`）。
  /// 官方 `MSPHelper.js:2745-2772` 用 4096 作为请求长度、并校验回包地址。
  Future<DataflashChunk> readDataflashChunk(
    int address, {
    int size = 4096,
  }) async {
    final req = ByteData(6)
      ..setUint32(0, address, Endian.little)
      ..setUint16(4, size & 0xFFFF, Endian.little);
    final resp = await _client.request(
        code: MspCodes.mspDataflashRead,
        payload: req.buffer.asUint8List(),
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 2000),
        retries: 1);
    final b = resp.payload;
    if (b.length < 4) return DataflashChunk(address: address, data: null);
    final bd = ByteData.sublistView(b);
    final echoed = bd.getUint32(0, Endian.little);
    if (echoed != address) return DataflashChunk(address: address, data: null);
    return DataflashChunk(
        address: address, data: Uint8List.sublistView(b, 4));
  }

  Future<void> eraseDataflash() async {
    await _client.request(
        code: 72,
        version: MspProtocolVersion.v2,
        timeout: const Duration(seconds: 5),
        retries: 0);
  }

  Future<void> commit() async {
    await _client.request(
        code: 250,
        version: MspProtocolVersion.v2,
        timeout: const Duration(seconds: 5),
        retries: 1);
  }

  Future<void> reboot() async {
    await _client.request(
        code: 68,
        version: MspProtocolVersion.v2,
        timeout: const Duration(seconds: 5),
        retries: 1);
  }
}
