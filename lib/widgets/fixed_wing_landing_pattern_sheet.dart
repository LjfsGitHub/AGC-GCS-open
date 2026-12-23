import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'package:agc_flutter/l10n/app_localizations.dart';

import '../config/app_theme.dart';
import '../models/mission_takeoff_landing_settings.dart';
import '../utils/custom_alert.dart';
import '../utils/mission_fixed_wing_landing_pattern.dart';
import '../theme/agc_tokens.dart';

/// 底部表单确认后的结果（插入 [MissionFixedWingLandingPattern.buildSequence]）。
class FixedWingLandingPatternSheetResult {
  const FixedWingLandingPatternSheetResult({
    required this.landWgs84,
    required this.finalApproachBearingDeg,
    required this.distanceLandToApproachM,
    required this.distanceApproachToPreApproachM,
    required this.loiterAltitudeM,
    required this.loiterRadiusM,
    required this.loiterClockwise,
    required this.landAbortAltitudeM,
    required this.headingRequired,
    this.xtrack = 0.0,
    this.addPreApproachLoiter = false,
    this.distancePreApproachToHoldM = 300,
    this.preLoiterTurns = 2,
    this.preLoiterAltitudeM,
  });

  final LatLng landWgs84;
  final double finalApproachBearingDeg;
  final double distanceLandToApproachM;
  final double distanceApproachToPreApproachM;
  final double loiterAltitudeM;
  final double loiterRadiusM;
  final bool loiterClockwise;
  final double landAbortAltitudeM;
  final double headingRequired;
  final double xtrack;
  final bool addPreApproachLoiter;
  final double distancePreApproachToHoldM;
  final double preLoiterTurns;
  final double? preLoiterAltitudeM;
}

/// 固定翼降落进场：共线三点半径 + 高度；在预进近点上空盘旋下高后直线进场（工单#29）。
class FixedWingLandingPatternSheet extends StatefulWidget {
  const FixedWingLandingPatternSheet({
    super.key,
    required this.initialLandWgs84,
    required this.initialFinalApproachBearingDeg,
    required this.settings,
  });

  final LatLng initialLandWgs84;
  final double initialFinalApproachBearingDeg;
  final MissionTakeoffLandingSettings settings;

  @override
  State<FixedWingLandingPatternSheet> createState() =>
      _FixedWingLandingPatternSheetState();
}

class _FixedWingLandingPatternSheetState
    extends State<FixedWingLandingPatternSheet> {
  late TextEditingController _ldLat;
  late TextEditingController _ldLon;
  late TextEditingController _bearing;
  late TextEditingController _dLandApp;
  late TextEditingController _dAppPre;
  late TextEditingController _loAlt;
  late TextEditingController _radius;
  late TextEditingController _landAbort;
  late TextEditingController _xtrack;
  late TextEditingController _dHold;
  late TextEditingController _preLoiterTurns;
  late TextEditingController _preLoiterAlt;
  bool _clockwise = true;
  bool _headingToNext = true;
  bool _preLoiter = false;

  static String _fmt(double x) {
    if ((x - x.round()).abs() < 1e-9) return '${x.round()}';
    return x.toStringAsFixed(6);
  }

  static String _fmtBear(double x) {
    return x.toStringAsFixed(1);
  }

  @override
  void initState() {
    super.initState();
    final s = widget.settings;
    _clockwise = s.landingLoiterClockwise;
    _ldLat = TextEditingController(
      text: _fmt(widget.initialLandWgs84.latitude),
    );
    _ldLon = TextEditingController(
      text: _fmt(widget.initialLandWgs84.longitude),
    );
    _bearing = TextEditingController(
      text: _fmtBear(
        MissionFixedWingLandingPattern.normalizeBearingDeg(
          widget.initialFinalApproachBearingDeg,
        ),
      ),
    );
    _dLandApp = TextEditingController(text: '400');
    _dAppPre = TextEditingController(text: '400');
    _loAlt = TextEditingController(text: _fmt(s.landingLoiterAltitudeM));
    _radius = TextEditingController(text: _fmt(s.landingLoiterRadiusM));
    _landAbort = TextEditingController(text: _fmt(s.landAbortAltitudeM));
    _xtrack = TextEditingController(text: '0');
    _dHold = TextEditingController(text: '300');
    _preLoiterTurns = TextEditingController(text: '2');
    _preLoiterAlt = TextEditingController();
  }

  @override
  void dispose() {
    _ldLat.dispose();
    _ldLon.dispose();
    _bearing.dispose();
    _dLandApp.dispose();
    _dAppPre.dispose();
    _loAlt.dispose();
    _radius.dispose();
    _landAbort.dispose();
    _xtrack.dispose();
    _dHold.dispose();
    _preLoiterTurns.dispose();
    _preLoiterAlt.dispose();
    super.dispose();
  }

  double _parseD(TextEditingController c, double fallback) {
    final v = double.tryParse(c.text.trim());
    return v ?? fallback;
  }

  void _onConfirm() {
    final l10n = AppLocalizations.of(context)!;
    final ldLa = double.tryParse(_ldLat.text.trim());
    final ldLo = double.tryParse(_ldLon.text.trim());
    final br = double.tryParse(_bearing.text.trim());
    if (ldLa == null ||
        ldLo == null ||
        br == null ||
        ldLa.abs() > 90 ||
        ldLo.abs() > 180) {
      CustomAlert.showError(context, l10n.invalidCoordinates);
      return;
    }
    final dLa = _parseD(_dLandApp, 400);
    final dAp = _parseD(_dAppPre, 400);
    if (dLa < 30 || dAp < 30) {
      CustomAlert.showError(
          context, l10n.missionFixedWingLandingDistanceTooSmall);
      return;
    }
    double? preAlt;
    final preAltTxt = _preLoiterAlt.text.trim();
    if (preAltTxt.isNotEmpty) {
      preAlt = double.tryParse(preAltTxt);
      if (preAlt == null) {
        CustomAlert.showError(
            context, l10n.missionFixedWingLandingInvalidOptionalAlt);
        return;
      }
    }

    Navigator.of(context).pop(
      FixedWingLandingPatternSheetResult(
        landWgs84: LatLng(ldLa, ldLo),
        finalApproachBearingDeg:
            MissionFixedWingLandingPattern.normalizeBearingDeg(br),
        distanceLandToApproachM: dLa,
        distanceApproachToPreApproachM: dAp,
        loiterAltitudeM:
            _parseD(_loAlt, widget.settings.landingLoiterAltitudeM),
        loiterRadiusM: _parseD(_radius, widget.settings.landingLoiterRadiusM)
            .abs()
            .clamp(5.0, 5000.0),
        loiterClockwise: _clockwise,
        landAbortAltitudeM: _parseD(_landAbort, 0).clamp(0.0, 5000.0),
        headingRequired: _headingToNext ? 1.0 : 0.0,
        xtrack: _parseD(_xtrack, 0).clamp(0.0, 1.0),
        addPreApproachLoiter: _preLoiter,
        distancePreApproachToHoldM: _parseD(_dHold, 300).clamp(50.0, 20000.0),
        preLoiterTurns: _parseD(_preLoiterTurns, 2).clamp(0.5, 99.0),
        preLoiterAltitudeM: preAlt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final glass = FrostedGlassTheme.of(context);
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    Widget numField(TextEditingController c, String label) {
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
    final sheetH = (h * 0.82).clamp(380.0, h * 0.94);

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
                l10n.missionInsertFixedWingLandingPattern,
                style: TextStyle(
                  color: glass.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                l10n.missionFixedWingLandingPatternSubtitle,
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
                    Text(
                      l10n.missionFinishLand,
                      style: TextStyle(
                        color: glass.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: numField(_ldLat, l10n.missionLatitudeShort),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: numField(_ldLon, l10n.missionLongitudeShort),
                        ),
                      ],
                    ),
                    numField(
                      _bearing,
                      l10n.missionFixedWingLandingFinalApproachBearing,
                    ),
                    numField(
                      _dLandApp,
                      l10n.missionFixedWingLandingDistLandToApproach,
                    ),
                    numField(
                      _dAppPre,
                      l10n.missionFixedWingLandingDistApproachToPreApproach,
                    ),
                    Text(
                      l10n.missionFixedWingLandingCollinearHint,
                      style: TextStyle(
                        color: glass.textSecondary,
                        fontSize: 11,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.missionInsertLandingLoiter,
                      style: TextStyle(
                        color: glass.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    numField(_loAlt, l10n.missionLandingLoiterAltLabel),
                    numField(_radius, l10n.missionLoiterRadiusLabel),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        _clockwise
                            ? l10n.missionLoiterClockwise
                            : l10n.missionTemplateCounterClockwise,
                        style:
                            TextStyle(color: glass.textPrimary, fontSize: 14),
                      ),
                      value: _clockwise,
                      onChanged: (v) => setState(() => _clockwise = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        l10n.missionFixedWingLandingHeadingToNext,
                        style:
                            TextStyle(color: glass.textPrimary, fontSize: 14),
                      ),
                      value: _headingToNext,
                      onChanged: (v) => setState(() => _headingToNext = v),
                    ),
                    numField(_xtrack, l10n.missionFixedWingLandingXtrackLabel),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        l10n.missionFixedWingLandingPreLoiterTitle,
                        style:
                            TextStyle(color: glass.textPrimary, fontSize: 14),
                      ),
                      subtitle: Text(
                        l10n.missionFixedWingLandingPreLoiterSubtitle,
                        style: TextStyle(
                          color: glass.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                      value: _preLoiter,
                      onChanged: (v) => setState(() => _preLoiter = v),
                    ),
                    if (_preLoiter) ...[
                      numField(
                        _dHold,
                        l10n.missionFixedWingLandingPreLoiterDistance,
                      ),
                      numField(
                        _preLoiterTurns,
                        l10n.missionFixedWingLandingPreLoiterTurns,
                      ),
                      numField(
                        _preLoiterAlt,
                        l10n.missionFixedWingLandingPreLoiterAltOptional,
                      ),
                    ],
                    numField(_landAbort, l10n.missionLandAbortAltLabel),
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
