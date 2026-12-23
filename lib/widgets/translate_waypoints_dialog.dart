import 'package:flutter/material.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../config/app_theme.dart';
import 'frosted_glass.dart';
import 'rotate_waypoints_dialog.dart';
import '../theme/agc_tokens.dart';

/// 平移方式（与竞品一致可扩展；当前仅「精准移动」）。
enum MissionTranslateMode {
  /// 参考点 + 真北方位角 + 相对距离 → 统一位移
  precise,

  /// 指定参考点目标经纬度 → 统一位移
  coordinate,
}

/// 「指定经纬度」时的输入格式：十进制度 / 度分秒（竞品一致）。
enum MissionTranslateCoordFormat {
  decimal,
  dms,
}

extension MissionTranslateModeExt on MissionTranslateMode {
  String label(AppLocalizations l10n) {
    switch (this) {
      case MissionTranslateMode.precise:
        return l10n.missionTranslateModePrecise;
      case MissionTranslateMode.coordinate:
        return l10n.missionTranslateModeCoordinate;
    }
  }
}

double? _parseDecimalDegrees(String text) => double.tryParse(text.trim());

/// 度分秒 → 十进制度；分、秒须为非负且 <60；度带符号。
double? _dmsToDecimal(double degSigned, double minVal, double secVal) {
  if (minVal < 0 || minVal >= 60 || secVal < 0 || secVal >= 60) {
    return null;
  }
  final sign = degSigned >= 0 ? 1.0 : -1.0;
  final mag = degSigned.abs() + minVal / 60.0 + secVal / 3600.0;
  return sign * mag;
}

void _decimalToDmsFields(double decimal, TextEditingController degC,
    TextEditingController minC, TextEditingController secC) {
  if (decimal.isNaN || decimal.isInfinite) {
    degC.clear();
    minC.clear();
    secC.clear();
    return;
  }
  final neg = decimal < 0;
  var abs = decimal.abs();
  final d = abs.floor();
  abs = (abs - d) * 60.0;
  final m = abs.floor();
  final s = (abs - m) * 60.0;
  final degOut = neg ? -d.toDouble() : d.toDouble();
  degC.text =
      degOut == degOut.roundToDouble() ? degOut.toInt().toString() : '$degOut';
  minC.text = m.toString();
  var sStr = s.toStringAsFixed(6);
  sStr = sStr.replaceAll(RegExp(r'0+$'), '');
  sStr = sStr.replaceAll(RegExp(r'\.$'), '');
  secC.text = sStr;
}

class TranslateWaypointsResult {
  const TranslateWaypointsResult({
    required this.reference,
    required this.mode,
    required this.bearingTrueNorthDegrees,
    required this.distanceMeters,
    this.targetLatitude,
    this.targetLongitude,
  });

  final RotationBaselineCandidate reference;
  final MissionTranslateMode mode;
  final double bearingTrueNorthDegrees;
  final double distanceMeters;
  final double? targetLatitude;
  final double? targetLongitude;
}

class TranslateWaypointsDialog extends StatefulWidget {
  const TranslateWaypointsDialog({
    super.key,
    required this.candidates,
    required this.l10n,
  });

  final List<RotationBaselineCandidate> candidates;
  final AppLocalizations l10n;

  @override
  State<TranslateWaypointsDialog> createState() =>
      _TranslateWaypointsDialogState();
}

class _TranslateWaypointsDialogState extends State<TranslateWaypointsDialog> {
  late String _refId;
  MissionTranslateMode _mode = MissionTranslateMode.precise;
  MissionTranslateCoordFormat _coordFormat =
      MissionTranslateCoordFormat.decimal;
  late final TextEditingController _angleController;
  late final TextEditingController _distanceController;
  late final TextEditingController _targetLongitudeController;
  late final TextEditingController _targetLatitudeController;
  late final TextEditingController _lonDegC;
  late final TextEditingController _lonMinC;
  late final TextEditingController _lonSecC;
  late final TextEditingController _latDegC;
  late final TextEditingController _latMinC;
  late final TextEditingController _latSecC;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final c = widget.candidates;
    _refId = c.first.id;
    _angleController = TextEditingController(text: '0');
    _distanceController = TextEditingController(text: '0');
    _targetLongitudeController = TextEditingController();
    _targetLatitudeController = TextEditingController();
    _lonDegC = TextEditingController();
    _lonMinC = TextEditingController();
    _lonSecC = TextEditingController();
    _latDegC = TextEditingController();
    _latMinC = TextEditingController();
    _latSecC = TextEditingController();
  }

  @override
  void dispose() {
    _angleController.dispose();
    _distanceController.dispose();
    _targetLongitudeController.dispose();
    _targetLatitudeController.dispose();
    _lonDegC.dispose();
    _lonMinC.dispose();
    _lonSecC.dispose();
    _latDegC.dispose();
    _latMinC.dispose();
    _latSecC.dispose();
    super.dispose();
  }

  static String _formatDd(double v) {
    final s = v.toStringAsFixed(8);
    return s.replaceFirst(RegExp(r'\.?0+$'), '');
  }

  double? _parseDmsTriplet(
    TextEditingController degC,
    TextEditingController minC,
    TextEditingController secC, {
    required bool isLongitude,
  }) {
    final d = double.tryParse(degC.text.trim());
    final m = double.tryParse(minC.text.trim());
    final s = double.tryParse(secC.text.trim());
    if (d == null || m == null || s == null) return null;
    final dec = _dmsToDecimal(d, m, s);
    if (dec == null) return null;
    if (isLongitude) {
      if (dec < -180 || dec > 180) return null;
    } else {
      if (dec < -90 || dec > 90) return null;
    }
    return dec;
  }

  void _toggleCoordFormat() {
    final l10n = widget.l10n;
    if (_coordFormat == MissionTranslateCoordFormat.decimal) {
      final lon = _parseDecimalDegrees(_targetLongitudeController.text) ?? 0.0;
      final lat = _parseDecimalDegrees(_targetLatitudeController.text) ?? 0.0;
      if (lon < -180 || lon > 180) {
        setState(() => _errorText = l10n.missionTranslateInvalidLon);
        return;
      }
      if (lat < -90 || lat > 90) {
        setState(() => _errorText = l10n.missionTranslateInvalidLat);
        return;
      }
      setState(() {
        _decimalToDmsFields(lon, _lonDegC, _lonMinC, _lonSecC);
        _decimalToDmsFields(lat, _latDegC, _latMinC, _latSecC);
        _coordFormat = MissionTranslateCoordFormat.dms;
        _errorText = null;
      });
    } else {
      final lon =
          _parseDmsTriplet(_lonDegC, _lonMinC, _lonSecC, isLongitude: true);
      final lat =
          _parseDmsTriplet(_latDegC, _latMinC, _latSecC, isLongitude: false);
      if (lon == null || lat == null) {
        setState(() => _errorText = l10n.missionTranslateInvalidDms);
        return;
      }
      setState(() {
        _targetLongitudeController.text = _formatDd(lon);
        _targetLatitudeController.text = _formatDd(lat);
        _coordFormat = MissionTranslateCoordFormat.decimal;
        _errorText = null;
      });
    }
  }

  Widget _buildDmsRow({
    required FrostedGlassTheme glass,
    required TextEditingController deg,
    required TextEditingController min,
    required TextEditingController sec,
  }) {
    InputDecoration deco(String suffix) => InputDecoration(
          isDense: true,
          filled: true,
          fillColor: glass.buttonBackground.withValues(alpha: 0.5),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            borderSide: BorderSide(color: glass.panelBorder),
          ),
          suffixText: suffix,
          suffixStyle: TextStyle(color: glass.textSecondary, fontSize: 11),
        );
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: deg,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
            style: TextStyle(color: glass.textPrimary, fontSize: 13),
            decoration: deco('°'),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: TextField(
            controller: min,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: false,
            ),
            style: TextStyle(color: glass.textPrimary, fontSize: 13),
            decoration: deco('\u2032'),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: TextField(
            controller: sec,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: false,
            ),
            style: TextStyle(color: glass.textPrimary, fontSize: 13),
            decoration: deco('\u2033'),
          ),
        ),
      ],
    );
  }

  RotationBaselineCandidate _refById(String id) =>
      widget.candidates.firstWhere((e) => e.id == id);

  void _submit() {
    final l10n = widget.l10n;
    double angle = 0;
    double dist = 0;
    double? targetLat;
    double? targetLon;
    if (_mode == MissionTranslateMode.precise) {
      final parsedAngle = double.tryParse(_angleController.text.trim());
      final parsedDist = double.tryParse(_distanceController.text.trim());
      if (parsedAngle == null) {
        setState(() => _errorText = l10n.missionTranslateInvalidAngle);
        return;
      }
      if (parsedDist == null || parsedDist <= 0) {
        setState(() => _errorText = l10n.missionTranslateInvalidDistance);
        return;
      }
      angle = parsedAngle;
      dist = parsedDist;
    } else {
      late final double parsedLon;
      late final double parsedLat;
      if (_coordFormat == MissionTranslateCoordFormat.decimal) {
        final pl = _parseDecimalDegrees(_targetLongitudeController.text);
        final p2 = _parseDecimalDegrees(_targetLatitudeController.text);
        if (pl == null) {
          setState(() => _errorText = l10n.missionTranslateInvalidLon);
          return;
        }
        if (p2 == null) {
          setState(() => _errorText = l10n.missionTranslateInvalidLat);
          return;
        }
        parsedLon = pl;
        parsedLat = p2;
      } else {
        final pl =
            _parseDmsTriplet(_lonDegC, _lonMinC, _lonSecC, isLongitude: true);
        final p2 =
            _parseDmsTriplet(_latDegC, _latMinC, _latSecC, isLongitude: false);
        if (pl == null || p2 == null) {
          setState(() => _errorText = l10n.missionTranslateInvalidDms);
          return;
        }
        parsedLon = pl;
        parsedLat = p2;
      }
      if (parsedLon < -180 || parsedLon > 180) {
        setState(() => _errorText = l10n.missionTranslateInvalidLon);
        return;
      }
      if (parsedLat < -90 || parsedLat > 90) {
        setState(() => _errorText = l10n.missionTranslateInvalidLat);
        return;
      }
      targetLon = parsedLon;
      targetLat = parsedLat;
    }
    setState(() => _errorText = null);
    Navigator.of(context).pop(TranslateWaypointsResult(
      reference: _refById(_refId),
      mode: _mode,
      bearingTrueNorthDegrees: angle,
      distanceMeters: dist,
      targetLatitude: targetLat,
      targetLongitude: targetLon,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    final l10n = widget.l10n;
    final refItems = widget.candidates
        .map(
          (e) => DropdownMenuItem<String>(
            value: e.id,
            child: Text(e.label, overflow: TextOverflow.ellipsis),
          ),
        )
        .toList();

    return SafeArea(
      child: FrostedGlassPanel(
        radius: AgcRadius.md,
        showBorder: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440, maxHeight: 600),
          child: SingleChildScrollView(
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
                        l10n.missionTranslateTitle,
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
                    Text(
                      l10n.missionTranslateReferenceLabel,
                      style:
                          TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
                    ),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      value: _refId,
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
                      style: TextStyle(color: glass.textPrimary, fontSize: 14),
                      items: refItems,
                      onChanged: (v) {
                        if (v != null) setState(() => _refId = v);
                      },
                    ),
                    const SizedBox(height: 14),
                    Text(
                      l10n.missionTranslateModeLabel,
                      style:
                          TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
                    ),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<MissionTranslateMode>(
                      value: _mode,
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
                      style: TextStyle(color: glass.textPrimary, fontSize: 14),
                      items: MissionTranslateMode.values
                          .map(
                            (mode) => DropdownMenuItem(
                              value: mode,
                              child: Text(mode.label(l10n)),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _mode = v);
                      },
                    ),
                    const SizedBox(height: 14),
                    if (_mode == MissionTranslateMode.precise) ...[
                      Text(
                        l10n.missionTranslateAngleLabel,
                        style:
                            TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _angleController,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true, signed: true),
                        style: TextStyle(color: glass.textPrimary),
                        decoration: InputDecoration(
                          isDense: true,
                          filled: true,
                          fillColor:
                              glass.buttonBackground.withValues(alpha: 0.5),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AgcRadius.sm),
                            borderSide: BorderSide(color: glass.panelBorder),
                          ),
                          suffixText: '°',
                          suffixStyle: TextStyle(
                              color: glass.textSecondary, fontSize: AgcType.bodySmall),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        l10n.missionTranslateDistanceLabel,
                        style:
                            TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _distanceController,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true, signed: false),
                        style: TextStyle(color: glass.textPrimary),
                        decoration: InputDecoration(
                          isDense: true,
                          filled: true,
                          fillColor:
                              glass.buttonBackground.withValues(alpha: 0.5),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AgcRadius.sm),
                            borderSide: BorderSide(color: glass.panelBorder),
                          ),
                          suffixText: 'm',
                          suffixStyle: TextStyle(
                              color: glass.textSecondary, fontSize: AgcType.bodySmall),
                        ),
                      ),
                    ] else ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Text(
                              l10n.longitude,
                              style: TextStyle(
                                color: glass.textSecondary,
                                fontSize: AgcType.bodySmall,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip:
                                l10n.missionTranslateCoordFormatToggleTooltip,
                            icon: Icon(
                              Icons.swap_horiz,
                              color: glass.iconColor,
                              size: 20,
                            ),
                            onPressed: _toggleCoordFormat,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (_coordFormat == MissionTranslateCoordFormat.decimal)
                        TextField(
                          controller: _targetLongitudeController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: true,
                          ),
                          style: TextStyle(color: glass.textPrimary),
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
                        )
                      else
                        _buildDmsRow(
                          glass: glass,
                          deg: _lonDegC,
                          min: _lonMinC,
                          sec: _lonSecC,
                        ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Text(
                              l10n.latitude,
                              style: TextStyle(
                                color: glass.textSecondary,
                                fontSize: AgcType.bodySmall,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip:
                                l10n.missionTranslateCoordFormatToggleTooltip,
                            icon: Icon(
                              Icons.swap_horiz,
                              color: glass.iconColor,
                              size: 20,
                            ),
                            onPressed: _toggleCoordFormat,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (_coordFormat == MissionTranslateCoordFormat.decimal)
                        TextField(
                          controller: _targetLatitudeController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: true,
                          ),
                          style: TextStyle(color: glass.textPrimary),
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
                        )
                      else
                        _buildDmsRow(
                          glass: glass,
                          deg: _latDegC,
                          min: _latMinC,
                          sec: _latSecC,
                        ),
                    ],
                    const SizedBox(height: 8),
                    Text(
                      l10n.missionTranslateHint,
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
                    FilledButton.icon(
                      onPressed: _submit,
                      icon: const Icon(Icons.open_with, size: 18),
                      label: Text(l10n.missionTranslateAction),
                    ),
                  ],
                ),
              ),
            ],
          )),
        ),
      ),
    );
  }
}
