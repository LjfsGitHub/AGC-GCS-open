import '../../utils/app_text.dart';
/// RC 通道功能轴（对齐 QGC Joystick::AxisFunction_t）。
enum RcFunction {
  roll,
  pitch,
  yaw,
  throttle,
  gimbalPitch,
  gimbalYaw,
  aux5,
  aux6,
  aux7,
  aux8,
  aux9,
  aux10,
  aux11,
  aux12,
  aux13,
  aux14,
  aux15,
  aux16,
}

/// 四主通道 roll/pitch/yaw/throttle。
const List<RcFunction> rcPrimaryFour = [
  RcFunction.roll,
  RcFunction.pitch,
  RcFunction.yaw,
  RcFunction.throttle,
];

/// RC 辅助通道 CH5–CH16（轴/按键均可映射）。
const List<RcFunction> rcAuxChannelsCh5to16 = [
  RcFunction.aux5,
  RcFunction.aux6,
  RcFunction.aux7,
  RcFunction.aux8,
  RcFunction.aux9,
  RcFunction.aux10,
  RcFunction.aux11,
  RcFunction.aux12,
  RcFunction.aux13,
  RcFunction.aux14,
  RcFunction.aux15,
  RcFunction.aux16,
];

int rcFunctionToChannel(RcFunction fn) {
  switch (fn) {
    case RcFunction.aux5:
      return 5;
    case RcFunction.aux6:
      return 6;
    case RcFunction.aux7:
      return 7;
    case RcFunction.aux8:
      return 8;
    case RcFunction.aux9:
      return 9;
    case RcFunction.aux10:
      return 10;
    case RcFunction.aux11:
      return 11;
    case RcFunction.aux12:
      return 12;
    case RcFunction.aux13:
      return 13;
    case RcFunction.aux14:
      return 14;
    case RcFunction.aux15:
      return 15;
    case RcFunction.aux16:
      return 16;
    default:
      return 0;
  }
}

extension RcFunctionX on RcFunction {
  String get storageKey => name;

  String labelZh() {
    switch (this) {
      case RcFunction.roll:
        return AppText.ui('横滚');
      case RcFunction.pitch:
        return AppText.ui('俯仰');
      case RcFunction.yaw:
        return AppText.ui('偏航');
      case RcFunction.throttle:
        return AppText.ui('油门');
      case RcFunction.gimbalPitch:
        return AppText.ui('云台俯仰');
      case RcFunction.gimbalYaw:
        return AppText.ui('云台偏航');
      case RcFunction.aux5:
        return AppText.ui('辅助 CH5');
      case RcFunction.aux6:
        return AppText.ui('辅助 CH6');
      case RcFunction.aux7:
        return AppText.ui('辅助 CH7');
      case RcFunction.aux8:
        return AppText.ui('辅助 CH8');
      case RcFunction.aux9:
        return AppText.ui('辅助 CH9');
      case RcFunction.aux10:
        return AppText.ui('辅助 CH10');
      case RcFunction.aux11:
        return 'CH11';
      case RcFunction.aux12:
        return 'CH12';
      case RcFunction.aux13:
        return 'CH13';
      case RcFunction.aux14:
        return 'CH14';
      case RcFunction.aux15:
        return 'CH15';
      case RcFunction.aux16:
        return 'CH16';
    }
  }

  String labelEn() {
    switch (this) {
      case RcFunction.roll:
        return 'Roll';
      case RcFunction.pitch:
        return 'Pitch';
      case RcFunction.yaw:
        return 'Yaw';
      case RcFunction.throttle:
        return 'Throttle';
      case RcFunction.gimbalPitch:
        return 'Gimbal Pitch';
      case RcFunction.gimbalYaw:
        return 'Gimbal Yaw';
      case RcFunction.aux5:
        return 'CH5';
      case RcFunction.aux6:
        return 'CH6';
      case RcFunction.aux7:
        return 'CH7';
      case RcFunction.aux8:
        return 'CH8';
      case RcFunction.aux9:
        return 'CH9';
      case RcFunction.aux10:
        return 'CH10';
      case RcFunction.aux11:
        return 'CH11';
      case RcFunction.aux12:
        return 'CH12';
      case RcFunction.aux13:
        return 'CH13';
      case RcFunction.aux14:
        return 'CH14';
      case RcFunction.aux15:
        return 'CH15';
      case RcFunction.aux16:
        return 'CH16';
    }
  }
}

/// 发射机摇杆模式（TX1–4，对齐 QGC）。
enum TxStickMode {
  mode1,
  mode2,
  mode3,
  mode4,
}

extension TxStickModeX on TxStickMode {
  int get number => index + 1;

  String layoutZh() {
    switch (this) {
      case TxStickMode.mode1:
        return AppText.ui('左杆 偏航/俯仰 · 右杆 横滚/油门（日本手，固定翼较多）');
      case TxStickMode.mode2:
        return AppText.ui('左杆 偏航/油门 · 右杆 横滚/俯仰（美国手，多旋翼常用）');
      case TxStickMode.mode3:
        return AppText.ui('左杆 横滚/俯仰 · 右杆 偏航/油门（与模式 2 左右手对调）');
      case TxStickMode.mode4:
        return AppText.ui('左杆 横滚/油门 · 右杆 偏航/俯仰（与模式 1 左右手对调）');
    }
  }

  String layoutEn() {
    switch (this) {
      case TxStickMode.mode1:
        return 'Left: yaw/pitch · Right: roll/throttle (Mode 1, common on fixed-wing)';
      case TxStickMode.mode2:
        return 'Left: yaw/throttle · Right: roll/pitch (Mode 2, common on multicopters)';
      case TxStickMode.mode3:
        return 'Left: roll/pitch · Right: yaw/throttle (mirrored sticks vs Mode 2)';
      case TxStickMode.mode4:
        return 'Left: roll/throttle · Right: yaw/pitch (mirrored sticks vs Mode 1)';
    }
  }
}
