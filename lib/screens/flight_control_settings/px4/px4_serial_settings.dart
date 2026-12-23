import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../../firmware/px4/px4_safety_params.dart';
import '../../../providers/telemetry_provider.dart';
import '../../../protocol/mavlink_command_builder.dart';
import '../../../services/fc_settings_param_manifest.dart';
import '../../../utils/px4_param_detect.dart';
import '../../../widgets/fc_settings/fc_settings_ui_kit.dart'
    hide FcSettingsSectionCard;
import '../../../widgets/flight_control/fc_settings_ui.dart';
import '../../../widgets/parameter_load_circular_indicator.dart';
import 'px4_param_tile.dart';
import '../../../utils/app_text.dart';

/// PX4 串口：物理口波特率 + MAVLink 实例 0/1/2。
class Px4SerialSettings extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;

  const Px4SerialSettings({super.key, required this.setParameterSync});

  @override
  State<Px4SerialSettings> createState() => _Px4SerialSettingsState();
}

class _Px4SerialSettingsState extends State<Px4SerialSettings> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final p = Provider.of<TelemetryProvider>(context, listen: false);
      if (!p.isConnected) return;
      p.requestFcScreenParameters(FcSettingsScreenId.serialPort);
    });
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;

    return Consumer<TelemetryProvider>(
      builder: (context, provider, _) {
        final params = provider.parameters;
        final mavType = provider.telemetryData.mavType;
        const ap = MavlinkCommandBuilder.MAV_AUTOPILOT_PX4;

        if (provider.isLoadingParameters && params.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ParameterLoadCircularIndicator(),
                const SizedBox(height: 12),
                Text(loc.refreshParameters,
                    style: TextStyle(color: scheme.onSurfaceVariant)),
              ],
            ),
          );
        }

        if (!Px4ParamDetect.hasSerialParams(params)) {
          return Center(
            child: Text(
              loc.fcPx4ParamsNotLoaded,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          );
        }

        Widget section(String title, List<String> names) {
          return FcSettingsSectionCard(
            title: title,
            children: px4ParamTiles(
              context,
              names: names,
              parameters: params,
              mavType: mavType,
              autopilotType: ap,
              setParameterSync: widget.setParameterSync,
            ),
          );
        }

        return FcSettingsScrollBody(
          children: [
            Text(
              loc.fcPx4SerialSubtitle,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: FcSettingsUiKit.bodySize(context),
              ),
            ),
            const SizedBox(height: 8),
            section(AppText.ui('物理口 (SER_*)'), Px4SerialParams.physicalBaud),
            FcSettingsResponsiveColumns(
              children: [
                section(AppText.ui('MAV 实例 0'), Px4SerialParams.mavlinkInstance0),
                section(AppText.ui('MAV 实例 1'), Px4SerialParams.mavlinkInstance1),
              ],
            ),
            section(AppText.ui('MAV 实例 2'), Px4SerialParams.mavlinkInstance2),
          ],
        );
      },
    );
  }
}
