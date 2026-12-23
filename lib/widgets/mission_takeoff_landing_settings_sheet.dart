import 'package:flutter/material.dart';

import 'package:agc_flutter/l10n/app_localizations.dart';

import '../config/app_theme.dart';
import '../models/mission_takeoff_landing_settings.dart';
import '../theme/agc_tokens.dart';

/// 底部弹窗展示范围：与顶栏「起飞盘旋」「下降盘旋」一一对应。
enum MissionTakeoffLandingSheetScope {
  takeoff,
  landing,
}

/// 起降盘旋模板参数底部弹窗（按 [scope] 仅显示起飞段或降落段）。
class MissionTakeoffLandingSettingsSheet extends StatefulWidget {
  const MissionTakeoffLandingSettingsSheet({
    super.key,
    required this.initial,
    required this.scope,
  });

  final MissionTakeoffLandingSettings initial;
  final MissionTakeoffLandingSheetScope scope;

  @override
  State<MissionTakeoffLandingSettingsSheet> createState() =>
      _MissionTakeoffLandingSettingsSheetState();
}

class _MissionTakeoffLandingSettingsSheetState
    extends State<MissionTakeoffLandingSettingsSheet> {
  late TextEditingController _toClimbAlt;
  late TextEditingController _toLoiterAlt;
  late TextEditingController _toLoiterR;
  late TextEditingController _toNorthOff;
  late TextEditingController _toLoiterTurns;
  late TextEditingController _ldLoiterAlt;
  late TextEditingController _ldLoiterR;
  late TextEditingController _ldSouthOff;
  late TextEditingController _ldLoiterTurns;
  late TextEditingController _landAbort;
  late TextEditingController _toLoLat;
  late TextEditingController _toLoLon;
  late TextEditingController _ldLoLat;
  late TextEditingController _ldLoLon;
  late TextEditingController _landLat;
  late TextEditingController _landLon;
  bool _takeoffLoiterCw = true;
  bool _landingLoiterCw = true;

  static String _fmtNum(double x) {
    if ((x - x.round()).abs() < 1e-6) return '${x.round()}';
    return x.toString();
  }

  static String? _fmtOpt(double? x) => x == null ? null : _fmtNum(x);

  bool get _takeoffScope =>
      widget.scope == MissionTakeoffLandingSheetScope.takeoff;

  @override
  void initState() {
    super.initState();
    final tl = widget.initial;
    _takeoffLoiterCw = tl.takeoffLoiterClockwise;
    _landingLoiterCw = tl.landingLoiterClockwise;
    _toClimbAlt =
        TextEditingController(text: _fmtNum(tl.takeoffClimbAltitudeM));
    _toLoiterAlt =
        TextEditingController(text: _fmtNum(tl.takeoffLoiterAltitudeM));
    _toLoiterR = TextEditingController(text: _fmtNum(tl.takeoffLoiterRadiusM));
    _toNorthOff =
        TextEditingController(text: _fmtNum(tl.takeoffLoiterOffsetNorthM));
    _toLoiterTurns =
        TextEditingController(text: _fmtNum(tl.takeoffLoiterTurns));
    _ldLoiterAlt =
        TextEditingController(text: _fmtNum(tl.landingLoiterAltitudeM));
    _ldLoiterR = TextEditingController(text: _fmtNum(tl.landingLoiterRadiusM));
    _ldSouthOff =
        TextEditingController(text: _fmtNum(tl.landingLoiterOffsetSouthM));
    _ldLoiterTurns =
        TextEditingController(text: _fmtNum(tl.landingLoiterTurns));
    _landAbort = TextEditingController(text: _fmtNum(tl.landAbortAltitudeM));
    _toLoLat =
        TextEditingController(text: _fmtOpt(tl.takeoffLoiterLatitude) ?? '');
    _toLoLon =
        TextEditingController(text: _fmtOpt(tl.takeoffLoiterLongitude) ?? '');
    _ldLoLat =
        TextEditingController(text: _fmtOpt(tl.landingLoiterLatitude) ?? '');
    _ldLoLon =
        TextEditingController(text: _fmtOpt(tl.landingLoiterLongitude) ?? '');
    _landLat = TextEditingController(text: _fmtOpt(tl.landingLatitude) ?? '');
    _landLon = TextEditingController(text: _fmtOpt(tl.landingLongitude) ?? '');
  }

  @override
  void dispose() {
    _toClimbAlt.dispose();
    _toLoiterAlt.dispose();
    _toLoiterR.dispose();
    _toNorthOff.dispose();
    _toLoiterTurns.dispose();
    _ldLoiterAlt.dispose();
    _ldLoiterR.dispose();
    _ldSouthOff.dispose();
    _ldLoiterTurns.dispose();
    _landAbort.dispose();
    _toLoLat.dispose();
    _toLoLon.dispose();
    _ldLoLat.dispose();
    _ldLoLon.dispose();
    _landLat.dispose();
    _landLon.dispose();
    super.dispose();
  }

  MissionTakeoffLandingSettings _buildResult() {
    final b = widget.initial;
    double p(TextEditingController c, double d) {
      final v = double.tryParse(c.text.trim());
      if (v == null || v.isNaN) return d;
      return v;
    }

    double? op(TextEditingController c) {
      final s = c.text.trim();
      if (s.isEmpty) return null;
      return double.tryParse(s);
    }

    if (_takeoffScope) {
      return MissionTakeoffLandingSettings(
        takeoffClimbAltitudeM:
            p(_toClimbAlt, b.takeoffClimbAltitudeM).clamp(0.5, 8000),
        takeoffLoiterAltitudeM:
            p(_toLoiterAlt, b.takeoffLoiterAltitudeM).clamp(0.5, 8000),
        takeoffLoiterRadiusM:
            p(_toLoiterR, b.takeoffLoiterRadiusM).clamp(5, 5000),
        takeoffLoiterClockwise: _takeoffLoiterCw,
        takeoffLoiterOffsetNorthM:
            p(_toNorthOff, b.takeoffLoiterOffsetNorthM).clamp(0, 1e6),
        takeoffLoiterTurns:
            p(_toLoiterTurns, b.takeoffLoiterTurns).clamp(0.25, 999),
        takeoffLoiterLatitude: op(_toLoLat),
        takeoffLoiterLongitude: op(_toLoLon),
        landingLoiterAltitudeM: b.landingLoiterAltitudeM,
        landingLoiterRadiusM: b.landingLoiterRadiusM,
        landingLoiterClockwise: b.landingLoiterClockwise,
        landingLoiterOffsetSouthM: b.landingLoiterOffsetSouthM,
        landingLoiterTurns: b.landingLoiterTurns,
        landingLoiterLatitude: b.landingLoiterLatitude,
        landingLoiterLongitude: b.landingLoiterLongitude,
        landingLatitude: b.landingLatitude,
        landingLongitude: b.landingLongitude,
        landAbortAltitudeM: b.landAbortAltitudeM,
      );
    }

    return MissionTakeoffLandingSettings(
      takeoffClimbAltitudeM: b.takeoffClimbAltitudeM,
      takeoffLoiterAltitudeM: b.takeoffLoiterAltitudeM,
      takeoffLoiterRadiusM: b.takeoffLoiterRadiusM,
      takeoffLoiterClockwise: b.takeoffLoiterClockwise,
      takeoffLoiterOffsetNorthM: b.takeoffLoiterOffsetNorthM,
      takeoffLoiterTurns: b.takeoffLoiterTurns,
      takeoffLoiterLatitude: b.takeoffLoiterLatitude,
      takeoffLoiterLongitude: b.takeoffLoiterLongitude,
      landingLoiterAltitudeM:
          p(_ldLoiterAlt, b.landingLoiterAltitudeM).clamp(0.5, 8000),
      landingLoiterRadiusM:
          p(_ldLoiterR, b.landingLoiterRadiusM).clamp(5, 5000),
      landingLoiterClockwise: _landingLoiterCw,
      landingLoiterOffsetSouthM:
          p(_ldSouthOff, b.landingLoiterOffsetSouthM).clamp(0, 1e6),
      landingLoiterTurns:
          p(_ldLoiterTurns, b.landingLoiterTurns).clamp(0.25, 999),
      landingLoiterLatitude: op(_ldLoLat),
      landingLoiterLongitude: op(_ldLoLon),
      landingLatitude: op(_landLat),
      landingLongitude: op(_landLon),
      landAbortAltitudeM: p(_landAbort, b.landAbortAltitudeM).clamp(0, 8000),
    );
  }

  void _onConfirm() {
    if (!mounted) return;
    Navigator.of(context).pop(_buildResult());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final glass = FrostedGlassTheme.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    final title = _takeoffScope
        ? l10n.missionTakeoffLoiterSheetTitle
        : l10n.missionLandingLoiterSheetTitle;
    final subtitle = _takeoffScope
        ? l10n.missionTakeoffLoiterSheetSubtitle
        : l10n.missionLandingLoiterSheetSubtitle;

    Widget tlNumField(TextEditingController c, String label) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: TextStyle(color: glass.textPrimary, fontSize: 14),
          decoration: glass.fieldDecoration(
            context: context,
            labelText: label,
          ),
        ),
      );
    }

    final h = MediaQuery.sizeOf(context).height;
    final sheetH = _takeoffScope
        ? (h * 0.72).clamp(320.0, h * 0.9)
        : (h * 0.78).clamp(340.0, h * 0.92);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 12,
          bottom: 12 + bottomInset,
        ),
        child: SizedBox(
          height: sheetH,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: glass.textSecondary.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                title,
                style: TextStyle(
                  color: glass.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: TextStyle(
                  color: glass.textSecondary,
                  fontSize: AgcType.bodySmall,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView(
                  children: [
                    if (_takeoffScope) ...[
                      Text(
                        l10n.missionInsertTakeoffLoiter,
                        style: TextStyle(
                          color: glass.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      tlNumField(_toClimbAlt, l10n.missionTakeoffClimbAltLabel),
                      tlNumField(
                          _toLoiterAlt, l10n.missionTakeoffLoiterAltLabel),
                      tlNumField(_toLoiterR, l10n.missionLoiterRadiusLabel),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          _takeoffLoiterCw
                              ? l10n.missionLoiterClockwise
                              : l10n.missionTemplateCounterClockwise,
                          style:
                              TextStyle(color: glass.textPrimary, fontSize: 14),
                        ),
                        value: _takeoffLoiterCw,
                        onChanged: (v) => setState(() => _takeoffLoiterCw = v),
                      ),
                      tlNumField(
                        _toNorthOff,
                        l10n.missionTakeoffLoiterNorthOffsetLabel,
                      ),
                      tlNumField(_toLoiterTurns, l10n.loiterTurns),
                      const SizedBox(height: 4),
                      Text(
                        l10n.missionOptionalWgs84Title,
                        style:
                            TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.missionInsertTakeoffLoiter,
                        style:
                            TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child:
                                tlNumField(_toLoLat, l10n.missionLatitudeShort),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: tlNumField(
                                _toLoLon, l10n.missionLongitudeShort),
                          ),
                        ],
                      ),
                    ] else ...[
                      Text(
                        l10n.missionInsertLandingLoiter,
                        style: TextStyle(
                          color: glass.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      tlNumField(
                          _ldLoiterAlt, l10n.missionLandingLoiterAltLabel),
                      tlNumField(_ldLoiterR, l10n.missionLoiterRadiusLabel),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          _landingLoiterCw
                              ? l10n.missionLoiterClockwise
                              : l10n.missionTemplateCounterClockwise,
                          style:
                              TextStyle(color: glass.textPrimary, fontSize: 14),
                        ),
                        value: _landingLoiterCw,
                        onChanged: (v) => setState(() => _landingLoiterCw = v),
                      ),
                      tlNumField(
                        _ldSouthOff,
                        l10n.missionLandingLoiterSouthOffsetLabel,
                      ),
                      tlNumField(_ldLoiterTurns, l10n.loiterTurns),
                      tlNumField(_landAbort, l10n.missionLandAbortAltLabel),
                      const SizedBox(height: 4),
                      Text(
                        l10n.missionOptionalWgs84Title,
                        style:
                            TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.missionInsertLandingLoiter,
                        style:
                            TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child:
                                tlNumField(_ldLoLat, l10n.missionLatitudeShort),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: tlNumField(
                                _ldLoLon, l10n.missionLongitudeShort),
                          ),
                        ],
                      ),
                      Text(
                        l10n.missionFinishLand,
                        style:
                            TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child:
                                tlNumField(_landLat, l10n.missionLatitudeShort),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: tlNumField(
                                _landLon, l10n.missionLongitudeShort),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(l10n.cancel),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _onConfirm,
                      child: Text(l10n.confirm),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
