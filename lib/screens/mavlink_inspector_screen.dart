import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../providers/telemetry_provider.dart';
import '../services/mavlink_inspector_service.dart';
import '../widgets/mavlink_inspector_chart.dart';
import '../theme/agc_tokens.dart';

/// MAVLink Inspector 页面（AGC 扁平实色）。
class MavlinkInspectorScreen extends StatelessWidget {
  const MavlinkInspectorScreen({super.key});

  static const _rateOptions = <int?>[null, 1, 5, 10, 50];

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final service = context.watch<MavlinkInspectorService>();
    final tp = context.read<TelemetryProvider>();
    final isPhone = MediaQuery.sizeOf(context).width < 720;

    final sys = service.activeSystem;
    final comp = service.activeComponent;
    final sel = service.selectedMessage;

    if (isPhone) {
      return _buildPhone(context, loc, scheme, service, tp, sys, comp, sel);
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: 120, child: _messageList(loc, scheme, service, sys, comp)),
        const VerticalDivider(width: 1),
        Expanded(
          flex: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _messageDetail(loc, scheme, service, tp, sel),
              const Divider(height: 1),
              Expanded(
                child: ClipRect(child: _fieldTable(loc, scheme, service, sel)),
              ),
            ],
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          flex: 5,
          child: ClipRect(child: _buildChartsPanel(loc, scheme, service)),
        ),
      ],
    );
  }

  Widget _buildChartsPanel(
    AppLocalizations loc,
    ColorScheme scheme,
    MavlinkInspectorService service,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(loc.mavlinkInspectorChart1,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: AgcType.micro)),
          Expanded(
            child: MavlinkInspectorChart(
              service: service,
              chartIndex: 1,
              timeWindowSec: service.chart1TimeWindowSec,
            ),
          ),
          const SizedBox(height: 4),
          Text(loc.mavlinkInspectorChart2,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: AgcType.micro)),
          Expanded(
            child: MavlinkInspectorChart(
              service: service,
              chartIndex: 2,
              timeWindowSec: service.chart2TimeWindowSec,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhone(
    BuildContext context,
    AppLocalizations loc,
    ColorScheme scheme,
    MavlinkInspectorService service,
    TelemetryProvider tp,
    InspectorSystemState? sys,
    InspectorComponentState? comp,
    InspectorMessageState? sel,
  ) {
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          TabBar(
            tabs: [
              Tab(text: loc.mavlinkInspectorMessages),
              Tab(text: loc.mavlinkInspectorFields),
              Tab(text: loc.mavlinkInspectorCharts),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _messageList(loc, scheme, service, sys, comp),
                Column(
                  children: [
                    _messageDetail(loc, scheme, service, tp, sel),
                    Expanded(
                      child:
                          ClipRect(child: _fieldTable(loc, scheme, service, sel)),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.all(4),
                  child: _buildChartsPanel(loc, scheme, service),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _messageList(
    AppLocalizations loc,
    ColorScheme scheme,
    MavlinkInspectorService service,
    InspectorSystemState? sys,
    InspectorComponentState? comp,
  ) {
    if (sys == null || comp == null) {
      return Center(
          child: Text(loc.mavlinkInspectorNoMessages,
              style: TextStyle(color: scheme.onSurfaceVariant)));
    }
    final items = comp.messages.values.toList()
      ..sort((a, b) => a.messageId.compareTo(b.messageId));

    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (context, i) {
        final m = items[i];
        final selected = service.selectedMessage?.messageId == m.messageId;
        return ListTile(
          dense: true,
          visualDensity: VisualDensity.compact,
          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
          minVerticalPadding: 0,
          selected: selected,
          title: Text('${m.name} (${m.messageId})',
              style: TextStyle(fontSize: 11, color: scheme.onSurface)),
          subtitle: Text('${m.actualRateHz.toStringAsFixed(1)} Hz',
              style: TextStyle(fontSize: 9, color: scheme.onSurfaceVariant)),
          onTap: () => service.selectMessage(m.messageId),
        );
      },
    );
  }

  Widget _messageDetail(
    AppLocalizations loc,
    ColorScheme scheme,
    MavlinkInspectorService service,
    TelemetryProvider tp,
    InspectorMessageState? sel,
  ) {
    if (sel == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Text(loc.mavlinkInspectorSelectMessage,
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11)),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Wrap(
        spacing: 12,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('${loc.mavlinkInspectorMessage}: ${sel.name} (${sel.messageId})',
              style: TextStyle(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w600,
                  fontSize: 11)),
          Text('${loc.mavlinkInspectorCount}: ${sel.count}',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11)),
          Text(
              '${loc.mavlinkInspectorActualRate}: ${sel.actualRateHz.toStringAsFixed(1)} Hz',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11)),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${loc.mavlinkInspectorSetRate}: ',
                  style:
                      TextStyle(color: scheme.onSurfaceVariant, fontSize: 11)),
              DropdownButton<int?>(
                isDense: true,
                value: sel.targetRateHz,
                items: _rateOptions
                    .map((r) => DropdownMenuItem(
                          value: r,
                          child: Text(r == null
                              ? loc.mavlinkInspectorRateDefault
                              : '$r Hz'),
                        ))
                    .toList(),
                onChanged: (r) async {
                  service.setTargetRateHz(r);
                  if (r != null) {
                    await tp.sendSetMessageInterval(
                        messageId: sel.messageId, rateHz: r.toDouble());
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _fieldTable(
    AppLocalizations loc,
    ColorScheme scheme,
    MavlinkInspectorService service,
    InspectorMessageState? sel,
  ) {
    if (sel == null) return const SizedBox.shrink();

    return SingleChildScrollView(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowHeight: 28,
          dataRowMinHeight: 24,
          dataRowMaxHeight: 28,
          horizontalMargin: 8,
          columnSpacing: 8,
          columns: [
            DataColumn(
                label: Text(loc.mavlinkInspectorFieldName,
                    style: TextStyle(color: scheme.onSurface, fontSize: 11))),
            DataColumn(
                label: Text(loc.mavlinkInspectorFieldValue,
                    style: TextStyle(color: scheme.onSurface, fontSize: 11))),
            DataColumn(
                label: Text(loc.mavlinkInspectorFieldType,
                    style: TextStyle(color: scheme.onSurface, fontSize: 11))),
            DataColumn(
                label: Text(loc.mavlinkInspectorPlot1,
                    style: TextStyle(color: scheme.onSurface, fontSize: 11))),
            DataColumn(
                label: Text(loc.mavlinkInspectorPlot2,
                    style: TextStyle(color: scheme.onSurface, fontSize: 11))),
          ],
          rows: [
            for (var i = 0; i < sel.fields.length; i++)
              DataRow(cells: [
                DataCell(Text(sel.fields[i].name,
                    style:
                        TextStyle(color: scheme.onSurfaceVariant, fontSize: 11))),
                DataCell(Text(sel.fields[i].displayValue,
                    style: TextStyle(color: scheme.onSurface, fontSize: 11))),
                DataCell(Text(sel.fields[i].type,
                    style:
                        TextStyle(color: scheme.onSurfaceVariant, fontSize: 11))),
                DataCell(Checkbox(
                  value: sel.fields[i].plot1,
                  onChanged: (_) => service.togglePlot(i, chart1: true),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                )),
                DataCell(Checkbox(
                  value: sel.fields[i].plot2,
                  onChanged: (_) => service.togglePlot(i, chart1: false),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                )),
              ]),
          ],
        ),
      ),
    );
  }
}
