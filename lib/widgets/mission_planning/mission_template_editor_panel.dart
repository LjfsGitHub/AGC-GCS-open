import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'package:agc_flutter/l10n/app_localizations.dart';

import '../../config/app_theme.dart';
import '../../models/mission_shape_template.dart';
import '../../utils/mission_shape_template_generator.dart';
import '../frosted_glass.dart';
import '../../theme/agc_tokens.dart';

class MissionTemplateEditorPanel extends StatefulWidget {
  final LatLng? referenceCenter;
  final MissionTemplateReferencePoint referencePoint;
  final ValueChanged<MissionTemplateReferencePoint> onReferencePointChanged;
  final ValueChanged<MissionTemplatePreviewPayload> onPreviewChanged;
  final Future<void> Function(MissionTemplatePreviewPayload) onGeneratePressed;
  final VoidCallback onCancelPressed;

  const MissionTemplateEditorPanel({
    super.key,
    required this.referenceCenter,
    required this.referencePoint,
    required this.onReferencePointChanged,
    required this.onPreviewChanged,
    required this.onGeneratePressed,
    required this.onCancelPressed,
  });

  @override
  State<MissionTemplateEditorPanel> createState() =>
      _MissionTemplateEditorPanelState();
}

class _MissionTemplateEditorPanelState
    extends State<MissionTemplateEditorPanel> {
  MissionTemplateShape _shape = MissionTemplateShape.circle;
  MissionTemplateDirection _direction = MissionTemplateDirection.clockwise;

  final TextEditingController _altController =
      TextEditingController(text: '50.0');
  final TextEditingController _hSpeedController =
      TextEditingController(text: '5.0');
  final TextEditingController _vSpeedController =
      TextEditingController(text: '2.0');

  final TextEditingController _circleDiameterController =
      TextEditingController(text: '100.0');
  final TextEditingController _circleCountController =
      TextEditingController(text: '10');
  CircleStartPoint _circleStartPoint = CircleStartPoint.top;

  final TextEditingController _hexSideController =
      TextEditingController(text: '100.0');
  HexagonOrientation _hexOrientation = HexagonOrientation.flatTop;
  HexagonStartVertex _hexStartVertex = HexagonStartVertex.a;

  final TextEditingController _bowLengthController =
      TextEditingController(text: '100.0');
  final TextEditingController _bowWidthController =
      TextEditingController(text: '50.0');
  final TextEditingController _bowCountController =
      TextEditingController(text: '8');
  BowStartPoint _bowStartPoint = BowStartPoint.topLeft;

  final TextEditingController _starSideController =
      TextEditingController(text: '100.0');

  @override
  void initState() {
    super.initState();
    _emitPreview();
  }

  @override
  void didUpdateWidget(covariant MissionTemplateEditorPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.referenceCenter != widget.referenceCenter ||
        oldWidget.referencePoint != widget.referencePoint) {
      _emitPreview();
    }
  }

  @override
  void dispose() {
    _altController.dispose();
    _hSpeedController.dispose();
    _vSpeedController.dispose();
    _circleDiameterController.dispose();
    _circleCountController.dispose();
    _hexSideController.dispose();
    _bowLengthController.dispose();
    _bowWidthController.dispose();
    _bowCountController.dispose();
    _starSideController.dispose();
    super.dispose();
  }

  InputDecoration _outlineDecoration(String label, {String? suffix}) {
    return FrostedGlassTheme.of(context).fieldDecoration(
      context: context,
      labelText: label,
      suffixText: suffix,
    );
  }

  Widget _numField(TextEditingController c, String label, {String? suffix}) {
    final glass = FrostedGlassTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: TextStyle(color: glass.textPrimary, fontSize: 14),
        decoration: _outlineDecoration(label, suffix: suffix),
        onChanged: (_) => _emitPreview(),
      ),
    );
  }

  Widget _enumFormField<T>({
    required String label,
    required T value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    final glass = FrostedGlassTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DropdownButtonFormField<T>(
        key: ValueKey<T>(value),
        value: value,
        decoration: _outlineDecoration(label),
        dropdownColor: AppTheme.dropdownMenuBackground(context),
        style: TextStyle(color: glass.textPrimary, fontSize: 14),
        iconEnabledColor: glass.iconColor,
        items: items,
        onChanged: onChanged,
      ),
    );
  }

  Widget _clockwiseSwitch(AppLocalizations l10n, FrostedGlassTheme glass) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(
          l10n.missionTemplateClockwise,
          style: TextStyle(color: glass.textPrimary, fontSize: 14),
        ),
        value: _direction == MissionTemplateDirection.clockwise,
        onChanged: (v) {
          setState(() {
            _direction = v
                ? MissionTemplateDirection.clockwise
                : MissionTemplateDirection.counterClockwise;
          });
          _emitPreview();
        },
      ),
    );
  }

  Widget _buildSectionTitle(String title, FrostedGlassTheme glass) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        title,
        style: TextStyle(
          color: glass.textPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildShapeTabs(AppLocalizations l10n, FrostedGlassTheme glass) {
    final entries = <(MissionTemplateShape, String)>[
      (MissionTemplateShape.circle, l10n.missionTemplateShapeCircle),
      (MissionTemplateShape.hexagon, l10n.missionTemplateShapeHexagon),
      (MissionTemplateShape.bow, l10n.missionTemplateShapeBow),
      (MissionTemplateShape.star, l10n.missionTemplateShapeStar),
    ];
    final primary = Theme.of(context).colorScheme.primary;
    return Row(
      children: [
        for (final e in entries) ...[
          Expanded(
            child: GestureDetector(
              onTap: () {
                setState(() => _shape = e.$1);
                _emitPreview();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: _shape == e.$1
                      ? primary.withValues(alpha: 0.14)
                      : glass.controlBackground,
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                  border: Border.all(
                    color: _shape == e.$1
                        ? primary
                        : glass.panelBorder.withValues(alpha: 0.35),
                    width: 1,
                  ),
                ),
                child: Center(
                  child: Text(
                    e.$2,
                    style: TextStyle(
                      color: _shape == e.$1 ? primary : glass.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (e != entries.last) const SizedBox(width: 6),
        ],
      ],
    );
  }

  Widget _buildReferenceField(AppLocalizations l10n) {
    return _enumFormField<MissionTemplateReferencePoint>(
      label: l10n.missionTemplateReferencePoint,
      value: widget.referencePoint,
      items: [
        DropdownMenuItem(
          value: MissionTemplateReferencePoint.home,
          child: Text(l10n.missionTemplateReferenceHome),
        ),
        DropdownMenuItem(
          value: MissionTemplateReferencePoint.mapCenter,
          child: Text(l10n.missionTemplateReferenceMapCenter),
        ),
        DropdownMenuItem(
          value: MissionTemplateReferencePoint.selectedWaypoint,
          child: Text(l10n.missionTemplateReferenceSelectedWaypoint),
        ),
      ],
      onChanged: (v) {
        if (v == null) return;
        widget.onReferencePointChanged(v);
        _emitPreview();
      },
    );
  }

  List<Widget> _buildShapeParamWidgets(
      AppLocalizations l10n, FrostedGlassTheme glass) {
    String vertexLabel(HexagonStartVertex v) {
      final letter = switch (v) {
        HexagonStartVertex.a => 'A',
        HexagonStartVertex.b => 'B',
        HexagonStartVertex.c => 'C',
        HexagonStartVertex.d => 'D',
        HexagonStartVertex.e => 'E',
        HexagonStartVertex.f => 'F',
      };
      return '${l10n.missionTemplateStartPoint} $letter';
    }

    return switch (_shape) {
      MissionTemplateShape.circle => [
          _numField(_circleDiameterController, l10n.missionTemplateDiameter,
              suffix: 'm'),
          _numField(_circleCountController, l10n.missionTemplateWaypointCount),
          _clockwiseSwitch(l10n, glass),
          _enumFormField<CircleStartPoint>(
            label: l10n.missionTemplateStartPoint,
            value: _circleStartPoint,
            items: [
              DropdownMenuItem(
                  value: CircleStartPoint.top,
                  child: Text(l10n.missionTemplateTop)),
              DropdownMenuItem(
                  value: CircleStartPoint.right,
                  child: Text(l10n.missionTemplateRight)),
              DropdownMenuItem(
                  value: CircleStartPoint.bottom,
                  child: Text(l10n.missionTemplateBottom)),
              DropdownMenuItem(
                  value: CircleStartPoint.left,
                  child: Text(l10n.missionTemplateLeft)),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() => _circleStartPoint = v);
              _emitPreview();
            },
          ),
        ],
      MissionTemplateShape.hexagon => [
          _numField(_hexSideController, l10n.missionTemplateSideLength,
              suffix: 'm'),
          _enumFormField<HexagonOrientation>(
            label: l10n.missionTemplateType,
            value: _hexOrientation,
            items: [
              DropdownMenuItem(
                value: HexagonOrientation.flatTop,
                child: Text(l10n.missionTemplateHexFlatTop),
              ),
              DropdownMenuItem(
                value: HexagonOrientation.pointyTop,
                child: Text(l10n.missionTemplateHexPointyTop),
              ),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() => _hexOrientation = v);
              _emitPreview();
            },
          ),
          _enumFormField<HexagonStartVertex>(
            label: l10n.missionTemplateStartPoint,
            value: _hexStartVertex,
            items: [
              for (final v in HexagonStartVertex.values)
                DropdownMenuItem(value: v, child: Text(vertexLabel(v))),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() => _hexStartVertex = v);
              _emitPreview();
            },
          ),
          _clockwiseSwitch(l10n, glass),
        ],
      MissionTemplateShape.bow => [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                  child: _numField(
                      _bowLengthController, l10n.missionTemplateLength,
                      suffix: 'm')),
              const SizedBox(width: 8),
              Expanded(
                  child: _numField(
                      _bowWidthController, l10n.missionTemplateWidth,
                      suffix: 'm')),
            ],
          ),
          _numField(_bowCountController, l10n.missionTemplateWaypointCount),
          _enumFormField<BowStartPoint>(
            label: l10n.missionTemplateStartPoint,
            value: _bowStartPoint,
            items: [
              DropdownMenuItem(
                value: BowStartPoint.topLeft,
                child: Text(l10n.missionTemplateTopLeft),
              ),
              DropdownMenuItem(
                value: BowStartPoint.topRight,
                child: Text(l10n.missionTemplateTopRight),
              ),
              DropdownMenuItem(
                value: BowStartPoint.bottomLeft,
                child: Text(l10n.missionTemplateBottomLeft),
              ),
              DropdownMenuItem(
                value: BowStartPoint.bottomRight,
                child: Text(l10n.missionTemplateBottomRight),
              ),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() => _bowStartPoint = v);
              _emitPreview();
            },
          ),
        ],
      MissionTemplateShape.star => [
          _numField(_starSideController, l10n.missionTemplateSideLength,
              suffix: 'm'),
          _clockwiseSwitch(l10n, glass),
        ],
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final glass = FrostedGlassTheme.of(context);
    final cs = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final screen = MediaQuery.sizeOf(context);
    final panelWidth = (screen.width * 0.32).clamp(360.0, 460.0);
    final panelMaxHeight = (screen.height * 0.78).clamp(420.0, 760.0);

    return FrostedGlassPanel(
      radius: 14,
      showBorder: true,
      child: SizedBox(
        width: panelWidth,
        height: panelMaxHeight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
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
                    l10n.missionTemplateEditorTitle,
                    style: TextStyle(
                      color: glass.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.missionTemplateEditorSubtitle,
                    style: TextStyle(
                      color: glass.textSecondary,
                      fontSize: AgcType.bodySmall,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _buildSectionTitle(l10n.missionTemplateShapeType, glass),
                  const SizedBox(height: 6),
                  _buildShapeTabs(l10n, glass),
                  const SizedBox(height: 16),
                  _buildReferenceField(l10n),
                  const SizedBox(height: 8),
                  _buildSectionTitle(l10n.missionTemplateBasicSettings, glass),
                  _numField(
                      _altController, l10n.missionTemplateWaypointAltitude,
                      suffix: 'm'),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _numField(
                          _hSpeedController,
                          l10n.missionTemplateHorizontalSpeed,
                          suffix: 'm/s',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _numField(
                          _vSpeedController,
                          l10n.missionTemplateVerticalSpeed,
                          suffix: 'm/s',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _buildSectionTitle(l10n.missionTemplateShapeParams, glass),
                  ..._buildShapeParamWidgets(l10n, glass),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + bottomInset),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: widget.onCancelPressed,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: const StadiumBorder(),
                        side: BorderSide(color: cs.primary, width: 1.5),
                        foregroundColor: cs.primary,
                      ),
                      child: Text(l10n.cancel),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () async {
                        await _onGenerate();
                      },
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        backgroundColor: cs.primary,
                        foregroundColor: cs.onPrimary,
                        shape: const StadiumBorder(),
                      ),
                      child: Text(l10n.missionTemplateGenerateWaypoints),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  MissionTemplateBasicSettings _basicSettings() {
    return MissionTemplateBasicSettings(
      altitudeMeters: _toDouble(_altController.text, 50.0, min: 0.0),
      horizontalSpeedMs: _toDouble(_hSpeedController.text, 5.0, min: 0.1),
      verticalSpeedMs: _toDouble(_vSpeedController.text, 2.0, min: 0.1),
    );
  }

  void _emitPreview() {
    final payload = _buildPreviewPayload();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onPreviewChanged(payload);
    });
  }

  Future<void> _onGenerate() async {
    final payload = _buildPreviewPayload();
    await widget.onGeneratePressed(payload);
  }

  MissionTemplatePreviewPayload _buildPreviewPayload() {
    final center = widget.referenceCenter;
    final basic = _basicSettings();
    if (center == null) {
      return MissionTemplatePreviewPayload(
        points: const [],
        closed: false,
        basic: basic,
      );
    }

    try {
      final points = switch (_shape) {
        MissionTemplateShape.circle =>
          MissionShapeTemplateGenerator.generateCircle(
            center: center,
            config: MissionTemplateCircleConfig(
              diameterMeters:
                  _toDouble(_circleDiameterController.text, 100.0, min: 1.0),
              waypointCount: _toInt(_circleCountController.text, 10, min: 3),
              startPoint: _circleStartPoint,
            ),
            direction: _direction,
          ),
        MissionTemplateShape.hexagon =>
          MissionShapeTemplateGenerator.generateHexagon(
            center: center,
            config: MissionTemplateHexagonConfig(
              sideLengthMeters:
                  _toDouble(_hexSideController.text, 100.0, min: 1.0),
              orientation: _hexOrientation,
              startVertex: _hexStartVertex,
            ),
            direction: _direction,
          ),
        MissionTemplateShape.bow => MissionShapeTemplateGenerator.generateBow(
            center: center,
            config: MissionTemplateBowConfig(
              lengthMeters:
                  _toDouble(_bowLengthController.text, 100.0, min: 1.0),
              widthMeters: _toDouble(_bowWidthController.text, 50.0, min: 1.0),
              waypointCount: _toInt(_bowCountController.text, 8, min: 4),
              startPoint: _bowStartPoint,
            ),
          ),
        MissionTemplateShape.star => MissionShapeTemplateGenerator.generateStar(
            center: center,
            config: MissionTemplateStarConfig(
              sideLengthMeters:
                  _toDouble(_starSideController.text, 100.0, min: 1.0),
            ),
            direction: _direction,
          ),
      };
      final closed = _shape != MissionTemplateShape.bow;
      return MissionTemplatePreviewPayload(
          points: points, closed: closed, basic: basic);
    } catch (_) {
      return MissionTemplatePreviewPayload(
        points: const [],
        closed: false,
        basic: basic,
      );
    }
  }

  double _toDouble(String raw, double fallback, {double? min, double? max}) {
    final value = double.tryParse(raw.trim()) ?? fallback;
    if (min != null && value < min) return min;
    if (max != null && value > max) return max;
    return value;
  }

  int _toInt(String raw, int fallback, {int? min, int? max}) {
    final value = int.tryParse(raw.trim()) ?? fallback;
    if (min != null && value < min) return min;
    if (max != null && value > max) return max;
    return value;
  }
}

class MissionTemplatePreviewPayload {
  final List<LatLng> points;
  final bool closed;
  final MissionTemplateBasicSettings basic;

  const MissionTemplatePreviewPayload({
    required this.points,
    required this.closed,
    required this.basic,
  });
}
