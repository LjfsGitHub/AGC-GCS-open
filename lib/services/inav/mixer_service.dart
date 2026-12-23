import 'dart:typed_data';

import '../../models/inav/inav_mixer_models.dart';
import '../../models/inav/inav_outputs_models.dart';
import '../../protocol/msp/msp_frame.dart';
import '../msp/msp_client.dart';
import '../msp/msp_codes.dart';

class InavMixerService {
  final MspClient _client;
  InavMixerService(this._client);

  Future<InavMixerConfigV2> readMixerConfigV2() async {
    final resp = await _client.request(
      code: MspCodes.msp2InavMixer,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 900),
      retries: 1,
    );
    final bd = ByteData.sublistView(resp.payload);
    if (resp.payload.length < 9) {
      throw StateError(
          'MSP2_INAV_MIXER invalid payload length=${resp.payload.length}');
    }
    final yawMotorDirection = bd.getInt8(0);
    final yawJumpPreventionLimit = bd.getUint8(1);
    final motorStopOnLow = bd.getUint8(2);
    final platformType = bd.getInt8(3);
    final hasFlaps = bd.getInt8(4);
    final appliedMixerPreset = bd.getInt16(5, Endian.little);
    final numberOfMotors = bd.getInt8(7);
    final numberOfServos = bd.getInt8(8);
    return InavMixerConfigV2(
      yawMotorDirection: yawMotorDirection,
      yawJumpPreventionLimit: yawJumpPreventionLimit,
      motorStopOnLow: motorStopOnLow,
      platformType: platformType,
      hasFlaps: hasFlaps,
      appliedMixerPreset: appliedMixerPreset,
      numberOfMotors: numberOfMotors,
      numberOfServos: numberOfServos,
    );
  }

  /// Write INAV mixer config.
  ///
  /// Payload is 9 bytes to match INAV Configurator `MSPHelper.crunch(MSP2_INAV_SET_MIXER)`:
  /// yawMotorDirection, yawJumpPreventionLimit, motorStopOnLow, platformType, hasFlaps,
  /// appliedMixerPreset(i16 LE), filler0, filler0.
  Future<void> writeMixerConfigV2(InavMixerConfigV2 cfg) async {
    final payload = Uint8List(9);
    final bd = ByteData.sublistView(payload);
    bd.setInt8(0, cfg.yawMotorDirection);
    bd.setUint8(1, cfg.yawJumpPreventionLimit & 0xFF);
    bd.setUint8(2, cfg.motorStopOnLow & 0xFF);
    bd.setInt8(3, cfg.platformType);
    bd.setInt8(4, cfg.hasFlaps);
    bd.setInt16(5, cfg.appliedMixerPreset, Endian.little);
    payload[7] = 0;
    payload[8] = 0;

    await _client.request(
      code: MspCodes.msp2InavSetMixer,
      payload: payload,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 2,
    );
  }

  /// 读电机混控规则。
  ///
  /// 注意：固件在 `MAX_MIXER_PROFILE_COUNT > 1`（INAV 默认 =2）时，
  /// 会把 **当前 profile 和下一个 profile** 两套规则一起塞进应答
  /// （fc_msp.c:716-724）。不按 [maxCount] 截断就会读到双份，
  /// 界面出现翻倍/错位的电机行。当前 profile 的条数 = MAX_SUPPORTED_MOTORS。
  Future<List<InavMotorMixRule>> readMotorMixRules({int? maxCount}) async {
    final resp = await _client.request(
      code: MspCodes.msp2CommonMotorMixer,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 1,
    );
    final d = resp.payload;
    final bd = ByteData.sublistView(d);
    final total = d.length ~/ 8;
    final count = (maxCount != null && maxCount > 0 && maxCount < total)
        ? maxCount
        : total;
    final list = <InavMotorMixRule>[];
    for (var i = 0; i < count; i++) {
      final o = i * 8;
      list.add(
        InavMotorMixRule.fromMsp(
          throttleU16: bd.getUint16(o + 0, Endian.little),
          rollU16: bd.getUint16(o + 2, Endian.little),
          pitchU16: bd.getUint16(o + 4, Endian.little),
          yawU16: bd.getUint16(o + 6, Endian.little),
        ),
      );
    }
    return list;
  }

  Future<void> writeMotorMixRule(
      {required int index, required InavMotorMixRule rule}) async {
    final payload = Uint8List(9);
    payload[0] = index & 0xFF;
    final bd = ByteData.sublistView(payload, 1);
    bd.setUint16(0, rule.throttleU16, Endian.little);
    bd.setUint16(2, rule.rollU16, Endian.little);
    bd.setUint16(4, rule.pitchU16, Endian.little);
    bd.setUint16(6, rule.yawU16, Endian.little);

    await _client.request(
      code: MspCodes.msp2CommonSetMotorMixer,
      payload: payload,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 2,
    );
  }

  /// 读舵机混控规则。同样受双 profile 影响：每条 6 字节，
  /// 当前 profile 的条数 = MAX_SERVO_RULES = 2 x MAX_SUPPORTED_SERVOS。
  Future<List<InavServoMixRule>> readServoMixRules({int? maxCount}) async {
    final resp = await _client.request(
      code: MspCodes.msp2InavServoMixer,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 1,
    );
    final d = resp.payload;
    final bd = ByteData.sublistView(d);
    final total = d.length ~/ 6;
    final count = (maxCount != null && maxCount > 0 && maxCount < total)
        ? maxCount
        : total;
    final list = <InavServoMixRule>[];
    for (var i = 0; i < count; i++) {
      final o = i * 6;
      list.add(
        InavServoMixRule(
          target: bd.getUint8(o + 0),
          input: bd.getUint8(o + 1),
          rate: bd.getInt16(o + 2, Endian.little),
          speed: bd.getUint8(o + 4),
          conditionId: bd.getInt8(o + 5),
        ),
      );
    }
    return list;
  }

  Future<void> writeServoMixRule(
      {required int index, required InavServoMixRule rule}) async {
    final payload = Uint8List(7);
    payload[0] = index & 0xFF;
    payload[1] = rule.target & 0xFF;
    payload[2] = rule.input & 0xFF;
    final bd = ByteData.sublistView(payload, 3);
    bd.setInt16(0, rule.rate, Endian.little);
    payload[5] = rule.speed & 0xFF;
    payload[6] = rule.conditionId & 0xFF;

    await _client.request(
      code: MspCodes.msp2InavSetServoMixer,
      payload: payload,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1200),
      retries: 2,
    );
  }

  /// 固件 `MAX_LOGIC_CONDITIONS`（src/main/programming/logic_condition.h）
  static const int maxLogicConditions = 64;

  /// 固件 `pgResetFn_logicConditions` 的默认值，用于未配置的空槽位。
  static const InavLogicCondition _emptyLogicCondition = InavLogicCondition(
    enabled: false,
    activatorId: -1,
    operation: 0,
    operandAType: 0,
    operandAValue: 0,
    operandBType: 0,
    operandBValue: 0,
    flags: 0,
  );

  /// 读单条逻辑条件（MSP2_INAV_LOGIC_CONDITIONS_SINGLE = 0x203B）。
  Future<InavLogicCondition?> readLogicCondition(int index) async {
    try {
      final resp = await _client.request(
        code: MspCodes.msp2InavLogicConditionsSingle,
        payload: Uint8List.fromList([index & 0xFF]),
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 600),
        retries: 1,
      );
      final d = resp.payload;
      if (resp.isUnsupported || d.length < 14) return null;
      final bd = ByteData.sublistView(d);
      // 与固件 mspFcLogicConditionCommand() 的写出顺序一致：
      // enabled u8 | activatorId u8 | operation u8 | A.type u8 | A.value i32
      // | B.type u8 | B.value i32 | flags u8  => 共 14 字节
      return InavLogicCondition(
        enabled: bd.getUint8(0) != 0,
        activatorId: bd.getInt8(1),
        operation: bd.getUint8(2),
        operandAType: bd.getUint8(3),
        operandAValue: bd.getInt32(4, Endian.little),
        operandBType: bd.getUint8(8),
        operandBValue: bd.getInt32(9, Endian.little),
        flags: bd.getInt8(13),
      );
    } catch (_) {
      return null;
    }
  }

  /// 读「已配置」位图（MSP2_INAV_LOGIC_CONDITIONS_CONFIGURED = 0x203C）。
  /// 返回 null 表示固件不支持，调用方应退化为逐条全读。
  Future<Set<int>?> readConfiguredLogicConditionIndices() async {
    try {
      final resp = await _client.request(
        code: MspCodes.msp2InavLogicConditionsConfigured,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 600),
        retries: 1,
      );
      if (resp.isUnsupported || resp.payload.length < 8) return null;
      final bd = ByteData.sublistView(resp.payload);
      final mask = bd.getUint32(0, Endian.little) |
          (bd.getUint32(4, Endian.little) << 32);
      return {
        for (var i = 0; i < maxLogicConditions; i++)
          if (((mask >> i) & 1) == 1) i
      };
    } catch (_) {
      return null;
    }
  }

  /// 上一次 [readLogicConditions] 里读取失败的槽位索引。
  /// 这些槽位在本地仍是「默认空条件」，如果保存时照原样写回，就会把用户真实配置
  /// 静默抹掉（一条超时 = 一条逻辑条件被清空）。调用方保存时应跳过它们。
  final Set<int> failedLogicConditionIndices = <int>{};

  Future<List<InavLogicCondition>> readLogicConditions() async {
    // 旧的批量读 MSP2_INAV_LOGIC_CONDITIONS(0x2022) 在 INAV 7.x 固件里被显式禁用
    // （fc_msp.c: `case MSP2_INAV_LOGIC_CONDITIONS: return false;`），
    // 发过去只会收到「不支持」。必须走 SINGLE 逐条读。
    final list = List<InavLogicCondition>.generate(
      maxLogicConditions,
      (_) => _emptyLogicCondition,
      growable: true,
    );
    failedLogicConditionIndices.clear();
    final configured = await readConfiguredLogicConditionIndices();
    // 位图不支持时退化为全量逐条读（64 条，一次性，可接受）
    final indices =
        configured ?? {for (var i = 0; i < maxLogicConditions; i++) i};
    for (final i in indices) {
      final c = await readLogicCondition(i);
      if (c != null) {
        list[i] = c;
      } else {
        failedLogicConditionIndices.add(i);
      }
    }
    return list;
  }

  /// 读 64 条逻辑条件的**实时值**（固件 `fc_msp.c:664` 的
  /// `MSP2_INAV_LOGIC_CONDITIONS_STATUS`，每条一个 int32）。
  ///
  /// 官方混控页的 LC 弹窗靠它画状态列：`tabs/mixer.js:1062` 起
  /// `interval.add('logic_conditions_pull', getLogicConditionsStatus, 350)`，
  /// 回调 `onStatusPullDone()` 把 `FC.LOGIC_CONDITIONS_STATUS` 喂给
  /// `FC.LOGIC_CONDITIONS.update()`（`:1085-1090`）。
  ///
  /// 返回原始 int32 而非 bool —— `raw` 操作符输出的就是数值
  /// （`js/logicCondition.js:176-211`）。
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

  Future<void> writeLogicCondition(
      {required int index, required InavLogicCondition condition}) async {
    final payload = Uint8List(15);
    payload[0] = index & 0xFF;
    payload[1] = condition.enabled ? 1 : 0;
    payload[2] = condition.activatorId & 0xFF;
    payload[3] = condition.operation & 0xFF;
    payload[4] = condition.operandAType & 0xFF;
    final bdA = ByteData.sublistView(payload, 5);
    bdA.setInt32(0, condition.operandAValue, Endian.little);
    payload[9] = condition.operandBType & 0xFF;
    final bdB = ByteData.sublistView(payload, 10);
    bdB.setInt32(0, condition.operandBValue, Endian.little);
    payload[14] = condition.flags & 0xFF;

    await _client.request(
      code: MspCodes.msp2InavSetLogicConditions,
      payload: payload,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );
  }

  Future<void> commitToEeprom() => _client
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
