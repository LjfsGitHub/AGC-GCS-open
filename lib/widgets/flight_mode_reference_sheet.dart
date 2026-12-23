import 'package:flutter/material.dart';

import '../models/flight_mode_reference.dart';
import '../theme/agc_tokens.dart';
import '../utils/vehicle_type_detector.dart';
import 'agc/agc_center_sheet.dart';
import 'flight_mode_dialog.dart';
import '../utils/app_text.dart';

/// 打开飞行模式功能说明弹层。
Future<void> showFlightModeReferenceSheet({
  required BuildContext context,
  required List<FlightModeItem> modes,
  required FlightModeRefContext refContext,
  String? initialModeLabel,
}) {
  return showAgcCenterSheet<void>(
    context: context,
    scrollable: false,
    maxWidth: 680,
    builder: (ctx) {
      return _FlightModeReferenceSheet(
        modes: modes,
        refContext: refContext,
        initialModeLabel: initialModeLabel,
      );
    },
  );
}

class _FlightModeReferenceSheet extends StatefulWidget {
  const _FlightModeReferenceSheet({
    required this.modes,
    required this.refContext,
    this.initialModeLabel,
  });

  final List<FlightModeItem> modes;
  final FlightModeRefContext refContext;
  final String? initialModeLabel;

  @override
  State<_FlightModeReferenceSheet> createState() =>
      _FlightModeReferenceSheetState();
}

class _FlightModeReferenceSheetState extends State<_FlightModeReferenceSheet> {
  final TextEditingController _searchController = TextEditingController();
  FlightModeCategory? _categoryFilter;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() => _query = _searchController.text.trim().toLowerCase());
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _isZh =>
      Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');

  String _categoryLabel(FlightModeCategory category) {
    switch (category) {
      case FlightModeCategory.manual:
        return _isZh ? '手动' : 'Manual';
      case FlightModeCategory.assisted:
        return _isZh ? '辅助' : 'Assisted';
      case FlightModeCategory.auto:
        return _isZh ? '自动' : 'Auto';
    }
  }

  List<FlightModeItem> get _filteredModes {
    return widget.modes.where((mode) {
      if (_categoryFilter != null && mode.category != _categoryFilter) {
        return false;
      }
      if (_query.isEmpty) return true;
      final (primary, secondary) = mode.displayParts(context);
      final haystack =
          '${primary.toLowerCase()} ${mode.label.toLowerCase()} ${secondary?.toLowerCase() ?? ''}';
      final entry = FlightModeReference.lookup(
        context: widget.refContext,
        modeLabel: mode.label,
      );
      if (haystack.contains(_query)) return true;
      if (entry != null &&
          entry.description(_isZh).toLowerCase().contains(_query)) {
        return true;
      }
      return false;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final maxH = agcCenterSheetMaxHeight(context, factor: 0.88);
    final ctxLabel =
        FlightModeReference.contextDisplayName(widget.refContext, _isZh);
    final initialKey = widget.initialModeLabel != null
        ? FlightModeReference.normalizeKey(widget.initialModeLabel!)
        : null;
    final filtered = _filteredModes;

    return SizedBox(
      height: maxH,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AgcSpacing.lg,
              AgcSpacing.md,
              AgcSpacing.sm,
              AgcSpacing.sm,
            ),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 18,
                  decoration: BoxDecoration(
                    color: AgcSurface.accent(context),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: AgcSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isZh ? '飞行模式功能说明' : 'Flight Mode Reference',
                        style: TextStyle(
                          color: scheme.onSurface,
                          fontSize: AgcType.subtitle,
                          fontWeight: AgcType.semibold,
                        ),
                      ),
                      Text(
                        ctxLabel,
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: AgcType.caption,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  icon: Icon(Icons.close, color: scheme.onSurfaceVariant),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AgcSpacing.lg),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                isDense: true,
                hintText: _isZh ? AppText.tr('搜索模式名或说明…', 'Search mode name or description…') : 'Search modes…',
                prefixIcon: const Icon(Icons.search, size: 20),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
            ),
          ),
          const SizedBox(height: AgcSpacing.sm),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AgcSpacing.lg),
            child: Row(
              children: [
                FilterChip(
                  label: Text(_isZh ? AppText.tr('全部', 'All') : 'All'),
                  selected: _categoryFilter == null,
                  onSelected: (_) => setState(() => _categoryFilter = null),
                ),
                const SizedBox(width: 6),
                for (final cat in FlightModeCategory.values) ...[
                  FilterChip(
                    label: Text(_categoryLabel(cat)),
                    selected: _categoryFilter == cat,
                    onSelected: (v) => setState(
                      () => _categoryFilter = v ? cat : null,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
          const SizedBox(height: AgcSpacing.sm),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      _isZh ? '无匹配模式' : 'No matching modes',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(
                      AgcSpacing.lg,
                      0,
                      AgcSpacing.lg,
                      AgcSpacing.lg,
                    ),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final mode = filtered[index];
                      final entry = FlightModeReference.lookup(
                        context: widget.refContext,
                        modeLabel: mode.label,
                      );
                      final (primary, secondary) = mode.displayParts(context);
                      final expanded = initialKey != null &&
                          FlightModeReference.normalizeKey(mode.label) ==
                              initialKey;
                      return _ModeReferenceTile(
                        mode: mode,
                        primary: primary,
                        secondary: secondary,
                        entry: entry,
                        categoryLabel: _categoryLabel(mode.category),
                        isZh: _isZh,
                        initiallyExpanded: expanded,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _ModeReferenceTile extends StatelessWidget {
  const _ModeReferenceTile({
    required this.mode,
    required this.primary,
    required this.secondary,
    required this.entry,
    required this.categoryLabel,
    required this.isZh,
    this.initiallyExpanded = false,
  });

  final FlightModeItem mode;
  final String primary;
  final String? secondary;
  final FlightModeReferenceEntry? entry;
  final String categoryLabel;
  final bool isZh;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = AgcSurface.accent(context);
    final desc = entry?.description(isZh) ??
        (isZh
            ? AppText.ui('暂无该模式的详细说明，请参考 ArduPilot/PX4 官方文档。')
            : 'No detailed description yet; see ArduPilot/PX4 docs.');
    final tips = entry?.tips(isZh);

    return Padding(
      padding: const EdgeInsets.only(bottom: AgcSpacing.sm),
      child: Material(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(AgcRadius.md),
        child: ExpansionTile(
          initiallyExpanded: initiallyExpanded,
          tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          leading: Icon(mode.icon, color: accent, size: 22),
          title: Text(
            primary,
            style: TextStyle(
              color: scheme.onSurface,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
          subtitle: Row(
            children: [
              if (secondary != null) ...[
                Flexible(
                  child: Text(
                    secondary!,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AgcRadius.xs),
                ),
                child: Text(
                  categoryLabel,
                  style: TextStyle(color: accent, fontSize: AgcType.micro),
                ),
              ),
            ],
          ),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                desc,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
            ),
            if (tips != null) ...[
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.lightbulb_outline,
                      size: 16, color: AgcStatus.warning),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      tips,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: AgcType.bodySmall,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 从遥测推断机型并打开说明弹层。
Future<void> showFlightModeReferenceForTelemetry({
  required BuildContext context,
  required int autopilotType,
  required int mavType,
  String? firmwareName,
  String? firmwareVersion,
  Map<String, dynamic>? parameters,
  String? initialModeLabel,
}) {
  final paramMap = parameters ?? const {};
  final vehicleType = paramMap.isNotEmpty
      ? VehicleTypeDetector.detectVehicleType(
          paramMap.map((k, v) => MapEntry(k.toString(), v)),
          mavType,
          firmwareVersion: firmwareVersion,
          firmwareName: firmwareName,
        )
      : VehicleType.unknown;
  final refContext = FlightModeReference.contextFor(
    autopilotType: autopilotType,
    vehicleType: vehicleType,
  );
  final modes = FlightModeItem.getModesForAutopilot(
    autopilotType,
    mavType: mavType,
    firmwareName: firmwareName,
    firmwareVersion: firmwareVersion,
    parameters: paramMap,
  );
  return showFlightModeReferenceSheet(
    context: context,
    modes: modes,
    refContext: refContext,
    initialModeLabel: initialModeLabel,
  );
}
