import '../utils/app_text.dart';
/// 界面上下文信息
/// 用于AI助手了解用户当前所在的界面，提供更相关的回答
class ScreenContext {
  /// 界面类型
  final ScreenType type;

  /// 界面名称
  final String name;

  /// 界面描述
  final String? description;

  /// 相关参数（键值对）
  final Map<String, double>? relatedParameters;

  /// 额外信息
  final Map<String, dynamic>? extraInfo;

  const ScreenContext({
    required this.type,
    required this.name,
    this.description,
    this.relatedParameters,
    this.extraInfo,
  });

  /// 获取上下文描述文本（用于AI提示词）
  String getContextDescription() {
    final buffer = StringBuffer();
    buffer.writeln('${AppText.ui('用户当前在：')}${name}');
    if (description != null) {
      buffer.writeln('${AppText.ui('界面说明：')}${description}');
    }

    if (relatedParameters != null && relatedParameters!.isNotEmpty) {
      buffer.writeln(AppText.ui('\n当前界面相关参数：'));
      for (final entry in relatedParameters!.entries) {
        buffer.writeln('  ${entry.key} = ${entry.value}');
      }
    }

    if (extraInfo != null && extraInfo!.isNotEmpty) {
      buffer.writeln(AppText.ui('\n额外信息：'));
      extraInfo!.forEach((key, value) {
        buffer.writeln('  $key: $value');
      });
    }

    return buffer.toString();
  }
}

/// 界面类型枚举
enum ScreenType {
  // 主界面
  groundStation,
  missionPlanning,

  // 飞控设置界面
  flightControlOverview, // 概况
  flightControlSerialPort, // 串口设置
  flightControlOutput, // 输出设置
  flightControlMode, // 模式设置
  flightControlFailsafe, // 失控设置
  flightControlPower, // 电源设置
  flightControlCalibration, // 飞控校准
  flightControlQuickSettings, // 快速设置
  flightControlPID, // PID设置
  flightControlOSD, // OSD设置
  flightControlParameters, // 参数设置
  flightControlFirmware, // 固件更新
  flightControlDroneId, // Drone ID（无人机识别码）
  flightControlDronecan, // DroneCAN
  flightControlRover, // ROVER设置
  flightControlHelicopter, // 直升机设置

  // 其他界面
  other,
}

/// 界面上下文工具类
class ScreenContextHelper {
  /// 根据飞控设置界面索引获取界面类型
  static ScreenType getFlightControlScreenType(int index) {
    switch (index) {
      case 0:
        return ScreenType.flightControlOverview;
      case 1:
        return ScreenType.flightControlCalibration;
      case 2:
        return ScreenType.flightControlQuickSettings; // 快速设置（包含垂起设置）
      case 3:
        return ScreenType.flightControlSerialPort;
      case 4:
        return ScreenType.flightControlOutput;
      case 5:
        return ScreenType.flightControlMode;
      case 6:
        return ScreenType.flightControlFailsafe;
      case 7:
        return ScreenType.flightControlPower;
      case 8:
        return ScreenType.flightControlPID;
      case 9:
        return ScreenType.flightControlOSD;
      case 10:
        return ScreenType.flightControlParameters;
      case 11:
        return ScreenType.flightControlFirmware;
      default:
        return ScreenType.other;
    }
  }

  /// 获取界面名称
  static String getScreenName(ScreenType type) {
    switch (type) {
      case ScreenType.groundStation:
        return AppText.ui('地面站主界面');
      case ScreenType.missionPlanning:
        return AppText.ui('任务规划界面');
      case ScreenType.flightControlOverview:
        return AppText.ui('飞控设置 - 概况');
      case ScreenType.flightControlSerialPort:
        return AppText.ui('飞控设置 - 串口设置');
      case ScreenType.flightControlOutput:
        return AppText.ui('飞控设置 - 输出设置');
      case ScreenType.flightControlMode:
        return AppText.ui('飞控设置 - 模式设置');
      case ScreenType.flightControlFailsafe:
        return AppText.ui('飞控设置 - 失控设置');
      case ScreenType.flightControlPower:
        return AppText.ui('飞控设置 - 电源设置');
      case ScreenType.flightControlCalibration:
        return AppText.ui('飞控设置 - 飞控校准');
      case ScreenType.flightControlQuickSettings:
        return AppText.ui('飞控设置 - 快速设置');
      case ScreenType.flightControlPID:
        return AppText.ui('飞控设置 - PID设置');
      case ScreenType.flightControlOSD:
        return AppText.ui('飞控设置 - OSD设置');
      case ScreenType.flightControlParameters:
        return AppText.ui('飞控设置 - 参数设置');
      case ScreenType.flightControlFirmware:
        return AppText.ui('飞控设置 - 固件更新');
      case ScreenType.flightControlDroneId:
        return AppText.ui('飞控设置 - Drone ID');
      case ScreenType.flightControlDronecan:
        return AppText.ui('飞控设置 - DroneCAN');
      case ScreenType.flightControlRover:
        return AppText.ui('飞控设置 - ROVER设置');
      case ScreenType.flightControlHelicopter:
        return AppText.ui('飞控设置 - 直升机设置');
      case ScreenType.other:
        return AppText.ui('其他界面');
    }
  }

  /// 获取界面描述
  static String? getScreenDescription(ScreenType type) {
    switch (type) {
      case ScreenType.flightControlPID:
        return AppText.ui('PID参数调整界面，用于调整飞行控制器的比例、积分、微分参数，影响飞行器的稳定性和响应速度');
      case ScreenType.flightControlParameters:
        return AppText.ui('参数设置界面，可以查看和修改所有飞控参数');
      case ScreenType.flightControlMode:
        return AppText.ui('模式设置界面，用于配置飞行模式和通道映射');
      case ScreenType.flightControlFailsafe:
        return AppText.ui('失控设置界面，用于配置失控保护行为');
      case ScreenType.flightControlPower:
        return AppText.ui('电源设置界面，用于配置电池监控和电源管理');
      case ScreenType.flightControlCalibration:
        return AppText.ui('飞控校准界面，用于校准加速度计、罗盘等传感器');
      case ScreenType.flightControlOSD:
        return AppText.ui('OSD设置界面，用于配置屏幕显示内容和位置');
      case ScreenType.flightControlOutput:
        return AppText.ui('输出设置界面，用于配置舵机输出和通道映射');
      case ScreenType.flightControlSerialPort:
        return AppText.ui('串口设置界面，用于配置串口通信参数');
      case ScreenType.flightControlQuickSettings:
        return AppText.ui('快速设置界面，包含机架设置、图传设置、接收机设置和垂起（VTOL/QuadPlane）设置。垂起相关参数包括Q_开头的参数（如Q_M_PIT_MIN、Q_TRANSITION_MS等）和VTOL_开头的参数');
      case ScreenType.flightControlOverview:
        return AppText.ui('飞控设置概况界面，显示飞控基本信息和状态');
      case ScreenType.flightControlFirmware:
        return AppText.ui('固件更新界面，用于升级飞控固件');
      case ScreenType.flightControlDroneId:
        return AppText.ui('Drone ID（OpenDroneID）设置界面，用于配置无人机识别码相关参数');
      case ScreenType.flightControlDronecan:
        return AppText.ui('DroneCAN 总线设置界面，用于配置 CAN 通信参数');
      case ScreenType.flightControlRover:
        return AppText.ui('ROVER/船艇设置界面，用于配置转向、速度、刹车等参数');
      case ScreenType.flightControlHelicopter:
        return AppText.ui('直升机设置界面，用于配置旋翼与总距等参数');
      default:
        return null;
    }
  }
}
