import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../../theme/agc_tokens.dart';
import '../../../providers/telemetry_provider.dart';
import '../../../protocol/mavlink_command_builder.dart';
import '../../../screens/flight_control_settings/px4/px4_param_tile.dart';
import '../../../services/fc_settings_param_manifest.dart';
import '../../../services/parameter_metadata_service.dart';
import '../../../firmware/px4/px4_param_manifest.dart';
import '../../../widgets/fc_settings/fc_settings_ui_kit.dart'
    hide FcSettingsSectionCard;
import '../../../widgets/flight_control/fc_settings_ui.dart';
import '../../../widgets/parameter_load_circular_indicator.dart';
import 'px4_airframe_labels.dart';
import 'px4_fc_param_helpers.dart';
import '../../../utils/app_text.dart';

/// PX4 机架 / airframe（SYS_AUTOSTART）。
class Px4QuickSettings extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;

  const Px4QuickSettings({super.key, required this.setParameterSync});

  @override
  State<Px4QuickSettings> createState() => _Px4QuickSettingsState();
}

class _Px4QuickSettingsState extends State<Px4QuickSettings> {
  static const String _autostartParam = 'SYS_AUTOSTART';

  /// 常见机架 ID（完整列表见 QGC airframe metadata）。
  static const List<int> _commonAutostartIds = [
    4001,
    4011,
    4500,
    4600,
    4901,
    5001,
    6001,
    6002,
    7001,
    8001,
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final p = Provider.of<TelemetryProvider>(context, listen: false);
      if (!p.isConnected) return;
      p.requestFcScreenParameters(FcSettingsScreenId.quickSettings);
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

        final current = px4ParamInt(params, _autostartParam);
        final meta = ParameterMetadataService.instance.getParameterMetadata(
          _autostartParam,
          mavType: mavType,
          autopilotType: ap,
          locale: Localizations.localeOf(context),
        );
        final desc = meta?.description ?? loc.fcPx4AutostartDescription;

        final ids = <int>{
          if (current != null) current,
          ..._commonAutostartIds,
        }.toList()
          ..sort();

        // manifest 提供的其他快速参数（PWM/MC/FW/SER 等）
        final quickNames =
            Px4ParamManifest.forScreen(FcSettingsScreenId.quickSettings, mavType);

        final pwmNames = quickNames.where((n) => n.startsWith('PWM_')).toList();
        final mcNames = quickNames.where((n) => n.startsWith('MC_')).toList();
        final fwNames = quickNames.where((n) => n.startsWith('FW_')).toList();
        final serNames = quickNames.where((n) => n.startsWith('SER_')).toList();
        final otherNames = quickNames
            .where((n) =>
                !n.startsWith('SYS_') &&
                !pwmNames.contains(n) &&
                !mcNames.contains(n) &&
                !fwNames.contains(n) &&
                !serNames.contains(n))
            .toList();

        final sections = <Widget>[
          FcSettingsSectionCard(
            title: loc.fcPx4AirframeSelection,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Text(
                  desc,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: FcSettingsUiKit.bodySize(context),
                  ),
                ),
              ),
              ...ids.map((id) {
                final selected = current == id;
                return ListTile(
                  dense: true,
                  title: Text(
                    px4AirframeLabel(loc, id),
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontWeight:
                          selected ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                  subtitle: Text(
                    '$_autostartParam = $id',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                  trailing: selected
                      ? const Icon(Icons.check_circle, color: AgcStatus.success)
                      : null,
                  onTap: () => widget.setParameterSync(
                    _autostartParam,
                    id.toDouble(),
                  ),
                );
              }),
              if (!px4HasParam(params, _autostartParam))
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    loc.fcPx4ParamsNotLoaded,
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
            ],
          ),
        ];

        if (pwmNames.isNotEmpty) {
          sections.add(FcSettingsSectionCard(
            title: AppText.tr('PWM 输出限制', 'PWM output limits'),
            showTitle: true,
            children: px4ParamTiles(
              context,
              names: pwmNames,
              parameters: params,
              mavType: mavType,
              autopilotType: ap,
              setParameterSync: widget.setParameterSync,
              emptyMessage: loc.fcPx4ParamsNotLoaded,
            ),
          ));
        }
        if (mcNames.isNotEmpty) {
          sections.add(FcSettingsSectionCard(
            title: AppText.tr('MC 姿态/速率', 'MC attitude/rate'),
            showTitle: true,
            children: px4ParamTiles(
              context,
              names: mcNames,
              parameters: params,
              mavType: mavType,
              autopilotType: ap,
              setParameterSync: widget.setParameterSync,
              emptyMessage: loc.fcPx4ParamsNotLoaded,
            ),
          ));
        }
        if (fwNames.isNotEmpty) {
          sections.add(FcSettingsSectionCard(
            title: AppText.tr('FW 空速/爬升', 'FW airspeed/climb'),
            showTitle: true,
            children: px4ParamTiles(
              context,
              names: fwNames,
              parameters: params,
              mavType: mavType,
              autopilotType: ap,
              setParameterSync: widget.setParameterSync,
              emptyMessage: loc.fcPx4ParamsNotLoaded,
            ),
          ));
        }
        if (serNames.isNotEmpty) {
          sections.add(FcSettingsSectionCard(
            title: AppText.tr('串口波特率', 'Serial baud rate'),
            showTitle: true,
            children: px4ParamTiles(
              context,
              names: serNames,
              parameters: params,
              mavType: mavType,
              autopilotType: ap,
              setParameterSync: widget.setParameterSync,
              emptyMessage: loc.fcPx4ParamsNotLoaded,
            ),
          ));
        }
        if (otherNames.isNotEmpty) {
          sections.add(FcSettingsSectionCard(
            title: AppText.tr('其他快速参数', 'Other quick parameters'),
            showTitle: true,
            children: px4ParamTiles(
              context,
              names: otherNames,
              parameters: params,
              mavType: mavType,
              autopilotType: ap,
              setParameterSync: widget.setParameterSync,
              emptyMessage: loc.fcPx4ParamsNotLoaded,
            ),
          ));
        }

        return FcSettingsScrollBody(children: sections);
      },
    );
  }
}
