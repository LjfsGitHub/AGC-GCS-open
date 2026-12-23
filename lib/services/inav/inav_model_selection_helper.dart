import 'dart:typed_data';

import '../../protocol/msp/msp_frame.dart';
import '../connection_service.dart';
import '../msp/msp_client.dart';
import '../msp/msp_codes.dart';
import 'mixer_service.dart';
import '../../models/inav/inav_mixer_models.dart';
import '../../models/inav/inav_mixer_presets.dart';
import '../../models/inav/inav_outputs_models.dart';

/// 检测 INAV 是否尚未选择机型（appliedMixerPreset < 0）。
/// 用于连接后引导用户先选机型再进入配置器。
/// 读取失败或超时时返回 false，避免阻塞进入配置器。
Future<bool> inavNeedsModelSelection(ConnectionService cs) async {
  if (!cs.isConnected) return false;
  final client = MspClient(connectionService: cs);
  try {
    client.start();
    final resp = await client
        .request(
          code: MspCodes.msp2InavMixer,
          version: MspProtocolVersion.v2,
          timeout: const Duration(milliseconds: 900),
          retries: 1,
        )
        .timeout(const Duration(seconds: 2));
    final d = resp.payload;
    if (d.length < 7) return false;
    final bd = ByteData.sublistView(d);
    final appliedMixerPreset = bd.getInt16(5, Endian.little);
    return appliedMixerPreset < 0;
  } catch (_) {
    return false;
  } finally {
    client.stop();
  }
}

/// 仅写入平台类型与混音预设（及对应 motor/servo 规则），不依赖完整 load。
/// 用于“机型选择”流程：用户选平台+预设后一次性写入并可选重启。
Future<void> inavApplyPresetOnly({
  required ConnectionService cs,
  required int platformType,
  required int presetId,
  bool commitAndReboot = true,
}) async {
  final preset = InavMixerPresets.byId(presetId);
  if (preset == null) throw StateError('Unknown preset id: $presetId');

  final client = MspClient(connectionService: cs);
  client.start();
  try {
    final service = InavMixerService(client);
    final numMotors = preset.motorMixer.length;
    final numServos = preset.servoMixer.length;

    final cfg = InavMixerConfigV2(
      yawMotorDirection: 0,
      yawJumpPreventionLimit: 0,
      motorStopOnLow: 0,
      platformType: platformType,
      hasFlaps: preset.hasFlaps ? 1 : 0,
      appliedMixerPreset: presetId,
      numberOfMotors: numMotors,
      numberOfServos: numServos,
    );
    await service.writeMixerConfigV2(cfg);

    for (var i = 0; i < preset.motorMixer.length; i++) {
      await service.writeMotorMixRule(index: i, rule: preset.motorMixer[i]);
    }
    for (var i = 0; i < preset.servoMixer.length; i++) {
      await service.writeServoMixRule(index: i, rule: preset.servoMixer[i]);
    }

    if (commitAndReboot) {
      await service.commitToEeprom();
      await service.reboot();
    }
  } finally {
    client.stop();
  }
}
