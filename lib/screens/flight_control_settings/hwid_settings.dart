import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/telemetry_provider.dart';
import '../../theme/agc_tokens.dart';
import '../../utils/ardupilot_devid.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';
import '../../widgets/parameter_load_circular_indicator.dart';

/// HW ID 硬件信息页（对齐 Mission Planner ConfigHWIDs）。
class HwidSettings extends StatelessWidget {
  const HwidSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context)!;
    final glass = Theme.of(context).colorScheme;

    return Selector<TelemetryProvider, ({bool isLoading, int paramCount})>(
      selector: (_, p) =>
          (isLoading: p.isLoadingParameters, paramCount: p.parameters.length),
      builder: (context, state, _) {
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        final rows = extractArduPilotHwidRows(provider.parameters);

        return SingleChildScrollView(
          padding: const EdgeInsets.all(AgcSpacing.md),
          child: FcSettingsSectionCard(
            title: localizations.hwidTitle,
            subtitle: localizations.hwidDescription,
            icon: Icons.memory,
            titleTrailing: state.isLoading
                ? const ParameterLoadCircularIndicator(size: 18)
                : null,
            children: [
              if (!provider.isConnected)
                _infoBanner(
                  context,
                  localizations.hwidNotConnected,
                  glass.error,
                )
              else if (rows.isEmpty)
                _infoBanner(
                  context,
                  state.isLoading
                      ? localizations.hwidLoading
                      : localizations.hwidNoData,
                  glass.onSurfaceVariant,
                )
              else
                _HwidTable(rows: rows),
            ],
          ),
        );
      },
    );
  }

  Widget _infoBanner(BuildContext context, String text, Color color) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AgcSpacing.lg,
        vertical: AgcSpacing.md,
      ),
      decoration: AgcSurface.inputCard(context),
      child: Text(
        text,
        style: TextStyle(color: color, fontSize: AgcType.label),
      ),
    );
  }
}

class _HwidTable extends StatelessWidget {
  const _HwidTable({required this.rows});

  final List<ArduPilotDevIdInfo> rows;

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context)!;
    final glass = Theme.of(context).colorScheme;

    return Container(
      decoration: AgcSurface.inputCard(context),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 720),
          child: Table(
            columnWidths: const {
              0: FlexColumnWidth(1.8),
              1: FlexColumnWidth(1.0),
              2: FlexColumnWidth(0.8),
              3: FlexColumnWidth(0.5),
              4: FlexColumnWidth(0.6),
              5: FlexColumnWidth(1.4),
            },
            border: TableBorder(
              horizontalInside:
                  BorderSide(color: glass.outlineVariant, width: 1),
              verticalInside:
                  BorderSide(color: glass.outlineVariant, width: 1),
            ),
            children: [
              TableRow(
                decoration: BoxDecoration(
                  color: glass.outlineVariant.withValues(alpha: 0.3),
                ),
                children: [
                  _cell(glass, localizations.hwidColumnParam, isHeader: true),
                  _cell(glass, localizations.hwidColumnDevId, isHeader: true),
                  _cell(glass, localizations.hwidColumnBusType, isHeader: true),
                  _cell(glass, localizations.hwidColumnBus, isHeader: true),
                  _cell(glass, localizations.hwidColumnAddress, isHeader: true),
                  _cell(glass, localizations.hwidColumnDevType, isHeader: true),
                ],
              ),
              ...rows.map((row) {
                return TableRow(
                  children: [
                    _cell(glass, row.paramName),
                    _cell(glass, '${row.devId}'),
                    _cell(glass, row.busType.label),
                    _cell(glass, '${row.bus}'),
                    _cell(glass, '0x${row.address.toRadixString(16).toUpperCase().padLeft(2, '0')}'),
                    _cell(glass, row.devTypeLabel),
                  ],
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cell(
    ColorScheme glass,
    String text, {
    bool isHeader = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Text(
        text,
        style: TextStyle(
          color: glass.onSurface,
          fontSize: isHeader ? AgcType.label : AgcType.body,
          fontWeight: isHeader ? FontWeight.w600 : FontWeight.normal,
        ),
      ),
    );
  }
}
