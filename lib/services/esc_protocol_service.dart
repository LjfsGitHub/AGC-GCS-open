import 'package:flutter/material.dart';

import '../models/esc_protocol_profile.dart';
import '../protocol/mavlink_command_builder.dart';
import '../services/parameter_metadata_service.dart';

/// 根据固件/参数生成电调协议配置项。
class EscProtocolService {
  EscProtocolService._();
  static final EscProtocolService instance = EscProtocolService._();

  static const _apPwmTypeValues = [0, 1, 2, 3, 4, 5, 6, 7, 8];

  /// Motor1–Motor8 功能值（ArduPilot SERVOx_FUNCTION）。
  static const motorFunctions = {33, 34, 35, 36, 37, 38, 39, 40};

  /// 油门 / 差速油门。
  static const throttleFunctions = {70, 73, 74};

  static bool isDShotType(int type) => type >= 4 && type <= 7;

  int? _paramInt(Map<String, dynamic> params, String key) {
    final v = params[key];
    if (v is num) return v.toInt();
    return null;
  }

  List<EscProtocolOption> _optionsForParam(
    String paramName, {
    Locale? locale,
    int? mavType,
    int? autopilotType,
  }) {
    final meta = ParameterMetadataService.instance.getParameterMetadata(
      paramName,
      mavType: mavType,
      autopilotType: autopilotType,
      locale: locale,
    );
    final enumMap = meta?.enumValues;
    if (enumMap != null && enumMap.isNotEmpty) {
      return enumMap.entries
          .map((e) => EscProtocolOption(
                value: e.key,
                label: e.value,
              ))
          .toList()
        ..sort((a, b) => a.value.compareTo(b.value));
    }

    const fallback = {
      0: 'Normal',
      1: 'OneShot',
      2: 'OneShot125',
      3: 'Brushed',
      4: 'DShot150',
      5: 'DShot300',
      6: 'DShot600',
      7: 'DShot1200',
      8: 'PWMRange',
    };
    return _apPwmTypeValues
        .map((v) => EscProtocolOption(
              value: v,
              label: fallback[v] ?? '$v',
            ))
        .toList();
  }

  EscProtocolProfile? _profileForParam({
    required EscProtocolScope scope,
    required String paramName,
    required String title,
    String? subtitle,
    String? minKey,
    String? maxKey,
    required Map<String, dynamic> params,
    Locale? locale,
    int? mavType,
    int? autopilotType,
  }) {
    if (!params.containsKey(paramName)) return null;
    final current = _paramInt(params, paramName) ?? 0;
    return EscProtocolProfile(
      scope: scope,
      paramName: paramName,
      title: title,
      subtitle: subtitle,
      pwmMinParam: minKey,
      pwmMaxParam: maxKey,
      pwmMin: minKey != null ? _paramInt(params, minKey) : null,
      pwmMax: maxKey != null ? _paramInt(params, maxKey) : null,
      currentType: current,
      options: _optionsForParam(
        paramName,
        locale: locale,
        mavType: mavType,
        autopilotType: autopilotType,
      ),
    );
  }

  /// 查找 function 70/73/74 的 SERVO 通道号（1-based）。
  List<int> findThrottleServoChannels(Map<String, dynamic> params) {
    final out = <int>[];
    for (var i = 1; i <= 16; i++) {
      final fn = _paramInt(params, 'SERVO${i}_FUNCTION');
      if (fn != null && throttleFunctions.contains(fn)) {
        out.add(i);
      }
    }
    return out;
  }

  /// Motor1–8 通道。
  List<int> findMotorServoChannels(Map<String, dynamic> params) {
    final out = <int>[];
    for (var i = 1; i <= 16; i++) {
      final fn = _paramInt(params, 'SERVO${i}_FUNCTION');
      if (fn != null && motorFunctions.contains(fn)) {
        out.add(i);
      }
    }
    return out;
  }

  /// BLHeli/AM32 透传相关通道：油门 + 电机。
  List<int> findBlheliPassthroughChannels(Map<String, dynamic> params) {
    final set = <int>{
      ...findThrottleServoChannels(params),
      ...findMotorServoChannels(params),
    };
    final list = set.toList()..sort();
    return list;
  }

  int blhMaskForChannels(List<int> channels) {
    var mask = 0;
    for (final ch in channels) {
      if (ch >= 1 && ch <= 32) {
        mask |= 1 << (ch - 1);
      }
    }
    return mask;
  }

  bool maskCoversChannels(int mask, List<int> channels) {
    if (channels.isEmpty) return true;
    final needed = blhMaskForChannels(channels);
    return (mask & needed) == needed;
  }

  List<int> channelsFromMask(int mask, {int maxChannel = 16}) {
    final out = <int>[];
    for (var i = 0; i < maxChannel; i++) {
      if ((mask & (1 << i)) != 0) out.add(i + 1);
    }
    return out;
  }

  EscProtocolProfile? _servoBlhOverrideProfile({
    required Map<String, dynamic> params,
    required List<int> channels,
    required String title,
    Locale? locale,
    int? mavType,
    int? autopilotType,
  }) {
    if (!params.containsKey('SERVO_BLH_OTYPE')) return null;
    if (channels.isEmpty) return null;

    final current = _paramInt(params, 'SERVO_BLH_OTYPE') ?? 0;
    return EscProtocolProfile(
      scope: EscProtocolScope.servoOverride,
      paramName: 'SERVO_BLH_OTYPE',
      title: title,
      subtitle: 'S${channels.join(', S')}',
      currentType: current,
      options: _optionsForParam(
        'SERVO_BLH_OTYPE',
        locale: locale,
        mavType: mavType,
        autopilotType: autopilotType,
      ),
      blhMaskChannels: channels,
      blhMaskParam: 'SERVO_BLH_MASK',
      blhOtypeParam: 'SERVO_BLH_OTYPE',
    );
  }

  /// 构建当前连接可用的协议配置列表（Copter / Plane / Rover / QuadPlane）。
  List<EscProtocolProfile> buildProfiles({
    required int autopilotType,
    required int mavType,
    required Map<String, dynamic> parameters,
    Locale? locale,
    bool isZh = true,
  }) {
    if (autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
      return _px4Profiles(parameters, locale);
    }

    if (autopilotType != MavlinkCommandBuilder.MAV_AUTOPILOT_ARDUPILOTMEGA) {
      return const [];
    }

    final profiles = <EscProtocolProfile>[];
    final qEnable = _paramInt(parameters, 'Q_ENABLE') ?? 0;
    final hasQFrame = parameters.containsKey('Q_FRAME_TYPE') ||
        parameters.containsKey('Q_FRAME_CLASS');
    final hasQEscCal = parameters.containsKey('Q_ESC_CAL');
    final hasEscCal = parameters.containsKey('ESC_CALIBRATION');
    final throttleChannels = findThrottleServoChannels(parameters);
    final motorChannels = findMotorServoChannels(parameters);
    final blhChannels = findBlheliPassthroughChannels(parameters);

    final vtolTitle = isZh ? 'VTOL 电机输出协议' : 'VTOL motor output protocol';
    final copterTitle = isZh ? '电机输出协议' : 'Motor output protocol';
    final roverTitle = isZh ? '车船电机输出协议' : 'Rover/Boat motor protocol';
    final cruiseTitle =
        isZh ? '巡航/油门通道协议（SERVO_BLH）' : 'Throttle SERVO_BLH protocol';
    final planeEscTitle =
        isZh ? '固定翼电调协议（SERVO_BLH）' : 'Plane ESC protocol (SERVO_BLH)';
    final motorBlhTitle =
        isZh ? '电机通道协议覆盖' : 'Motor channel protocol override';

    final isPlane = mavType == 1 || mavType == 19 || mavType == 20;
    final isRover = mavType == 10 || mavType == 11 || mavType == 12;
    final isQuadPlane = hasQEscCal && (qEnable > 0 || hasQFrame);

    if (isQuadPlane) {
      final p = _profileForParam(
        scope: EscProtocolScope.vtolMotors,
        paramName: 'Q_M_PWM_TYPE',
        title: vtolTitle,
        minKey: 'Q_M_PWM_MIN',
        maxKey: 'Q_M_PWM_MAX',
        params: parameters,
        locale: locale,
        mavType: mavType,
        autopilotType: autopilotType,
      );
      if (p != null) profiles.add(p);

      final cruiseCh = throttleChannels.isNotEmpty
          ? throttleChannels
          : blhChannels;
      final blh = _servoBlhOverrideProfile(
        params: parameters,
        channels: cruiseCh,
        title: cruiseTitle,
        locale: locale,
        mavType: mavType,
        autopilotType: autopilotType,
      );
      if (blh != null) profiles.add(blh);
    } else if (hasEscCal ||
        (parameters.containsKey('MOT_PWM_TYPE') && !isPlane)) {
      final p = _profileForParam(
        scope: EscProtocolScope.copterMotors,
        paramName: 'MOT_PWM_TYPE',
        title: isRover ? roverTitle : copterTitle,
        minKey: 'MOT_PWM_MIN',
        maxKey: 'MOT_PWM_MAX',
        params: parameters,
        locale: locale,
        mavType: mavType,
        autopilotType: autopilotType,
      );
      if (p != null) profiles.add(p);

      // Rover / 多旋翼额外有油门 SERVO 时也可覆盖
      if (throttleChannels.isNotEmpty &&
          parameters.containsKey('SERVO_BLH_OTYPE')) {
        final blh = _servoBlhOverrideProfile(
          params: parameters,
          channels: throttleChannels,
          title: cruiseTitle,
          locale: locale,
          mavType: mavType,
          autopilotType: autopilotType,
        );
        if (blh != null) profiles.add(blh);
      }
    } else if (isPlane || throttleChannels.isNotEmpty || motorChannels.isNotEmpty) {
      final channels = blhChannels.isNotEmpty
          ? blhChannels
          : (throttleChannels.isNotEmpty ? throttleChannels : motorChannels);
      final blh = _servoBlhOverrideProfile(
        params: parameters,
        channels: channels,
        title: isPlane ? planeEscTitle : motorBlhTitle,
        locale: locale,
        mavType: mavType,
        autopilotType: autopilotType,
      );
      if (blh != null) {
        profiles.add(blh);
      } else if (parameters.containsKey('MOT_PWM_TYPE')) {
        final p = _profileForParam(
          scope: EscProtocolScope.copterMotors,
          paramName: 'MOT_PWM_TYPE',
          title: copterTitle,
          minKey: 'MOT_PWM_MIN',
          maxKey: 'MOT_PWM_MAX',
          params: parameters,
          locale: locale,
          mavType: mavType,
          autopilotType: autopilotType,
        );
        if (p != null) profiles.add(p);
      }
    }

    if (profiles.isEmpty && parameters.containsKey('MOT_PWM_TYPE')) {
      final p = _profileForParam(
        scope: EscProtocolScope.copterMotors,
        paramName: 'MOT_PWM_TYPE',
        title: isRover ? roverTitle : copterTitle,
        minKey: 'MOT_PWM_MIN',
        maxKey: 'MOT_PWM_MAX',
        params: parameters,
        locale: locale,
        mavType: mavType,
        autopilotType: autopilotType,
      );
      if (p != null) profiles.add(p);
    }

    // 参数未加载时仍给出 SERVO_BLH_OTYPE 占位（便于用户知悉）
    if (profiles.isEmpty && parameters.containsKey('SERVO_BLH_OTYPE')) {
      final ch = blhChannels.isNotEmpty ? blhChannels : <int>[3];
      final blh = _servoBlhOverrideProfile(
        params: parameters,
        channels: ch,
        title: planeEscTitle,
        locale: locale,
        mavType: mavType,
        autopilotType: autopilotType,
      );
      if (blh != null) profiles.add(blh);
    }

    return profiles;
  }

  List<EscProtocolProfile> _px4Profiles(
    Map<String, dynamic> params,
    Locale? locale,
  ) {
    final profiles = <EscProtocolProfile>[];

    if (params.containsKey('PWM_MIN') || params.containsKey('PWM_MAX')) {
      profiles.add(
        EscProtocolProfile(
          scope: EscProtocolScope.px4Actuator,
          paramName: 'PWM_MIN',
          title: 'PWM',
          pwmMinParam: 'PWM_MIN',
          pwmMaxParam: 'PWM_MAX',
          pwmMin: _paramInt(params, 'PWM_MIN'),
          pwmMax: _paramInt(params, 'PWM_MAX'),
          currentType: 0,
          options: const [],
          requiresReboot: false,
        ),
      );
    }

    for (final key in ['UAVCAN_ENABLE', 'DSHOT_CONFIG', 'SYS_USE_IO']) {
      if (!params.containsKey(key)) continue;
      final current = _paramInt(params, key) ?? 0;
      final opts = _optionsForParam(key, locale: locale);
      if (opts.isEmpty) continue;
      profiles.add(
        EscProtocolProfile(
          scope: EscProtocolScope.px4Actuator,
          paramName: key,
          title: key,
          currentType: current,
          options: opts,
        ),
      );
    }

    return profiles;
  }

  /// 写入协议类型；SERVO 覆盖时同时写 MASK。
  Future<bool> applyProfile(
    EscProtocolProfile profile,
    int newType,
    Future<bool> Function(String name, double value) setParameterSync,
  ) async {
    if (profile.scope == EscProtocolScope.servoOverride) {
      final channels = profile.blhMaskChannels;
      if (channels != null && channels.isNotEmpty) {
        final mask = blhMaskForChannels(channels);
        final maskOk = await setParameterSync('SERVO_BLH_MASK', mask.toDouble());
        if (!maskOk) return false;
      }
      return setParameterSync('SERVO_BLH_OTYPE', newType.toDouble());
    }

    if (profile.options.isEmpty) return false;
    return setParameterSync(profile.paramName, newType.toDouble());
  }

  /// 一键准备 AM32 透传：DShot + MASK/AUTO。
  Future<bool> applyAm32PassthroughReady({
    required int mavType,
    required Map<String, dynamic> parameters,
    required Future<bool> Function(String name, double value) setParameterSync,
    int dshotType = 6, // DShot600
  }) async {
    final isPlane = mavType == 1 || mavType == 19 || mavType == 20;
    final isQuadPlane = (parameters['Q_ENABLE'] as num?)?.toInt() == 1 ||
        parameters.containsKey('Q_FRAME_CLASS');
    final channels = findBlheliPassthroughChannels(parameters);

    var ok = true;
    if (isQuadPlane && parameters.containsKey('Q_M_PWM_TYPE')) {
      ok = await setParameterSync('Q_M_PWM_TYPE', dshotType.toDouble()) && ok;
    } else if (parameters.containsKey('MOT_PWM_TYPE') && !isPlane) {
      ok = await setParameterSync('MOT_PWM_TYPE', dshotType.toDouble()) && ok;
    }

    if (parameters.containsKey('SERVO_BLH_OTYPE') &&
        (isPlane || channels.isNotEmpty)) {
      final useCh = channels.isNotEmpty ? channels : findThrottleServoChannels(parameters);
      if (useCh.isNotEmpty) {
        ok = await setParameterSync(
              'SERVO_BLH_MASK',
              blhMaskForChannels(useCh).toDouble(),
            ) &&
            ok;
      }
      ok = await setParameterSync('SERVO_BLH_OTYPE', dshotType.toDouble()) && ok;
    }

    if (parameters.containsKey('SERVO_BLH_AUTO') && !isPlane) {
      ok = await setParameterSync('SERVO_BLH_AUTO', 1) && ok;
    }

    return ok;
  }
}
