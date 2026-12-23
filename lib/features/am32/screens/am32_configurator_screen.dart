import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_breakpoints.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/telemetry_provider.dart';
import '../../../theme/agc_tokens.dart';
import '../../../widgets/agc/agc.dart';
import '../am32_l10n.dart';
import '../model/mcu_info.dart';
import '../service/am32_esc_session.dart';
import '../service/am32_preflight.dart';
import '../service/am32_serial_link.dart';
import '../widgets/am32_settings_catalog.dart';

class Am32ConfiguratorScreen extends StatefulWidget {
  const Am32ConfiguratorScreen({super.key});

  @override
  State<Am32ConfiguratorScreen> createState() => _Am32ConfiguratorScreenState();
}

class _Am32ConfiguratorScreenState extends State<Am32ConfiguratorScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;
  Am32ConnectionMode _mode = Am32ConnectionMode.apPassthroughUsb;
  Am32EscSession? _session;
  final List<String> _logs = [];
  bool _syncAllEsc = false;
  bool _ignorePreflight = false;
  bool _logExpanded = false;
  bool _preflightExpanded = true;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    _session?.stop();
    super.dispose();
  }

  void _log(String s) {
    setState(() => _logs.insert(0, s));
  }

  Am32EscSession _ensureSession() {
    final strings = Am32Strings(AppLocalizations.of(context)!);
    final existing = _session;
    if (existing != null) {
      existing.bindStrings(strings);
      return existing;
    }
    return _session = Am32EscSession(
      mode: _mode,
      strings: strings,
      log: _log,
      logError: (e) => _log(strings.errorLine(e)),
    );
  }

  Future<void> _read() async {
    final session = _ensureSession();
    if (!session.isActive) await session.start();
    await session.readAll();
    if (mounted) setState(() {});
  }

  Future<void> _save() async {
    await _session?.saveDirty();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final am32 = Am32Strings(l10n);
    final scheme = Theme.of(context).colorScheme;
    // 保留 watch：preflight 依赖整个 parameters Map，digest 若只取 length
    // 会漏掉参数值变化导致判断陈旧；AM32 配置页非高频页面，watch 开销可接受。
    final tp = context.watch<TelemetryProvider>();
    final preflight = Am32Preflight.check(
      mode: _mode,
      connection: tp.connectionService,
      parameters: tp.parameters,
      autopilotType: tp.telemetryData.autopilotType,
      mavType: tp.telemetryData.mavType,
    );
    final canRead =
        _ignorePreflight || preflight.ok || !preflight.issues.any((i) => i.blocking);

    final session = _session;
    final slots = session?.slots ?? [];
    final selected = slots
        .map((s) => s.data)
        .whereType<Am32EscInfo>()
        .where((e) => e.isSelected)
        .toList();
    final layoutRev = (selected.isNotEmpty
            ? selected.first.settings['LAYOUT_REVISION']
            : null) as int? ??
        0;

    final busy = session?.isLoading == true || session?.isSaving == true;
    final canSave = session?.isSaving != true &&
        selected.isNotEmpty &&
        selected.any((e) => e.settingsDirty);

    return Column(
      children: [
        if (busy)
          LinearProgressIndicator(
            minHeight: 2,
            color: scheme.primary,
            backgroundColor: scheme.surfaceContainerHighest,
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= AppBreakpoints.phone &&
                  constraints.maxHeight >= 420;
              if (wide) {
                return _buildWideLayout(
                  constraints: constraints,
                  l10n: l10n,
                  am32: am32,
                  scheme: scheme,
                  preflight: preflight,
                  canRead: canRead,
                  canSave: canSave,
                  busy: busy,
                  session: session,
                  slots: slots,
                  selected: selected,
                  layoutRev: layoutRev,
                );
              }
              return _buildNarrowLayout(
                l10n: l10n,
                am32: am32,
                scheme: scheme,
                preflight: preflight,
                canRead: canRead,
                canSave: canSave,
                busy: busy,
                session: session,
                slots: slots,
                selected: selected,
                layoutRev: layoutRev,
              );
            },
          ),
        ),
        _buildLogPanel(context, l10n),
      ],
    );
  }

  /// 横屏 / 宽屏：左侧控制卡片 + 右侧参数区。
  Widget _buildWideLayout({
    required BoxConstraints constraints,
    required AppLocalizations l10n,
    required Am32Strings am32,
    required ColorScheme scheme,
    required Am32PreflightResult preflight,
    required bool canRead,
    required bool canSave,
    required bool busy,
    required Am32EscSession? session,
    required List<Am32EscSlot> slots,
    required List<Am32EscInfo> selected,
    required int layoutRev,
  }) {
    final sideW = (constraints.maxWidth * 0.38).clamp(280.0, 420.0);
    return Padding(
      padding: const EdgeInsets.all(AgcSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: sideW,
            child: ListView(
              children: [
                _buildConnectionCard(session, am32, l10n),
                const SizedBox(height: AgcSpacing.md),
                if (preflight.issues.isNotEmpty) ...[
                  _buildPreflightCard(preflight, am32, l10n),
                  const SizedBox(height: AgcSpacing.md),
                ],
                _buildActionBar(canRead, canSave, busy, session, l10n),
                if (slots.isNotEmpty) ...[
                  const SizedBox(height: AgcSpacing.md),
                  _buildEscStrip(slots, l10n),
                ],
              ],
            ),
          ),
          const SizedBox(width: AgcSpacing.md),
          Expanded(
            child: _buildSettingsPanel(
              scheme: scheme,
              l10n: l10n,
              am32: am32,
              selected: selected,
              layoutRev: layoutRev,
              canRead: canRead,
            ),
          ),
        ],
      ),
    );
  }

  /// 竖屏 / 窄屏：上方紧凑控制区（可滚动）+ 下方参数区。
  Widget _buildNarrowLayout({
    required AppLocalizations l10n,
    required Am32Strings am32,
    required ColorScheme scheme,
    required Am32PreflightResult preflight,
    required bool canRead,
    required bool canSave,
    required bool busy,
    required Am32EscSession? session,
    required List<Am32EscSlot> slots,
    required List<Am32EscInfo> selected,
    required int layoutRev,
  }) {
    return Column(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 220),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AgcSpacing.md,
              AgcSpacing.sm,
              AgcSpacing.md,
              AgcSpacing.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildConnectionCard(session, am32, l10n),
                if (preflight.issues.isNotEmpty) ...[
                  const SizedBox(height: AgcSpacing.sm),
                  _buildPreflightCard(preflight, am32, l10n, compact: true),
                ],
                const SizedBox(height: AgcSpacing.sm),
                _buildActionBar(canRead, canSave, busy, session, l10n),
                if (slots.isNotEmpty) ...[
                  const SizedBox(height: AgcSpacing.sm),
                  _buildEscStrip(slots, l10n),
                ],
              ],
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AgcSpacing.md,
              0,
              AgcSpacing.md,
              AgcSpacing.sm,
            ),
            child: _buildSettingsPanel(
              scheme: scheme,
              l10n: l10n,
              am32: am32,
              selected: selected,
              layoutRev: layoutRev,
              canRead: canRead,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSettingsPanel({
    required ColorScheme scheme,
    required AppLocalizations l10n,
    required Am32Strings am32,
    required List<Am32EscInfo> selected,
    required int layoutRev,
    required bool canRead,
  }) {
    return AgcFlatPanel(
      radius: AgcRadius.lg,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Material(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
            child: TabBar(
              controller: _tabs,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
              tabs: [
                Tab(text: l10n.am32TabBase),
                Tab(text: l10n.am32TabTune),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _buildFieldsTab(
                  Am32SettingsCatalog.visibleFields(
                    Am32SettingsCatalog.baseFields,
                    layoutRev,
                  ),
                  selected,
                  canRead: canRead,
                ),
                _buildFieldsTab(
                  Am32SettingsCatalog.visibleFields(
                    Am32SettingsCatalog.tuneFields,
                    layoutRev,
                  ),
                  selected,
                  canRead: canRead,
                  showSync: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConnectionCard(
    Am32EscSession? session,
    Am32Strings am32,
    AppLocalizations l10n,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final locked = session?.isActive == true;

    return AgcFlatPanel(
      radius: AgcRadius.lg,
      padding: const EdgeInsets.symmetric(
        horizontal: AgcSpacing.md,
        vertical: AgcSpacing.xs,
      ),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: l10n.am32ConnectionModeLabel,
          labelStyle: TextStyle(color: scheme.onSurfaceVariant, fontSize: AgcType.bodySmall),
          border: InputBorder.none,
          enabled: !locked,
          isDense: true,
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<Am32ConnectionMode>(
            isExpanded: true,
            value: _mode,
            icon: Icon(Icons.expand_more, color: scheme.onSurfaceVariant),
            items: Am32ConnectionMode.values
                .map(
                  (m) => DropdownMenuItem(
                    value: m,
                    child: Text(
                      am32.connectionModeLabel(m),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: locked
                ? null
                : (v) {
                    if (v != null) setState(() => _mode = v);
                  },
          ),
        ),
      ),
    );
  }

  Widget _buildPreflightCard(
    Am32PreflightResult preflight,
    Am32Strings am32,
    AppLocalizations l10n, {
    bool compact = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final hasBlocking = preflight.issues.any((i) => i.blocking);
    final accent = preflight.ok
        ? AgcStatus.success
        : hasBlocking
            ? AgcStatus.danger
            : AgcStatus.warning;

    return AgcFlatPanel(
      radius: AgcRadius.lg,
      padding: const EdgeInsets.all(AgcSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: compact
                ? () => setState(() => _preflightExpanded = !_preflightExpanded)
                : null,
            child: Row(
              children: [
                Icon(
                  preflight.ok
                      ? Icons.check_circle_outline
                      : Icons.warning_amber_rounded,
                  size: 18,
                  color: accent,
                ),
                const SizedBox(width: AgcSpacing.sm),
                Expanded(
                  child: Text(
                    l10n.am32PreflightTitle,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
                if (compact)
                  Icon(
                    _preflightExpanded
                        ? Icons.expand_less
                        : Icons.expand_more,
                    size: 20,
                    color: scheme.onSurfaceVariant,
                  ),
              ],
            ),
          ),
          if (!compact || _preflightExpanded) ...[
            const SizedBox(height: AgcSpacing.sm),
            ...preflight.issues.map(
              (i) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  am32.preflight(i),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: i.blocking ? scheme.error : AgcStatus.warning,
                        height: 1.3,
                      ),
                ),
              ),
            ),
            if (!preflight.ok)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                visualDensity: VisualDensity.compact,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  l10n.am32PreflightAcknowledgeRisk,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                value: _ignorePreflight,
                onChanged: (v) =>
                    setState(() => _ignorePreflight = v ?? false),
              ),
          ] else if (hasBlocking)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                am32.preflight(preflight.issues.firstWhere((i) => i.blocking)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                    ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildActionBar(
    bool canRead,
    bool canSave,
    bool busy,
    Am32EscSession? session,
    AppLocalizations l10n,
  ) {
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: busy || !canRead ? null : _read,
            icon: const Icon(Icons.download_outlined, size: 18),
            label: Text(
              session?.isLoading == true
                  ? l10n.am32Reading
                  : l10n.am32ReadFromEsc,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        const SizedBox(width: AgcSpacing.sm),
        Expanded(
          child: FilledButton.tonalIcon(
            onPressed: !canSave ? null : _save,
            icon: const Icon(Icons.save_outlined, size: 18),
            label: Text(
              session?.isSaving == true
                  ? l10n.am32Saving
                  : l10n.am32WriteToEsc,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEscStrip(List<Am32EscSlot> slots, AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: AgcSpacing.xs),
          child: Text(
            l10n.am32EscSectionTitle,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
        Wrap(
          spacing: AgcSpacing.sm,
          runSpacing: AgcSpacing.xs,
          children: [
            for (var i = 0; i < slots.length; i++)
              Builder(
                builder: (context) {
                  final slot = slots[i];
                  final data = slot.data;
                  final Color statusColor;
                  if (slot.isError) {
                    statusColor = AgcStatus.danger;
                  } else if (slot.isLoading) {
                    statusColor = AgcStatus.warning;
                  } else if (data != null) {
                    statusColor = AgcStatus.success;
                  } else {
                    statusColor = Theme.of(context).colorScheme.outline;
                  }
                  return FilterChip(
                    label: Text('ESC ${i + 1}'),
                    avatar: Icon(
                      Icons.memory_outlined,
                      color: statusColor,
                      size: 16,
                    ),
                    selected: data?.isSelected ?? false,
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    onSelected: data == null
                        ? null
                        : (v) => setState(() => data.isSelected = v),
                  );
                },
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildLogPanel(BuildContext context, AppLocalizations l10n) {
    if (_logs.isEmpty) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    final preview = _logs.first;
    final err = am32LogLineIsError(preview, l10n);

    return Material(
      color: scheme.surfaceContainerLow,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () => setState(() => _logExpanded = !_logExpanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AgcSpacing.md,
                vertical: AgcSpacing.sm,
              ),
              child: Row(
                children: [
                  Icon(
                    _logExpanded ? Icons.expand_more : Icons.chevron_right,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                  Text(
                    l10n.am32LogTitle,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(width: AgcSpacing.sm),
                  Expanded(
                    child: Text(
                      preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Consolas',
                        fontSize: 11,
                        color: err ? scheme.error : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (_logs.length > 1)
                    AgcStatusPill(
                      label: '${_logs.length}',
                      color: scheme.outline,
                      compact: true,
                    ),
                ],
              ),
            ),
          ),
          if (_logExpanded)
            Container(
              constraints: const BoxConstraints(maxHeight: 100),
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(
                AgcSpacing.md,
                0,
                AgcSpacing.md,
                AgcSpacing.sm,
              ),
              child: AgcFlatPanel(
                radius: AgcRadius.md,
                padding: const EdgeInsets.all(AgcSpacing.sm),
                child: ListView.builder(
                  reverse: true,
                  itemCount: _logs.length.clamp(0, 30),
                  itemBuilder: (context, i) {
                    final line = _logs[i];
                    final isErr = am32LogLineIsError(line, l10n);
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 1),
                      child: Text(
                        line,
                        style: TextStyle(
                          fontFamily: 'Consolas',
                          fontSize: 11,
                          height: 1.25,
                          color: isErr
                              ? scheme.error
                              : scheme.onSurface.withValues(alpha: 0.85),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFieldsTab(
    List<Am32SettingFieldDef> fields,
    List<Am32EscInfo> selected, {
    bool showSync = false,
    required bool canRead,
  }) {
    final l10n = AppLocalizations.of(context)!;
    if (selected.isEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(AgcSpacing.lg),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.settings_input_component_outlined,
                      size: 40,
                      color: Theme.of(context).colorScheme.primary.withValues(
                            alpha: 0.7,
                          ),
                    ),
                    const SizedBox(height: AgcSpacing.sm),
                    Text(
                      l10n.am32EmptyTitle,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(height: AgcSpacing.xs),
                    Text(
                      canRead
                          ? l10n.am32EmptyMessageCanRead
                          : l10n.am32EmptyMessageBlocked,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                    if (canRead) ...[
                      const SizedBox(height: AgcSpacing.md),
                      FilledButton.icon(
                        onPressed: _read,
                        icon: const Icon(Icons.download_outlined, size: 18),
                        label: Text(l10n.am32ReadFromEsc),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      );
    }

    final esc = selected.first;
    return ListView(
      padding: const EdgeInsets.all(AgcSpacing.md),
      children: [
        if (showSync)
          AgcSettingsSection(
            title: l10n.am32SyncSectionTitle,
            children: [
              SwitchListTile(
                title: Text(l10n.am32SyncAllEscsTitle),
                subtitle: Text(l10n.am32SyncAllEscsSubtitle),
                value: _syncAllEsc,
                onChanged: (v) => setState(() => _syncAllEsc = v),
              ),
            ],
          ),
        AgcSettingsSection(
          title: esc.displayName,
          subtitle: l10n.am32FirmwareSubtitle(esc.firmwareVersionLabel),
          children: fields.map((f) => _fieldTile(f, esc)).toList(),
        ),
      ],
    );
  }

  Widget _fieldTile(Am32SettingFieldDef def, Am32EscInfo esc) {
    final session = _ensureSession();
    switch (def.kind) {
      case Am32SettingWidgetKind.toggle:
        final v = (esc.settings[def.key] as int? ?? 0) != 0;
        return SwitchListTile(
          title: Text(def.label),
          value: v,
          onChanged: (nv) {
            session.updateSetting(
              esc,
              def.key,
              nv ? 1 : 0,
              syncAll: _syncAllEsc,
            );
            setState(() {});
          },
        );
      case Am32SettingWidgetKind.rtttl:
        return ListTile(
          title: Text(def.label),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: AgcSpacing.sm),
            child: TextField(
              controller: TextEditingController(
                text: esc.settings[def.key]?.toString() ?? '',
              ),
              maxLines: 3,
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.all(AgcSpacing.sm),
              ),
              onSubmitted: (t) {
                session.updateSetting(esc, def.key, t, syncAll: _syncAllEsc);
                setState(() {});
              },
            ),
          ),
        );
      case Am32SettingWidgetKind.slider:
        final v = (esc.settings[def.key] as int? ?? def.min).toDouble();
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            AgcSpacing.lg,
            AgcSpacing.sm,
            AgcSpacing.lg,
            AgcSpacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: Text(def.label)),
                  Text(
                    '${v.toInt()}',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ],
              ),
              Slider(
                min: def.min.toDouble(),
                max: def.max.toDouble(),
                divisions: def.max - def.min,
                value: v.clamp(def.min.toDouble(), def.max.toDouble()),
                onChanged: (nv) {
                  session.updateSetting(
                    esc,
                    def.key,
                    nv.round(),
                    syncAll: _syncAllEsc,
                  );
                  setState(() {});
                },
              ),
            ],
          ),
        );
    }
  }
}
