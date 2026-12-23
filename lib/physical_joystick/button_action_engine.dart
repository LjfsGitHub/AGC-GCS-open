import '../protocol/mavlink_command_builder.dart';
import '../services/connection_service.dart';
import 'mapping_storage.dart';
import 'models/axis_button_mapping.dart';

/// 物理手柄按钮 → MAVLink 动作（简化版，可扩展）。
class ButtonActionEngine {
  int _prevMask = 0;

  void processButtonEdges({
    required int buttonMask,
    required ConnectionService connectionService,
    required int targetSystem,
    required int targetComponent,
  }) {
    final storage = PhysicalJoystickMappingStorage();
    final config = storage.loadMapping();
    for (final bm in config.buttonMappings) {
      if (bm.kind != PhysicalButtonMappingKind.action) continue;
      if (bm.action == PhysicalButtonAction.none) continue;
      final bit = 1 << bm.buttonIndex.clamp(0, 15);
      final was = (_prevMask & bit) != 0;
      final now = (buttonMask & bit) != 0;
      if (now && !was) {
        _fireAction(
          bm.action,
          connectionService: connectionService,
          targetSystem: targetSystem,
          targetComponent: targetComponent,
        );
      }
    }
    _prevMask = buttonMask;
  }

  Future<void> _fireAction(
    PhysicalButtonAction action, {
    required ConnectionService connectionService,
    required int targetSystem,
    required int targetComponent,
  }) async {
    switch (action) {
      case PhysicalButtonAction.none:
        break;
      case PhysicalButtonAction.arm:
        await MavlinkCommandBuilder.sendArmCommand(
          connectionService,
          targetSystem,
          targetComponent,
        );
        break;
      case PhysicalButtonAction.disarm:
        await MavlinkCommandBuilder.sendDisarmCommand(
          connectionService,
          targetSystem,
          targetComponent,
        );
        break;
      case PhysicalButtonAction.toggleArm:
        await MavlinkCommandBuilder.sendArmCommand(
          connectionService,
          targetSystem,
          targetComponent,
        );
        break;
      case PhysicalButtonAction.returnToLaunch:
        final cmd = MavlinkCommandBuilder.buildCommandLong(
          targetSystem,
          targetComponent,
          20,
          0,
          0,
          0,
          0,
          0,
          0,
          0,
        );
        await connectionService.sendData(cmd);
        break;
      case PhysicalButtonAction.modeSwitch:
      case PhysicalButtonAction.gimbalCenter:
        break;
    }
  }
}
