import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../../providers/telemetry_provider.dart';
import '../../../protocol/mavlink_command_builder.dart';
import '../../../services/connection_service.dart';
import '../../../widgets/flight_control/fc_settings_ui.dart';
import '../../../theme/agc_tokens.dart';
import '../../../utils/app_text.dart';

/// PX4 传感器校准入口（MAV_CMD_PREFLIGHT_CALIBRATION，非 AP 六面流程）。
class Px4CalibrationPanel extends StatelessWidget {
  const Px4CalibrationPanel({super.key});

  Future<void> _sendCal(
    BuildContext context, {
    double param1 = 0,
    double param2 = 0,
    double param5 = 0,
    double param7 = 0,
  }) async {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final conn = ConnectionService();
    if (!conn.isConnected) return;
    final (targetSystem, targetComponent) =
        provider.resolveMavlinkAutopilotCommandTarget();
    final cmd = MavlinkCommandBuilder.buildCommandLong(
      targetSystem,
      targetComponent,
      MavlinkCommandBuilder.MAV_CMD_PREFLIGHT_CALIBRATION,
      param1,
      param2,
      0,
      0,
      param5,
      0,
      param7,
    );
    await conn.sendData(cmd);
  }

  @override
  Widget build(BuildContext context) {
    // ignore: unused_local_variable
    final loc = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;

    Widget btn(String label, VoidCallback onPressed) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: onPressed,
            child: Text(label, style: TextStyle(color: scheme.onSurface)),
          ),
        ),
      );
    }

    return FcSettingsSectionCard(
      title: AppText.tr('PX4 传感器校准', 'PX4 sensor calibration'),
      icon: Icons.tune,
      accentColor: AgcPalette.flightControl,
      children: [
        Text(
          AppText.ui('点击按钮发送 MAV_CMD_PREFLIGHT_CALIBRATION。校准期间保持飞行器静止/水平。'),
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: AgcType.bodySmall),
        ),
        const SizedBox(height: 8),
        btn(AppText.ui('校准陀螺仪'), () => _sendCal(context, param1: 1)),
        btn(AppText.ui('校准加速度计'), () => _sendCal(context, param5: 1)),
        btn(AppText.ui('校准磁力计'), () => _sendCal(context, param2: 1)),
        btn(AppText.ui('校准水平'), () => _sendCal(context, param5: 2)),
      ],
    );
  }
}
