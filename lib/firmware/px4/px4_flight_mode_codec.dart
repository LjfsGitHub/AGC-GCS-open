import '../../protocol/mavlink_data_decoder.dart';
import 'px4_custom_mode.dart';

/// PX4 HEARTBEAT custom_mode 解码与可切换模式列表。
class Px4FlightModeCodec {
  Px4FlightModeCodec._();

  static const Map<int, String> _modeLabels = {
    Px4CustomMode.manual: 'MANUAL',
    Px4CustomMode.stabilized: 'STABILIZED',
    Px4CustomMode.acro: 'ACRO',
    Px4CustomMode.rattitude: 'RATTITUDE',
    Px4CustomMode.altCtl: 'ALTCTL',
    Px4CustomMode.offboard: 'OFFBOARD',
    Px4CustomMode.posCtlPosctl: 'POSCTL',
    Px4CustomMode.posCtlOrbit: 'ORBIT',
    Px4CustomMode.autoLoiter: 'LOITER',
    Px4CustomMode.autoMission: 'MISSION',
    Px4CustomMode.autoRtl: 'RTL',
    Px4CustomMode.autoLand: 'LAND',
    Px4CustomMode.autoFollowTarget: 'FOLLOW',
    Px4CustomMode.autoPrecland: 'PRECLAND',
    Px4CustomMode.autoReady: 'READY',
    Px4CustomMode.autoRtgs: 'RTGS',
    Px4CustomMode.autoTakeoff: 'TAKEOFF',
  };

  /// 用户可主动切换的模式（对齐 QGC PX4FirmwarePlugin canBeSet）。
  static const List<MapEntry<int, String>> settableModes = [
    MapEntry(Px4CustomMode.manual, 'MANUAL'),
    MapEntry(Px4CustomMode.stabilized, 'STABILIZED'),
    MapEntry(Px4CustomMode.acro, 'ACRO'),
    MapEntry(Px4CustomMode.rattitude, 'RATTITUDE'),
    MapEntry(Px4CustomMode.altCtl, 'ALTCTL'),
    MapEntry(Px4CustomMode.offboard, 'OFFBOARD'),
    MapEntry(Px4CustomMode.posCtlPosctl, 'POSCTL'),
    MapEntry(Px4CustomMode.autoLoiter, 'LOITER'),
    MapEntry(Px4CustomMode.autoMission, 'MISSION'),
    MapEntry(Px4CustomMode.autoRtl, 'RTL'),
    MapEntry(Px4CustomMode.autoPrecland, 'PRECLAND'),
  ];

  static String? labelForCustomMode(int customMode) {
    if (_modeLabels.containsKey(customMode)) {
      return _modeLabels[customMode];
    }
    final main = Px4CustomMode.mainModeFromCustom(customMode);
    final sub = Px4CustomMode.subModeFromCustom(customMode);
    if (main == Px4MainMode.auto) {
      return 'AUTO($sub)';
    }
    if (main == Px4MainMode.posCtl) {
      return sub == Px4SubModePosCtl.orbit ? 'ORBIT' : 'POSCTL';
    }
    for (final e in _modeLabels.entries) {
      if (Px4CustomMode.mainModeFromCustom(e.key) == main &&
          Px4CustomMode.subModeFromCustom(e.key) == 0 &&
          sub == 0) {
        return e.value;
      }
    }
    return null;
  }

  static FlyMode? flyModeFromCustomMode(int customMode) {
    switch (customMode) {
      case Px4CustomMode.manual:
        return FlyMode.MANUAL;
      case Px4CustomMode.stabilized:
      case Px4CustomMode.rattitude:
        return FlyMode.STABILIZE;
      case Px4CustomMode.acro:
        return FlyMode.ACRO;
      case Px4CustomMode.altCtl:
        return FlyMode.ALTHOLD;
      case Px4CustomMode.posCtlPosctl:
      case Px4CustomMode.posCtlOrbit:
        return FlyMode.HOLD;
      case Px4CustomMode.offboard:
        return FlyMode.AUTONOMOUS;
      case Px4CustomMode.autoMission:
        return FlyMode.MISSION;
      case Px4CustomMode.autoRtl:
        return FlyMode.RTH;
      case Px4CustomMode.autoLoiter:
        return FlyMode.LOITER;
      case Px4CustomMode.autoLand:
        return FlyMode.LAND;
      case Px4CustomMode.autoTakeoff:
        return FlyMode.TAKEOFF;
      case Px4CustomMode.autoFollowTarget:
        return FlyMode.GUIDED;
      default:
        final main = Px4CustomMode.mainModeFromCustom(customMode);
        if (main == Px4MainMode.auto) return FlyMode.MISSION;
        if (main == Px4MainMode.manual) return FlyMode.MANUAL;
        if (main == Px4MainMode.stabilized) return FlyMode.STABILIZE;
        if (main == Px4MainMode.acro) return FlyMode.ACRO;
        if (main == Px4MainMode.altCtl) return FlyMode.ALTHOLD;
        if (main == Px4MainMode.posCtl) return FlyMode.HOLD;
        return null;
    }
  }

  static int rtlCustomMode() => Px4CustomMode.autoRtl;

  static int landCustomMode() => Px4CustomMode.autoLand;

  static int missionCustomMode() => Px4CustomMode.autoMission;

  /// `COM_FLTMODEn` 参数存的是 main_mode（1–9），不是完整 custom_mode。
  static int comFltmodeParamValue(int customMode) =>
      Px4CustomMode.mainModeFromCustom(customMode);

  static bool paramMatchesCustomMode(int paramValue, int customMode) =>
      paramValue == comFltmodeParamValue(customMode) ||
      paramValue == customMode;

  static int? customModeFromComFltmodeParam(int paramValue) {
    for (final e in settableModes) {
      if (comFltmodeParamValue(e.key) == paramValue) return e.key;
    }
    if (paramValue > 0 && paramValue <= 9) return paramValue << 16;
    return null;
  }
}
