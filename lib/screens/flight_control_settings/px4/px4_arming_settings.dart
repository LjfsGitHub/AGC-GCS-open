import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../../firmware/px4/px4_safety_params.dart';
import '../../../providers/telemetry_provider.dart';
import '../../../protocol/mavlink_command_builder.dart';
import '../../../services/fc_settings_param_manifest.dart';
import '../../../services/parameter_metadata_service.dart';
import '../../../widgets/fc_settings/fc_settings_ui_kit.dart'
    hide FcSettingsSectionCard;
import '../../../widgets/flight_control/fc_settings_ui.dart';
import '../../../widgets/parameter_load_circular_indicator.dart';
import 'px4_fc_param_helpers.dart';
import '../../../utils/app_text.dart';

/// PX4 解锁 / 预检 / 断路器（CBRK 为魔法数，非 bool）。
class Px4ArmingSettings extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;

  const Px4ArmingSettings({super.key, required this.setParameterSync});

  @override
  State<Px4ArmingSettings> createState() => _Px4ArmingSettingsState();
}

class _Px4ArmingSettingsState extends State<Px4ArmingSettings> {
  static const List<String> _preflightParams = [
    'COM_ARM_WO_GPS',
    'COM_ARM_SWISBTN',
    'COM_ARM_AUTH_REQ',
    'COM_ARM_MAG_ANG',
    'COM_ARM_MAG_STR',
    'COM_ARM_CHK_ESCS',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final p = Provider.of<TelemetryProvider>(context, listen: false);
      if (!p.isConnected) return;
      p.requestFcScreenParameters(FcSettingsScreenId.armingCheck);
    });
  }

  Future<void> _setSwitch(String param, bool on) async {
    await widget.setParameterSync(param, on ? 1.0 : 0.0);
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

        return FcSettingsScrollBody(
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                loc.fcPx4ArmingSubtitle,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: FcSettingsUiKit.bodySize(context),
                ),
              ),
            ),
            FcSettingsSectionCard(
              title: loc.fcPx4PreflightChecks,
              showTitle: true,
              children: _buildPreflightRows(context, params,
                  mavType: mavType, autopilotType: ap),
            ),
            FcSettingsSectionCard(
              title: loc.fcPx4CircuitBreakers,
              showTitle: true,
              children: _buildCircuitBreakerRows(context, params,
                  mavType: mavType, autopilotType: ap),
            ),
          ],
        );
      },
    );
  }

  List<Widget> _buildPreflightRows(
    BuildContext context,
    Map<String, dynamic> parameters, {
    required int mavType,
    required int autopilotType,
  }) {
    final rows = <Widget>[];
    for (final name in _preflightParams) {
      if (!px4HasParam(parameters, name)) continue;
      final v = px4ParamInt(parameters, name) ?? 0;
      rows.add(
        FcSettingsSwitchTile(
          paramName: name,
          description: px4ParamDescription(
            context,
            name,
            mavType: mavType,
            autopilotType: autopilotType,
          ),
          value: v != 0,
          onChanged: (on) => _setSwitch(name, on),
        ),
      );
    }
    if (rows.isEmpty) {
      rows.add(_emptyHint(context));
    }
    return rows;
  }

  List<Widget> _buildCircuitBreakerRows(
    BuildContext context,
    Map<String, dynamic> parameters, {
    required int mavType,
    required int autopilotType,
  }) {
    final loc = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final locale = Localizations.localeOf(context);
    final meta = ParameterMetadataService.instance;
    final rows = <Widget>[];

    for (final def in Px4CircuitBreakerCatalog.defaults) {
      if (!px4HasParam(parameters, def.paramName)) continue;
      final current = px4ParamInt(parameters, def.paramName) ?? def.enabledValue;
      final broken = def.isBroken(current);
      final desc = meta
              .getParameterMetadata(
                def.paramName,
                mavType: mavType,
                autopilotType: autopilotType,
                locale: locale,
              )
              ?.description ??
          px4ParamDescription(
            context,
            def.paramName,
            mavType: mavType,
            autopilotType: autopilotType,
          );

      rows.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(def.paramName,
                  style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: FcSettingsUiKit.bodySize(context))),
              if (desc != null && desc.isNotEmpty)
                Text(desc,
                    style:
                        TextStyle(color: scheme.onSurfaceVariant, fontSize: 11)),
              const SizedBox(height: 6),
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(
                    value: false,
                    label: Text(loc.fcPx4CbrkCheckEnabled),
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text(AppText.tr('禁用检查', 'Disable checks')),
                  ),
                ],
                selected: {broken},
                onSelectionChanged: (s) {
                  final disable = s.first;
                  widget.setParameterSync(
                    def.paramName,
                    (disable ? def.disabledValue : def.enabledValue).toDouble(),
                  );
                },
              ),
              Text(
                '${AppText.ui('当前值: ')}${current}',
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11),
              ),
            ],
          ),
        ),
      );
    }

    if (rows.isEmpty) {
      rows.add(_emptyHint(context));
    }
    return rows;
  }

  Widget _emptyHint(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Text(
        AppLocalizations.of(context)!.fcPx4ParamsNotLoaded,
        style: TextStyle(color: scheme.onSurfaceVariant),
      ),
    );
  }
}
