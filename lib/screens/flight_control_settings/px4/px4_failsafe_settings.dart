import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../../firmware/px4/px4_safety_params.dart';
import '../../../providers/telemetry_provider.dart';
import '../../../protocol/mavlink_command_builder.dart';
import '../../../services/fc_settings_param_manifest.dart';
import '../../../widgets/fc_settings/fc_settings_ui_kit.dart'
    hide FcSettingsSectionCard;
import '../../../widgets/flight_control/fc_settings_ui.dart';
import '../../../widgets/parameter_load_circular_indicator.dart';
import 'px4_param_tile.dart';

/// PX4 失控 / Safety（对齐 QGC SafetyComponent.qml）。
class Px4FailsafeSettings extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;

  const Px4FailsafeSettings({super.key, required this.setParameterSync});

  @override
  State<Px4FailsafeSettings> createState() => _Px4FailsafeSettingsState();
}

class _Px4FailsafeSettingsState extends State<Px4FailsafeSettings> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final p = Provider.of<TelemetryProvider>(context, listen: false);
      if (!p.isConnected) return;
      p.requestFcScreenParameters(FcSettingsScreenId.failsafe);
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

        Widget section(String title, List<String> paramNames) {
          return FcSettingsSectionCard(
            title: title,
            children: px4ParamTiles(
              context,
              names: paramNames,
              parameters: params,
              mavType: mavType,
              autopilotType: ap,
              setParameterSync: widget.setParameterSync,
              emptyMessage: loc.fcPx4ParamsNotLoaded,
            ),
          );
        }

        return FcSettingsScrollBody(
          children: [
            Text(
              loc.fcPx4FailsafeSubtitle,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: FcSettingsUiKit.bodySize(context),
              ),
            ),
            const SizedBox(height: 8),
            FcSettingsResponsiveColumns(
              children: [
                section(loc.fcPx4SafetyLowBattery, Px4SafetyParams.lowBattery),
                section(loc.fcPx4SafetyRcLoss, Px4SafetyParams.rcLoss),
              ],
            ),
            FcSettingsResponsiveColumns(
              children: [
                section(loc.fcPx4SafetyDataLink, Px4SafetyParams.dataLink),
                section(loc.fcPx4Geofence, Px4SafetyParams.geofence),
              ],
            ),
            section(loc.fcPx4RtlSettings, Px4SafetyParams.rtl),
          ],
        );
      },
    );
  }
}
