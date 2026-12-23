import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import '../../providers/telemetry_provider.dart';
import '../../models/telemetry_data.dart';
import '../../services/connection_service.dart';
import '../../protocol/mavlink_command_builder.dart';
import '../../protocol/mavlink_data_decoder.dart' as md;
import '../../services/alert_service.dart';
import '../../services/voice_service.dart';
import '../../services/guided_move_service.dart';
import '../../utils/vehicle_type_detector.dart';
import '../../firmware/firmware_plugin_registry.dart';
import '../../firmware/px4/px4_custom_mode.dart';
import '../../protocol/mavlink_command_builder.dart';
import 'voice_command_parser.dart';
import 'voice_control_preferences.dart';
import 'voice_query_handler.dart';
import '../../utils/app_text.dart';

/// 语音命令执行；解锁/上锁/起飞/降落仅在 [VoiceControlPreferences.allowArmTakeoffLandViaVoice] 开启时可用。
class VoiceCommandExecutor {
  static VoiceCommandExecutor? _instance;
  static VoiceCommandExecutor get instance {
    _instance ??= VoiceCommandExecutor._();
    return _instance!;
  }

  VoiceCommandExecutor._();

  final ConnectionService _connectionService = ConnectionService();
  final AlertService _alertService = AlertService();
  final VoiceService _voiceService = VoiceService();
  final VoiceControlPreferences _prefs = VoiceControlPreferences.instance;

  int _rtlMode(TelemetryData telem, VehicleType vt) {
    return FirmwarePluginRegistry.current.rtlModeValue(
      mavType: telem.mavType,
      firmwareName: telem.firmwareName,
    );
  }

  /// 执行解析结果（问答或控制）。
  Future<bool> executeParsed(
    ParsedVoiceInput input,
    TelemetryProvider provider,
  ) async {
    await _prefs.ensureInit();
    if (!_prefs.enabled) {
      _feedback(false, AppText.ui('语音控制已关闭'));
      return false;
    }

    if (!_voiceService.isInitialized) await _voiceService.init();

    if (!_connectionService.isConnected) {
      _alertService.addAlert(3, AppText.ui('未连接，无法执行命令'), 'VOICE_CONTROL');
      _voiceService.speak(AppText.ui('未连接，无法执行命令'), priority: true);
      return false;
    }

    if (input.isQuery) {
      if (input.queryType == VoiceQueryType.unknown) {
        _feedback(false, AppText.ui('无法识别问题'));
        return false;
      }
      await VoiceQueryHandler.instance.answer(input, provider);
      return true;
    }

    if (input.controlIntent == VoiceControlIntent.unknown) {
      _alertService.addAlert(
          4, '${AppText.ui('无法识别命令: ')}${input.originalText}', 'VOICE_CONTROL');
      _voiceService.speak(AppText.ui('无法识别命令'), priority: true);
      return false;
    }

    if (!validateParsed(input, provider.telemetryData)) {
      _voiceService.speak(AppText.ui('当前状态不允许执行该命令'), priority: true);
      return false;
    }

    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;
    final telem = provider.telemetryData;
    final vehicleType = VehicleTypeDetector.detectVehicleType(
      provider.parameters,
      telem.mavType,
      firmwareVersion: telem.firmwareVersion,
      firmwareName: telem.firmwareName,
    );

    try {
      switch (input.controlIntent) {
        case VoiceControlIntent.rtl:
          final mode = _rtlMode(telem, vehicleType);
          final cmdId = FirmwarePluginRegistry.isPx4 ? 11 : 176;
          final ok = await MavlinkCommandBuilder.sendSetModeCommand(
            _connectionService,
            targetSystem,
            targetComponent,
            mode,
            autopilotType: telem.autopilotType,
            onCommandSent: () => provider.markCommandSent(cmdId),
          );
          _feedback(ok, ok ? '返航模式已发送' : AppText.ui('返航命令发送失败'));
          return ok;

        case VoiceControlIntent.setFlightMode:
          if (!_prefs.allowModeSwitch) {
            _feedback(false, AppText.ui('未允许语音切换模式'));
            return false;
          }
          final kw = input.modeKeyword;
          if (kw == null) {
            _feedback(false, AppText.ui('未识别目标模式'));
            return false;
          }
          int? modeVal = VoiceFlightModeLexicon.resolveMode(kw, vehicleType);
          if (modeVal == null &&
              telem.autopilotType ==
                  MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
            final modes = FirmwarePluginRegistry.current.settableFlightModes(
              mavType: telem.mavType,
              firmwareName: telem.firmwareName,
            );
            final lower = kw.toLowerCase();
            for (final m in modes) {
              if (m.label.toLowerCase().contains(lower) ||
                  lower.contains(m.label.toLowerCase())) {
                modeVal = m.customMode;
                break;
              }
            }
          }
          if (modeVal == null) {
            _feedback(false, AppText.ui('该机型不支持此模式'));
            return false;
          }
          if (_prefs.isModeDisallowedForVoice(modeVal, telem.mavType)) {
            _feedback(false, AppText.ui('语音不支持切换到该模式'));
            return false;
          }
          final cmdId = FirmwarePluginRegistry.isPx4 ? 11 : 176;
          final ok = await MavlinkCommandBuilder.sendSetModeCommand(
            _connectionService,
            targetSystem,
            targetComponent,
            modeVal,
            autopilotType: telem.autopilotType,
            onCommandSent: () => provider.markCommandSent(cmdId),
          );
          _feedback(ok, ok ? '模式切换已发送' : AppText.ui('模式切换失败'));
          return ok;

        case VoiceControlIntent.flyHeadingDistance:
          final card = input.cardinal;
          final dist = input.numericValue;
          final rel = input.relativeNav;
          if (dist == null || dist <= 0) {
            _feedback(false, AppText.ui('请说明方向与距离'));
            return false;
          }
          if (card == null && rel == VoiceRelativeNav.none) {
            _feedback(false, AppText.ui('请说明方向与距离'));
            return false;
          }
          if (telem.latitude.abs() < 1e-6 && telem.longitude.abs() < 1e-6) {
            _feedback(false, AppText.ui('当前位置无效'));
            return false;
          }
          final headingDeg = _headingDegForFly(input, telem);
          final target = GuidedMoveService.offsetByHeadingM(
            telem.latitude,
            telem.longitude,
            headingDeg,
            dist,
          );
          final alt = telem.relativeAltitudeM > 0
              ? telem.relativeAltitudeM
              : (telem.altitudeM > 0 ? telem.altitudeM : 30.0);
          final ok = await GuidedMoveService.setGuidedAndFlyTo(
            _connectionService,
            provider,
            target.lat,
            target.lon,
            alt,
            maxDistanceM: _prefs.maxGuidedDistanceM,
            onModeCommandSent: () => provider.markCommandSent(_cmdIdForMode(provider)),
          );
          _feedback(ok, ok ? '已发送引导飞行' : AppText.ui('引导飞行发送失败'));
          return ok;

        case VoiceControlIntent.altitudeRelative:
          final delta = input.numericValue;
          if (delta == null || delta == 0) {
            _feedback(false, AppText.ui('请说明上升或下降高度'));
            return false;
          }
          if (telem.latitude.abs() < 1e-6 && telem.longitude.abs() < 1e-6) {
            _feedback(false, AppText.ui('当前位置无效'));
            return false;
          }
          final baseAlt = telem.relativeAltitudeM > 0
              ? telem.relativeAltitudeM
              : telem.altitudeM;
          final targetAlt = baseAlt + delta;
          if (targetAlt <= 0) {
            _feedback(false, AppText.ui('目标高度无效'));
            return false;
          }
          final ok = await GuidedMoveService.setGuidedAndFlyTo(
            _connectionService,
            provider,
            telem.latitude,
            telem.longitude,
            targetAlt,
            maxDistanceM: _prefs.maxGuidedDistanceM,
            onModeCommandSent: () => provider.markCommandSent(_cmdIdForMode(provider)),
          );
          _feedback(ok, ok ? '已发送高度调整' : AppText.ui('高度指令发送失败'));
          return ok;

        case VoiceControlIntent.altitudeAbsolute:
          final absAlt = input.numericValue;
          if (absAlt == null || absAlt <= 0) {
            _feedback(false, AppText.ui('请说明目标高度'));
            return false;
          }
          if (telem.latitude.abs() < 1e-6 && telem.longitude.abs() < 1e-6) {
            _feedback(false, AppText.ui('当前位置无效'));
            return false;
          }
          final okAbs = await GuidedMoveService.setGuidedAndFlyTo(
            _connectionService,
            provider,
            telem.latitude,
            telem.longitude,
            absAlt,
            maxDistanceM: _prefs.maxGuidedDistanceM,
            onModeCommandSent: () => provider.markCommandSent(_cmdIdForMode(provider)),
          );
          _feedback(okAbs, okAbs ? '已发送定高飞行' : AppText.ui('定高指令发送失败'));
          return okAbs;

        case VoiceControlIntent.setYawHeading:
          if (telem.latitude.abs() < 1e-6 && telem.longitude.abs() < 1e-6) {
            _feedback(false, AppText.ui('当前位置无效'));
            return false;
          }
          final yawDeg = input.numericValue ?? input.cardinal?.headingDegrees;
          if (yawDeg == null) {
            _feedback(false, AppText.ui('请说明航向'));
            return false;
          }
          final altYaw = telem.relativeAltitudeM > 0
              ? telem.relativeAltitudeM
              : (telem.altitudeM > 0 ? telem.altitudeM : 30.0);
          final okYaw = await GuidedMoveService.setGuidedAndFlyTo(
            _connectionService,
            provider,
            telem.latitude,
            telem.longitude,
            altYaw,
            maxDistanceM: _prefs.maxGuidedDistanceM,
            onModeCommandSent: () => provider.markCommandSent(_cmdIdForMode(provider)),
            yawDeg: _normalizeHeadingDeg(yawDeg),
          );
          _feedback(okYaw, okYaw ? '已发送航向指令' : AppText.ui('航向指令发送失败'));
          return okYaw;

        case VoiceControlIntent.arm:
          final okArm = await MavlinkCommandBuilder.sendArmCommand(
            _connectionService,
            targetSystem,
            targetComponent,
            onCommandSent: () => provider.markCommandSent(400),
          );
          _feedback(okArm, okArm ? '解锁命令已发送' : AppText.ui('解锁命令发送失败'));
          return okArm;

        case VoiceControlIntent.disarm:
          final okDis = await MavlinkCommandBuilder.sendDisarmCommand(
            _connectionService,
            targetSystem,
            targetComponent,
            onCommandSent: () => provider.markCommandSent(400),
          );
          _feedback(okDis, okDis ? '上锁命令已发送' : AppText.ui('上锁命令发送失败'));
          return okDis;

        case VoiceControlIntent.takeoff:
          final altTo = input.numericValue ?? 10.0;
          if (altTo <= 0) {
            _feedback(false, AppText.ui('起飞高度无效'));
            return false;
          }
          final okTo = await MavlinkCommandBuilder.sendTakeoffCommand(
            _connectionService,
            targetSystem,
            targetComponent,
            altTo,
            onCommandSent: () => provider.markCommandSent(22),
          );
          _feedback(okTo, okTo ? '起飞命令已发送' : AppText.ui('起飞命令发送失败'));
          return okTo;

        case VoiceControlIntent.land:
          final ap = provider.telemetryData.autopilotType;
          final isPx4 = ap == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4;
          final cmdId = isPx4 ? 11 : 176;
          final landMode = isPx4
              ? FirmwarePluginRegistry.current
                  .landModeValue(mavType: telem.mavType)
              : switch (vehicleType) {
                  VehicleType.copter ||
                  VehicleType.helicopter =>
                    md.MAVLinkDataDecoder.COPTER_MODE_LAND,
                  VehicleType.plane ||
                  VehicleType.vtol =>
                    md.MAVLinkDataDecoder.PLANE_MODE_QLAND,
                  _ => -1,
                };
          if (landMode < 0) {
            _feedback(false, AppText.ui('当前机型不支持语音降落'));
            return false;
          }
          final okLand = await MavlinkCommandBuilder.sendSetModeCommand(
            _connectionService,
            targetSystem,
            targetComponent,
            landMode,
            autopilotType: ap,
            onCommandSent: () => provider.markCommandSent(cmdId),
          );
          _feedback(okLand, okLand ? '降落模式已发送' : AppText.ui('降落命令发送失败'));
          return okLand;

        case VoiceControlIntent.orbitHere:
          final r = input.numericValue ?? _prefs.defaultOrbitRadiusM;
          if (r <= 0 || r > 2000) {
            _feedback(false, AppText.ui('环绕半径无效'));
            return false;
          }
          if (telem.latitude.abs() < 1e-6 && telem.longitude.abs() < 1e-6) {
            _feedback(false, AppText.ui('当前位置无效'));
            return false;
          }
          final alt = telem.relativeAltitudeM > 0
              ? telem.relativeAltitudeM
              : telem.altitudeM;
          final ap = provider.telemetryData.autopilotType;
          final isPx4 = ap == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4;
          if (isPx4) {
            // PX4 orbit 先切 posCtlOrbit 模式
            final modeOk = await MavlinkCommandBuilder.sendSetModeCommand(
              _connectionService,
              targetSystem,
              targetComponent,
              Px4CustomMode.posCtlOrbit,
              autopilotType: ap,
              onCommandSent: () => provider.markCommandSent(11),
            );
            if (!modeOk) {
              _feedback(false, AppText.ui('环绕模式切换失败'));
              return false;
            }
          }
          final ok = await MavlinkCommandBuilder.sendOrbitCommand(
            _connectionService,
            targetSystem,
            targetComponent,
            telem.latitude,
            telem.longitude,
            r,
            yaw: double.nan,
            altitude: alt > 0 ? alt : null,
            onCommandSent: () => provider.markCommandSent(isPx4 ? 11 : 34),
          );
          _feedback(ok, ok ? '环绕命令已发送' : AppText.ui('环绕命令失败'));
          return ok;

        case VoiceControlIntent.pauseMission:
          final ok = await MavlinkCommandBuilder.sendPauseCommand(
            _connectionService,
            targetSystem,
            targetComponent,
            true,
            onCommandSent: () => provider.markCommandSent(193),
          );
          _feedback(ok, ok ? '暂停命令已发送' : AppText.ui('暂停命令失败'));
          return ok;

        case VoiceControlIntent.resumeMission:
          final ok = await MavlinkCommandBuilder.sendPauseCommand(
            _connectionService,
            targetSystem,
            targetComponent,
            false,
            onCommandSent: () => provider.markCommandSent(193),
          );
          _feedback(ok, ok ? '继续命令已发送' : AppText.ui('继续命令失败'));
          return ok;

        case VoiceControlIntent.requestHomeRefresh:
          final ok = await MavlinkCommandBuilder.sendRequestHomePosition(
            _connectionService,
            targetSystem,
            targetComponent,
          );
          _feedback(ok, ok ? '已请求 Home 位置' : AppText.ui('请求 Home 失败'));
          return ok;

        case VoiceControlIntent.unknown:
          return false;
      }
    } catch (e) {
      debugPrint('❌ [VoiceCommandExecutor] $e');
      _alertService.addAlert(3, '${AppText.ui('执行命令异常: ')}${e}', 'VOICE_CONTROL');
      _voiceService.speak(AppText.ui('执行命令异常'), priority: true);
      return false;
    }
  }

  /// 绝对方位角 0–360°（正北为 0，顺时针）。
  double _headingDegForFly(ParsedVoiceInput input, TelemetryData telem) {
    if (input.relativeNav != VoiceRelativeNav.none) {
      final yawDeg = telem.yaw * 180.0 / math.pi;
      final delta = switch (input.relativeNav) {
        VoiceRelativeNav.forward => 0.0,
        VoiceRelativeNav.right => 90.0,
        VoiceRelativeNav.back => 180.0,
        VoiceRelativeNav.left => -90.0,
        _ => 0.0,
      };
      return _normalizeHeadingDeg(yawDeg + delta);
    }
    return input.cardinal!.headingDegrees;
  }

  double _normalizeHeadingDeg(double deg) {
    var x = deg % 360.0;
    if (x < 0) x += 360.0;
    return x;
  }

  void _feedback(bool ok, String msg) {
    if (ok) {
      _alertService.addAlert(6, msg, 'VOICE_CONTROL');
    } else {
      _alertService.addAlert(3, msg, 'VOICE_CONTROL');
    }
    _voiceService.speak(msg, priority: true);
  }

  /// 校验是否允许执行（已连接在外层检查）。
  bool validateParsed(ParsedVoiceInput input, TelemetryData telemetryData) {
    if (input.isQuery) return true;

    if ([
      VoiceControlIntent.arm,
      VoiceControlIntent.disarm,
      VoiceControlIntent.takeoff,
      VoiceControlIntent.land,
    ].contains(input.controlIntent)) {
      if (!_prefs.allowArmTakeoffLandViaVoice) return false;
    }

    final needArm = [
      VoiceControlIntent.flyHeadingDistance,
      VoiceControlIntent.altitudeRelative,
      VoiceControlIntent.altitudeAbsolute,
      VoiceControlIntent.setYawHeading,
      VoiceControlIntent.orbitHere,
      VoiceControlIntent.pauseMission,
      VoiceControlIntent.resumeMission,
    ];

    if (_prefs.guidedRequiresArmed &&
        needArm.contains(input.controlIntent) &&
        !telemetryData.isArmed) {
      return false;
    }

    return true;
  }

  int _cmdIdForMode(TelemetryProvider p) =>
      p.telemetryData.autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4 ? 11 : 176;
}
