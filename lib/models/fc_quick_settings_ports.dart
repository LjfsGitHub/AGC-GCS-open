import 'frame_parameter_config.dart';

/// 快速设置（图传 / 接收机 / GPS）推荐的 SERIAL 端口，按飞控型号区分。
///
/// Basic：ArduPilot 官方 UART 映射 + 飞蛋接线说明（UART1 图传、UART2 GPS、UART6 接收机）。
/// Air：飞蛋 H743-Air 文档与社区实测参数（UART5 图传、UART2 GPS、UART4 接收机）。
class FcQuickSettingsPorts {
  final int videoPort;
  final int receiverPort;
  final int gpsPort;

  const FcQuickSettingsPorts({
    required this.videoPort,
    required this.receiverPort,
    required this.gpsPort,
  });

  static const basic = FcQuickSettingsPorts(
    videoPort: 1,
    receiverPort: 6,
    gpsPort: 2,
  );

  static const air = FcQuickSettingsPorts(
    videoPort: 5,
    receiverPort: 4,
    gpsPort: 2,
  );

  static FcQuickSettingsPorts forModel(FlightControllerModel model) {
    switch (model) {
      case FlightControllerModel.aetH743Air:
      case FlightControllerModel.aetH743AirPro:
        return air;
      case FlightControllerModel.aetH743Basic:
      case FlightControllerModel.aet405AWing:
      case FlightControllerModel.aetU7:
      case FlightControllerModel.aet405Mini:
        // TODO: Mini 的串口映射待厂商资料确认，暂沿用 Basic 的
        // UART1 图传 / UART2 GPS / UART6 接收机；用户可在快速设置里逐项改。
        return basic;
    }
  }

  static String videoPortKey(FlightControllerModel model) =>
      'video_transmitter_port_${model.name}';

  static String receiverPortKey(FlightControllerModel model) =>
      'receiver_port_${model.name}';

  static String gpsPortKey(FlightControllerModel model) =>
      'gps_serial_port_${model.name}';

  /// SmartAudio VTX 控制串口（模拟图传功率/频率），按飞控型号分别记忆。
  static String vtxControlPortKey(FlightControllerModel model) =>
      'vtx_control_port_${model.name}';
}
