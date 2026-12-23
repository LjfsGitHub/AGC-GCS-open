import 'package:flutter/material.dart';
import '../../../theme/agc_tokens.dart';

/// PX4 设置页的分区配色。
///
/// `AgcPalette` 只暴露语义色（connection / flightControl / mission / video /
/// data / system），不含 `electricBlue`、`cyan` 这类原始名。这里把它们映射成语义
/// 名称，避免每个页面散落魔法色，也保证换主题时一处生效。
abstract final class Px4SectionColors {
  /// 传感器 / 校准 / 输出等硬件类
  static const Color sensor = AgcPalette.connection;

  /// 机身 / 位置 / GPS 等飞行相关
  static const Color flight = AgcPalette.mission;

  /// 模式 / 罗盘 / 扩展（UAVCAN、EKF）
  static const Color mode = AgcPalette.video;

  /// 失控 / 低电量 等告警类
  static const Color alert = AgcPalette.flightControl;

  /// 遥控 / 数据链路
  static const Color rc = AgcPalette.data;

  /// 电池 / 遥测 / 通信
  static const Color power = AgcPalette.system;

  /// 杂项 / 高级
  static const Color misc = AgcPalette.secondary;
}
