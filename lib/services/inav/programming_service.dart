import 'dart:typed_data';

import '../../models/inav/inav_mixer_models.dart';
import '../../models/inav/inav_programming_models.dart';
import '../../protocol/msp/msp_frame.dart';
import '../msp/msp_client.dart';
import '../msp/msp_codes.dart';
import 'mixer_service.dart';

class InavProgrammingService {
  final MspClient _client;
  late final InavMixerService _mixerService = InavMixerService(_client);

  InavProgrammingService(this._client);

  Future<List<InavLogicCondition>> readLogicConditions() =>
      _mixerService.readLogicConditions();

  Future<void> writeLogicCondition(
          {required int index, required InavLogicCondition condition}) =>
      _mixerService.writeLogicCondition(index: index, condition: condition);

  Future<List<InavProgrammingPid>> readProgrammingPid() async {
    final resp = await _client.request(
      code: MspCodes.msp2InavProgrammingPid,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 1,
    );
    final d = resp.payload;
    final bd = ByteData.sublistView(d);
    final list = <InavProgrammingPid>[];
    for (var i = 0; i + 19 <= d.length; i += 19) {
      list.add(InavProgrammingPid.decode(bd, i));
    }
    return list;
  }

  Future<void> writeProgrammingPid(int index, InavProgrammingPid pid) async {
    final payload = ByteData(20);
    payload.setInt8(0, index & 0xFF);
    pid.encodeTo(payload, 1);
    await _client.request(
      code: MspCodes.msp2InavSetProgrammingPid,
      payload: payload.buffer.asUint8List(),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );
  }

  Future<List<int>> readProgrammingPidStatus() async {
    final resp = await _client.request(
      code: MspCodes.msp2InavProgrammingPidStatus,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 800),
      retries: 1,
    );
    final d = resp.payload;
    final bd = ByteData.sublistView(d);
    final list = <int>[];
    for (var i = 0; i + 4 <= d.length; i += 4) {
      list.add(bd.getInt32(i, Endian.little));
    }
    return list;
  }

  /// 读 64 条逻辑条件的**实时值**（固件 `fc_msp.c:664` → 每条一个 int32）。
  ///
  /// 官方编程页右侧的状态列就是它：非 0 显示为「真」（绿色），0 为「假」。
  /// 返回值为原始 int32，不是 bool —— 有些操作符（`raw`/`none`）输出的是数值。
  Future<List<int>> readLogicConditionsStatus({int count = 64}) async {
    final resp = await _client.request(
      code: MspCodes.msp2InavLogicConditionsStatus,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 800),
      retries: 1,
    );
    final d = resp.payload;
    final bd = ByteData.sublistView(d);
    final out = <int>[];
    for (var i = 0; i + 4 <= d.length && out.length < count; i += 4) {
      out.add(bd.getInt32(i, Endian.little));
    }
    return out;
  }

  /// 读「哪些逻辑条件槽位被配置过」的 64 位掩码（固件 `0x203C`）。
  ///
  /// 官方用它决定哪些行展开编辑、哪些行留空。旧固件不支持时返回 null。
  Future<int?> readLogicConditionsConfiguredMask() async {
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
      final lo = bd.getUint32(0, Endian.little);
      final hi = bd.getUint32(4, Endian.little);
      return lo | (hi << 32);
    } catch (_) {
      return null;
    }
  }

  Future<InavGvarStatus> readGvarStatus() async {
    try {
      final resp = await _client.request(
        code: MspCodes.msp2InavGvarStatus,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 800),
        retries: 1,
      );
      return InavGvarStatus.decode(resp.payload);
    } catch (_) {
      return const InavGvarStatus([]);
    }
  }

  Future<void> commitToEeprom() => _mixerService.commitToEeprom();
}
