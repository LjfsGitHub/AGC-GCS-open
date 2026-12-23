import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../config/app_theme.dart';
import '../models/mission_item.dart';
import 'frosted_glass.dart';
import '../theme/agc_tokens.dart';

/// 用户确认的参考点、默认高度、方位角（真北、顺时针）与水平距离（米）。
class RelativeWaypointInputResult {
  const RelativeWaypointInputResult({
    required this.originWgs84,
    required this.defaultAltitude,
    required this.bearingDegrees,
    required this.distanceMeters,
  });

  final LatLng originWgs84;
  final double defaultAltitude;
  final double bearingDegrees;
  final double distanceMeters;
}

enum _RelativeRefKind { home, selectedWaypoint, lastWaypoint }

/// 输入「参考点 + 方位 + 距离」；固定参考或可选参考（工具栏）。
///
/// **固定参考**：传 [fixedOriginWgs84] 与 [fixedDefaultAltitude]（通常来自某航点或 HOME）。
///
/// **可选参考**：两者为 null，并传 [homeWgs84]、[homeAltitude]、[missionItems]（可为空列表）。
class RelativeWaypointInputDialog extends StatefulWidget {
  const RelativeWaypointInputDialog({
    super.key,
    this.fixedOriginWgs84,
    this.fixedDefaultAltitude,
    this.homeWgs84,
    this.homeAltitude,
    this.missionItems,
    this.selectedMissionIndex,
    this.missionDefaultAltM,
    required this.l10n,
  }) : assert(
          (fixedOriginWgs84 != null && fixedDefaultAltitude != null) ||
              (homeWgs84 != null && homeAltitude != null),
          'Use fixed origin + altitude, or home + homeAltitude for picker mode.',
        );

  final LatLng? fixedOriginWgs84;
  final double? fixedDefaultAltitude;

  final LatLng? homeWgs84;
  final double? homeAltitude;
  final List<MissionItem>? missionItems;
  final int? selectedMissionIndex;
  /// 新建航点默认相对高度（对标 MP DefaultAlt）；可选参考模式下始终用此值。
  final double? missionDefaultAltM;

  final AppLocalizations l10n;

  bool get _fixedOrigin => fixedOriginWgs84 != null;

  @override
  State<RelativeWaypointInputDialog> createState() =>
      _RelativeWaypointInputDialogState();
}

class _RelativeWaypointInputDialogState
    extends State<RelativeWaypointInputDialog> {
  late final TextEditingController _bearingController;
  late final TextEditingController _distanceController;
  late _RelativeRefKind _refKind;
  String? _errorText;

  List<MissionItem> get _items => widget.missionItems ?? const [];

  @override
  void initState() {
    super.initState();
    _bearingController = TextEditingController(text: '0');
    _distanceController = TextEditingController(text: '100');
    _refKind = _coerceRefKind(_initialRefKind());
  }

  _RelativeRefKind _initialRefKind() {
    if (widget._fixedOrigin) {
      return _RelativeRefKind.home;
    }
    if (_isValidSelectedIndex(_items, widget.selectedMissionIndex)) {
      return _RelativeRefKind.selectedWaypoint;
    }
    if (_lastNonHomeWaypoint(_items) != null) {
      return _RelativeRefKind.lastWaypoint;
    }
    return _RelativeRefKind.home;
  }

  _RelativeRefKind _coerceRefKind(_RelativeRefKind k) {
    if (widget._fixedOrigin) return k;
    if (k == _RelativeRefKind.selectedWaypoint &&
        !_isValidSelectedIndex(_items, widget.selectedMissionIndex)) {
      return _lastNonHomeWaypoint(_items) != null
          ? _RelativeRefKind.lastWaypoint
          : _RelativeRefKind.home;
    }
    if (k == _RelativeRefKind.lastWaypoint &&
        _lastNonHomeWaypoint(_items) == null) {
      return _RelativeRefKind.home;
    }
    return k;
  }

  @override
  void dispose() {
    _bearingController.dispose();
    _distanceController.dispose();
    super.dispose();
  }

  MissionItem? _lastNonHomeWaypoint(List<MissionItem> items) {
    for (var i = items.length - 1; i >= 0; i--) {
      if (items[i].seq != 0) return items[i];
    }
    return null;
  }

  bool _isValidSelectedIndex(List<MissionItem> items, int? idx) {
    if (idx == null || idx < 0 || idx >= items.length) return false;
    return items[idx].seq != 0;
  }

  LatLng _originWgs84() {
    if (widget._fixedOrigin) {
      return widget.fixedOriginWgs84!;
    }
    final home = widget.homeWgs84!;
    switch (_refKind) {
      case _RelativeRefKind.home:
        return home;
      case _RelativeRefKind.selectedWaypoint:
        final idx = widget.selectedMissionIndex;
        if (_isValidSelectedIndex(_items, idx)) {
          final it = _items[idx!];
          return LatLng(it.latitude, it.longitude);
        }
        return home;
      case _RelativeRefKind.lastWaypoint:
        final last = _lastNonHomeWaypoint(_items);
        if (last != null) {
          return LatLng(last.latitude, last.longitude);
        }
        return home;
    }
  }

  double _defaultAltitude() {
    if (widget._fixedOrigin) {
      return widget.fixedDefaultAltitude!;
    }
    return widget.missionDefaultAltM ?? 50.0;
  }

  double _normalizeBearingDeg(double deg) {
    var d = deg % 360.0;
    if (d < 0) d += 360.0;
    return d;
  }

  void _submit() {
    final dist = double.tryParse(_distanceController.text.trim());
    final bear = double.tryParse(_bearingController.text.trim());
    final l10n = widget.l10n;
    if (dist == null || dist <= 0) {
      setState(() => _errorText = l10n.relativeWaypointInvalidDistance);
      return;
    }
    if (bear == null) {
      setState(() => _errorText = l10n.relativeWaypointInvalidBearing);
      return;
    }
    setState(() => _errorText = null);
    Navigator.of(context).pop(RelativeWaypointInputResult(
      originWgs84: _originWgs84(),
      defaultAltitude: _defaultAltitude(),
      bearingDegrees: _normalizeBearingDeg(bear),
      distanceMeters: dist,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    final l10n = widget.l10n;
    final hasWaypoints = _lastNonHomeWaypoint(_items) != null;
    final selectedOk =
        _isValidSelectedIndex(_items, widget.selectedMissionIndex);

    return Dialog(
      backgroundColor: Colors.transparent,
      child: FrostedGlassPanel(
        radius: AgcRadius.md,
        showBorder: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: glass.buttonBackground,
                  border: Border(
                    bottom: BorderSide(
                        color: glass.panelBorder.withValues(alpha: 0.3)),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.relativeWaypointTitle,
                        style: TextStyle(
                          color: glass.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close, color: glass.iconColor, size: 20),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!widget._fixedOrigin) ...[
                      Text(
                        l10n.relativeWaypointReferenceLabel,
                        style:
                            TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<_RelativeRefKind>(
                        value: _refKind,
                        decoration: InputDecoration(
                          isDense: true,
                          filled: true,
                          fillColor:
                              glass.buttonBackground.withValues(alpha: 0.5),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AgcRadius.sm),
                            borderSide: BorderSide(color: glass.panelBorder),
                          ),
                        ),
                        dropdownColor: AppTheme.dropdownMenuBackground(context),
                        style:
                            TextStyle(color: glass.textPrimary, fontSize: 14),
                        items: [
                          DropdownMenuItem(
                            value: _RelativeRefKind.home,
                            child: Text(l10n.relativeWaypointRefHome),
                          ),
                          DropdownMenuItem(
                            value: _RelativeRefKind.selectedWaypoint,
                            enabled: selectedOk,
                            child: Text(l10n.relativeWaypointRefSelected),
                          ),
                          DropdownMenuItem(
                            value: _RelativeRefKind.lastWaypoint,
                            enabled: hasWaypoints,
                            child: Text(l10n.relativeWaypointRefLast),
                          ),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() => _refKind = _coerceRefKind(v));
                        },
                      ),
                      const SizedBox(height: 14),
                    ],
                    Text(
                      l10n.relativeWaypointBearingLabel,
                      style:
                          TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _bearingController,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true, signed: true),
                      style: TextStyle(color: glass.textPrimary),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: '0–360',
                        filled: true,
                        fillColor:
                            glass.buttonBackground.withValues(alpha: 0.5),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AgcRadius.sm),
                          borderSide: BorderSide(color: glass.panelBorder),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      l10n.relativeWaypointDistanceLabel,
                      style:
                          TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _distanceController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      style: TextStyle(color: glass.textPrimary),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'm',
                        filled: true,
                        fillColor:
                            glass.buttonBackground.withValues(alpha: 0.5),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AgcRadius.sm),
                          borderSide: BorderSide(color: glass.panelBorder),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      l10n.relativeWaypointTrueNorthHint,
                      style:
                          TextStyle(color: glass.textSecondary, fontSize: 11),
                    ),
                    if (_errorText != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _errorText!,
                        style: const TextStyle(
                            color: Colors.redAccent, fontSize: AgcType.bodySmall),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(l10n.cancel),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _submit,
                      child: Text(l10n.confirm),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
