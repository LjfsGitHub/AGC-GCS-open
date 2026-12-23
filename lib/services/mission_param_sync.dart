import '../models/mission_execution_policy.dart';

/// 可选：与「高级设置」配合的 **飞控参数** 下发（PARAM_SET），与任务航点改写分离。
///
/// - [MissionTurnMode.noTurn] 等若需完整语义，部分固件依赖 **WP_YAW_BEHAVIOR** 等全局参数；
/// - 默认 **不** 自动改参数，避免影响非任务飞行；调用前需产品确认机型/固件与权限。
class MissionParamSync {
  MissionParamSync._();

  /// ArduCopter 常见参数（名称因版本可能略有差异，仅作参考）
  static const String wpYawBehaviorArduCopter = 'WP_YAW_BEHAVIOR';

  /// 占位入口：未来可在此接入连接层发送 `PARAM_SET` / `PARAM_VALUE`。
  ///
  /// [enabled] 为 false 时立即返回（默认）。
  static Future<void> applyOptionalYawBehaviorForTurnMode(
    MissionTurnMode mode, {
    bool enabled = false,
  }) async {
    if (!enabled) return;
    switch (mode) {
      case MissionTurnMode.noTurn:
      case MissionTurnMode.stopTurning:
      case MissionTurnMode.fixedPointTurn:
      case MissionTurnMode.coordinated:
      case MissionTurnMode.adaptiveCoordinated:
        break;
    }
    // TODO: 接入 ConnectionService + PARAM_SET，并做机型/固件守卫
  }
}
