import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../providers/telemetry_provider.dart';
import '../utils/custom_alert.dart';
import '../utils/vehicle_type_detector.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../widgets/agc/agc.dart';
import '../widgets/flight_mode_dialog.dart';
import '../theme/agc_tokens.dart';

/// 更多数据界面
class MoreDataScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final void Function(double latitude, double longitude)? onLocate;

  const MoreDataScreen({
    super.key,
    this.onBack,
    this.onLocate,
  });

  @override
  State<MoreDataScreen> createState() => _MoreDataScreenState();
}

class _MoreDataFieldSpec {
  final String label;
  final String value;
  final bool showCopy;
  final VoidCallback? onCopy;

  const _MoreDataFieldSpec({
    required this.label,
    required this.value,
    this.showCopy = false,
    this.onCopy,
  });
}

enum _MoreDataSectionId {
  position,
  gps,
  speed,
  attitude,
  battery,
  link,
  flight,
  system,
  missionNav,
  sensors,
}

class _MoreDataScreenState extends State<MoreDataScreen> {
  final Map<_MoreDataSectionId, bool> _sectionExpanded = {};

  bool _useManualCoordinates = false;
  late final TextEditingController _manualLongitudeController;
  late final TextEditingController _manualLatitudeController;
  late final FocusNode _manualLongitudeFocusNode;
  late final FocusNode _manualLatitudeFocusNode;

  double _lastTelemetryLatitude = 0.0;
  double _lastTelemetryLongitude = 0.0;

  static const double _positionThreshold = 0.000001;
  static const double _metricThreshold = 0.1;
  static const double _angleRadThreshold = 0.01;

  @override
  void initState() {
    super.initState();
    for (final id in _MoreDataSectionId.values) {
      _sectionExpanded[id] = true;
    }
    _manualLongitudeController = TextEditingController();
    _manualLatitudeController = TextEditingController();
    _manualLongitudeFocusNode = FocusNode();
    _manualLatitudeFocusNode = FocusNode();
  }

  @override
  void dispose() {
    _manualLongitudeController.dispose();
    _manualLatitudeController.dispose();
    _manualLongitudeFocusNode.dispose();
    _manualLatitudeFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return RepaintBoundary(
      child: SizedBox(
        width: 300,
        child: AgcFlatPanel(
          radius: AgcRadius.md,
          child: Column(
            children: [
              _buildHeader(context, glass),
              Expanded(child: _buildContent(context)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    return Selector<TelemetryProvider, _MoreDataViewState>(
      selector: (context, provider) =>
          _MoreDataViewState.fromProvider(provider),
      shouldRebuild: (previous, next) => previous.shouldRebuildFrom(next),
      builder: (context, state, child) {
        _lastTelemetryLatitude = state.latitude;
        _lastTelemetryLongitude = state.longitude;
        final l10n = AppLocalizations.of(context)!;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildPositionSection(context, state, l10n),
              _buildSection(
                context,
                _MoreDataSectionId.gps,
                l10n.gpsStatus,
                _buildGpsFields(context, state, l10n),
              ),
              _buildSection(
                context,
                _MoreDataSectionId.speed,
                l10n.moreDataSpeedMotion,
                _buildSpeedFields(context, state, l10n),
              ),
              _buildSection(
                context,
                _MoreDataSectionId.attitude,
                l10n.moreDataAttitude,
                _buildAttitudeFields(context, state, l10n),
              ),
              _buildSection(
                context,
                _MoreDataSectionId.battery,
                l10n.moreDataBatteryPower,
                _buildBatteryFields(context, state, l10n),
              ),
              _buildSection(
                context,
                _MoreDataSectionId.link,
                l10n.moreDataLinkRc,
                _buildLinkFields(context, state, l10n),
              ),
              _buildSection(
                context,
                _MoreDataSectionId.flight,
                l10n.flightStatus,
                _buildFlightFields(context, state, l10n),
              ),
              _buildSection(
                context,
                _MoreDataSectionId.system,
                l10n.moreDataSystemInfo,
                _buildSystemFields(context, state, l10n),
              ),
              _buildSection(
                context,
                _MoreDataSectionId.missionNav,
                l10n.moreDataMissionNav,
                _buildMissionNavFields(context, state, l10n),
              ),
              _buildSection(
                context,
                _MoreDataSectionId.sensors,
                l10n.moreDataSensors,
                _buildSensorFields(context, state, l10n),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPositionSection(
    BuildContext context,
    _MoreDataViewState state,
    AppLocalizations l10n,
  ) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return _buildCollapsibleSection(
      sectionId: _MoreDataSectionId.position,
      title: l10n.positionInformation,
      isFirst: true,
      children: [
        _buildFieldRows(
          context,
          [
            _MoreDataFieldSpec(
              label: l10n.longitude,
              value: '${state.longitude.toStringAsFixed(6)}°',
              showCopy: true,
              onCopy: () => _copyCoordinate(
                context,
                state.longitude.toStringAsFixed(6),
                l10n.longitudeCopiedToClipboard,
              ),
            ),
            _MoreDataFieldSpec(
              label: l10n.latitude,
              value: '${state.latitude.toStringAsFixed(6)}°',
              showCopy: true,
              onCopy: () => _copyCoordinate(
                context,
                state.latitude.toStringAsFixed(6),
                l10n.latitudeCopiedToClipboard,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => _onLocatePressed(context, state),
            icon: Icon(Icons.my_location, color: glass.onSurface, size: 18),
            label: Text(l10n.locate, style: TextStyle(color: glass.onSurface)),
            style: ElevatedButton.styleFrom(
              backgroundColor: glass.surfaceContainerHighest,
              foregroundColor: glass.onSurface,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.useManualCoordinates,
                style: TextStyle(color: glass.onSurface, fontSize: 14),
              ),
            ),
            Switch(
              value: _useManualCoordinates,
              onChanged: (value) {
                setState(() {
                  _useManualCoordinates = value;
                  if (value) {
                    _manualLongitudeController.text =
                        _lastTelemetryLongitude.toStringAsFixed(6);
                    _manualLatitudeController.text =
                        _lastTelemetryLatitude.toStringAsFixed(6);
                  } else {
                    _manualLongitudeFocusNode.unfocus();
                    _manualLatitudeFocusNode.unfocus();
                  }
                });
              },
              activeColor: const Color(0xFFFF9800),
            ),
          ],
        ),
        if (_useManualCoordinates) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _buildCoordinateInputField(
                  context,
                  label: l10n.longitude,
                  controller: _manualLongitudeController,
                  focusNode: _manualLongitudeFocusNode,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildCoordinateInputField(
                  context,
                  label: l10n.latitude,
                  controller: _manualLatitudeController,
                  focusNode: _manualLatitudeFocusNode,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        _buildFieldRows(
          context,
          [
            _MoreDataFieldSpec(
              label: l10n.altitude,
              value: _formatMeters(state.altitudeM),
            ),
            _MoreDataFieldSpec(
              label: l10n.relativeAltitude,
              value: _formatMeters(state.relativeAltitudeM),
            ),
            _MoreDataFieldSpec(
              label: l10n.moreDataCourseOverGround,
              value: _formatCourseDeg(state.courseOverGround),
            ),
            _MoreDataFieldSpec(
              label: l10n.moreDataLocalX,
              value: _formatMeters(state.localX),
            ),
            _MoreDataFieldSpec(
              label: l10n.moreDataLocalY,
              value: _formatMeters(state.localY),
            ),
            _MoreDataFieldSpec(
              label: l10n.moreDataLocalZ,
              value: _formatMeters(state.localZ),
            ),
          ],
        ),
      ],
    );
  }

  List<_MoreDataFieldSpec> _buildGpsFields(
    BuildContext context,
    _MoreDataViewState state,
    AppLocalizations l10n,
  ) {
    return [
      _MoreDataFieldSpec(
        label: l10n.fixType,
        value: _getGpsFixTypeText(context, state.gpsFixType),
      ),
      _MoreDataFieldSpec(
        label: l10n.satelliteCount,
        value: '${state.satellitesVisible}${l10n.satellitesUnit}',
      ),
      _MoreDataFieldSpec(
        label: l10n.horizontalAccuracy,
        value: _formatMeters(state.gpsEph),
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataVerticalAccuracy,
        value: _formatMeters(state.gpsEpv),
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataGps2Fix,
        value: state.gps2FixType > 0
            ? _getGpsFixTypeText(context, state.gps2FixType)
            : l10n.moreDataNotAvailable,
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataGps2Satellites,
        value: state.gps2Satellites > 0
            ? '${state.gps2Satellites}${l10n.satellitesUnit}'
            : l10n.moreDataNotAvailable,
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataRtkGps1,
        value: _formatRtkSummary(
          l10n,
          state.rtkGps1Nsats,
          state.rtkGps1Health,
          state.rtkGps1AccuracyMm,
        ),
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataRtkGps2,
        value: _formatRtkSummary(
          l10n,
          state.rtkGps2Nsats,
          state.rtkGps2Health,
          state.rtkGps2AccuracyMm,
        ),
      ),
    ];
  }

  List<_MoreDataFieldSpec> _buildSpeedFields(
    BuildContext context,
    _MoreDataViewState state,
    AppLocalizations l10n,
  ) {
    final fields = <_MoreDataFieldSpec>[
      _MoreDataFieldSpec(
        label: l10n.groundSpeed,
        value:
            '${state.speedKmh.toStringAsFixed(1)} km/h (${state.groundSpeed.toStringAsFixed(1)} m/s)',
      ),
    ];
    if (state.vehicleType == VehicleType.plane && state.airSpeed > 0) {
      fields.add(
        _MoreDataFieldSpec(
          label: l10n.moreDataAirSpeed,
          value:
              '${state.airSpeedKmh.toStringAsFixed(1)} km/h (${state.airSpeed.toStringAsFixed(1)} m/s)',
        ),
      );
    }
    fields.addAll([
      _MoreDataFieldSpec(
        label: l10n.moreDataVx,
        value: _formatSpeedMs(state.vx),
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataVy,
        value: _formatSpeedMs(state.vy),
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataVz,
        value: _formatSpeedMs(state.vz),
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataLocalVx,
        value: _formatSpeedMs(state.localVx),
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataLocalVy,
        value: _formatSpeedMs(state.localVy),
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataLocalVz,
        value: _formatSpeedMs(state.localVz),
      ),
    ]);
    return fields;
  }

  List<_MoreDataFieldSpec> _buildAttitudeFields(
    BuildContext context,
    _MoreDataViewState state,
    AppLocalizations l10n,
  ) {
    return [
      _MoreDataFieldSpec(
        label: l10n.roll,
        value: _formatRadAsDeg(state.roll),
      ),
      _MoreDataFieldSpec(
        label: l10n.pitch,
        value: _formatRadAsDeg(state.pitch),
      ),
      _MoreDataFieldSpec(
        label: l10n.yaw,
        value: _formatRadAsDeg(state.yaw),
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataRollSpeed,
        value: _formatRadPerSecAsDeg(state.rollSpeed),
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataPitchSpeed,
        value: _formatRadPerSecAsDeg(state.pitchSpeed),
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataYawSpeed,
        value: _formatRadPerSecAsDeg(state.yawSpeed),
      ),
    ];
  }

  List<_MoreDataFieldSpec> _buildBatteryFields(
    BuildContext context,
    _MoreDataViewState state,
    AppLocalizations l10n,
  ) {
    return [
      _MoreDataFieldSpec(
        label: l10n.voltage,
        value: '${state.voltage.toStringAsFixed(2)} V',
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataCurrent,
        value: '${state.current.toStringAsFixed(2)} A',
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataBatteryRemaining,
        value: '${state.batteryRemaining}%',
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataCpuLoad,
        value: '${state.load}%',
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataVcc,
        value: _formatMilliVolts(state.vcc),
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataServoVoltage,
        value: _formatMilliVolts(state.vservo),
      ),
    ];
  }

  List<_MoreDataFieldSpec> _buildLinkFields(
    BuildContext context,
    _MoreDataViewState state,
    AppLocalizations l10n,
  ) {
    final fields = <_MoreDataFieldSpec>[
      _MoreDataFieldSpec(label: 'RSSI', value: '${state.rssi}'),
      _MoreDataFieldSpec(label: 'LQ', value: '${state.lq}%'),
      _MoreDataFieldSpec(
        label: l10n.moreDataLinkQualityGcs,
        value: '${state.linkQualityGcs}%',
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataRcChannels,
        value: '${state.rcChannelCount}',
      ),
    ];
    if (state.isCrsfProtocol) {
      fields.addAll([
        _MoreDataFieldSpec(
          label: l10n.moreDataCrsfUplinkRssi,
          value: _formatDbm(state.crsfUplinkRssi1Dbm),
        ),
        _MoreDataFieldSpec(
          label: l10n.moreDataCrsfDownlinkRssi,
          value: _formatDbm(state.crsfDownlinkRssiDbm),
        ),
        _MoreDataFieldSpec(
          label: l10n.moreDataCrsfUplinkSnr,
          value: _formatDb(state.crsfUplinkSnrDb),
        ),
        _MoreDataFieldSpec(
          label: l10n.moreDataCrsfDownlinkSnr,
          value: _formatDb(state.crsfDownlinkSnrDb),
        ),
        _MoreDataFieldSpec(
          label: l10n.moreDataCrsfRfMode,
          value: _formatOptionalInt(state.crsfRfMode, l10n),
        ),
        _MoreDataFieldSpec(
          label: l10n.moreDataCrsfTxPower,
          value: _formatOptionalInt(state.crsfTxPower, l10n),
        ),
      ]);
    }
    return fields;
  }

  List<_MoreDataFieldSpec> _buildFlightFields(
    BuildContext context,
    _MoreDataViewState state,
    AppLocalizations l10n,
  ) {
    return [
      _MoreDataFieldSpec(
        label: l10n.flightMode,
        value: FlightModeItem.getDisplayLabelForModeName(
          state.flightMode,
          context,
          mavType: state.mavType,
        ),
      ),
      _MoreDataFieldSpec(
        label: l10n.armedStatus,
        value: state.isArmed ? l10n.armed : l10n.disarmed,
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataPrearm,
        value: state.prearmOk ? l10n.moreDataPrearmOk : l10n.moreDataPrearmFail,
      ),
      _MoreDataFieldSpec(
        label: l10n.connectionStatus,
        value: state.isConnected ? l10n.connected : l10n.notConnected,
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataCustomMode,
        value: '0x${state.customMode.toRadixString(16).toUpperCase()}',
      ),
    ];
  }

  List<_MoreDataFieldSpec> _buildSystemFields(
    BuildContext context,
    _MoreDataViewState state,
    AppLocalizations l10n,
  ) {
    return [
      _MoreDataFieldSpec(
        label: l10n.moreDataSystemId,
        value: '${state.systemId}',
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataComponentId,
        value: '${state.componentId}',
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataMavType,
        value: '${state.mavType}',
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataAutopilot,
        value: '${state.autopilotType}',
      ),
      _MoreDataFieldSpec(
        label: l10n.firmware,
        value: state.firmwareDisplay ?? l10n.moreDataNotAvailable,
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataFcModel,
        value: state.flightControllerName ?? l10n.moreDataNotAvailable,
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataBootTime,
        value: _formatBootDuration(context, state.systemTimeBootMs),
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataLastUpdate,
        value: _formatLastUpdate(context, state.lastUpdate),
      ),
    ];
  }

  List<_MoreDataFieldSpec> _buildMissionNavFields(
    BuildContext context,
    _MoreDataViewState state,
    AppLocalizations l10n,
  ) {
    return [
      _MoreDataFieldSpec(
        label: l10n.moreDataMissionCount,
        value: '${state.missionCount}',
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataMissionCurrent,
        value: state.missionCurrent >= 0
            ? '${state.missionCurrent}'
            : l10n.moreDataNotAvailable,
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataNavWpDist,
        value: _formatMeters(state.navWpDist),
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataNavAltError,
        value: _formatMeters(state.navAltError),
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataNavAspdError,
        value: _formatSpeedMs(state.navAspdError),
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataNavXtrackError,
        value: _formatMeters(state.navXtrackError),
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataNavBearing,
        value: _formatDeg(state.navBearing),
      ),
    ];
  }

  List<_MoreDataFieldSpec> _buildSensorFields(
    BuildContext context,
    _MoreDataViewState state,
    AppLocalizations l10n,
  ) {
    return [
      _MoreDataFieldSpec(
        label: l10n.moreDataImuAccel,
        value:
            '${state.imuXacc.toStringAsFixed(2)}, ${state.imuYacc.toStringAsFixed(2)}, ${state.imuZacc.toStringAsFixed(2)} m/s²',
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataImuGyro,
        value:
            '${_formatRadPerSecAsDegValue(state.imuXgyro)}, ${_formatRadPerSecAsDegValue(state.imuYgyro)}, ${_formatRadPerSecAsDegValue(state.imuZgyro)}',
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataImuMag,
        value:
            '${state.imuXmag.toStringAsFixed(2)}, ${state.imuYmag.toStringAsFixed(2)}, ${state.imuZmag.toStringAsFixed(2)} G',
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataDistanceSensor,
        value: state.distanceSensorDistance > 0
            ? _formatMeters(state.distanceSensorDistance)
            : l10n.moreDataNotAvailable,
      ),
      _MoreDataFieldSpec(
        label: l10n.moreDataDistanceSensorType,
        value: state.distanceSensorType > 0
            ? '${state.distanceSensorType}'
            : l10n.moreDataNotAvailable,
      ),
    ];
  }

  Widget _buildSection(
    BuildContext context,
    _MoreDataSectionId sectionId,
    String title,
    List<_MoreDataFieldSpec> fields,
  ) {
    return _buildCollapsibleSection(
      sectionId: sectionId,
      title: title,
      children: [_buildFieldRows(context, fields)],
    );
  }

  Widget _buildCollapsibleSection({
    required _MoreDataSectionId sectionId,
    required String title,
    required List<Widget> children,
    bool isFirst = false,
  }) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final isExpanded = _sectionExpanded[sectionId] ?? true;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(height: isFirst ? 0 : 12),
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              setState(() {
                _sectionExpanded[sectionId] = !isExpanded;
              });
            },
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(
                    isExpanded ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                    color: glass.onSurface,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        color: glass.onSurface,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (isExpanded) ...[
          const SizedBox(height: 8),
          ...children,
        ],
      ],
    );
  }

  Widget _buildFieldRows(
      BuildContext context, List<_MoreDataFieldSpec> fields) {
    final rows = <Widget>[];
    for (var i = 0; i < fields.length; i += 2) {
      final left = fields[i];
      final right = i + 1 < fields.length ? fields[i + 1] : null;
      rows.add(
        Padding(
          padding: EdgeInsets.only(top: rows.isEmpty ? 0 : 8),
          child: Row(
            children: [
              Expanded(
                child: _buildDataField(
                  context,
                  label: left.label,
                  value: left.value,
                  showCopy: left.showCopy,
                  onCopy: left.onCopy,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: right == null
                    ? const SizedBox.shrink()
                    : _buildDataField(
                        context,
                        label: right.label,
                        value: right.value,
                        showCopy: right.showCopy,
                        onCopy: right.onCopy,
                      ),
              ),
            ],
          ),
        ),
      );
    }
    return Column(children: rows);
  }

  void _copyCoordinate(
    BuildContext context,
    String text,
    String successMessage,
  ) {
    Clipboard.setData(ClipboardData(text: text));
    CustomAlert.showSuccess(
      context,
      successMessage,
      duration: const Duration(seconds: 1),
    );
  }

  Future<void> _onLocatePressed(
    BuildContext context,
    _MoreDataViewState state,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    double lat;
    double lon;

    if (_useManualCoordinates) {
      final parsed = _tryParseManualCoordinate(context);
      if (parsed == null) return;
      lat = parsed.$1;
      lon = parsed.$2;
    } else {
      lat = state.latitude;
      lon = state.longitude;
    }

    if (!_isValidCoordinate(lat, lon)) {
      CustomAlert.showWarning(
        context,
        _useManualCoordinates
            ? l10n.invalidCoordinates
            : l10n.noValidCoordinates,
        duration: const Duration(seconds: 2),
      );
      return;
    }
    if (widget.onLocate != null) {
      widget.onLocate!(lat, lon);
      CustomAlert.showInfo(
        context,
        l10n.locatedToAircraft,
        duration: const Duration(seconds: 1),
      );
      return;
    }
    await _openCoordinateInMap(context, lat, lon);
  }

  (double, double)? _tryParseManualCoordinate(BuildContext context) {
    final localizations = AppLocalizations.of(context)!;
    final latText = _manualLatitudeController.text.trim().replaceAll(',', '.');
    final lonText = _manualLongitudeController.text.trim().replaceAll(',', '.');

    final lat = double.tryParse(latText);
    final lon = double.tryParse(lonText);

    if (lat == null || lon == null) {
      CustomAlert.showWarning(
        context,
        localizations.invalidCoordinates,
        duration: const Duration(seconds: 2),
      );
      return null;
    }
    return (lat, lon);
  }

  bool _isValidCoordinate(double latitude, double longitude) {
    if (latitude.isNaN || longitude.isNaN) return false;
    if (latitude.abs() < 0.000001 && longitude.abs() < 0.000001) {
      return false;
    }
    if (latitude < -90 || latitude > 90) return false;
    if (longitude < -180 || longitude > 180) return false;
    return true;
  }

  Future<void> _openCoordinateInMap(
    BuildContext context,
    double latitude,
    double longitude,
  ) async {
    final localizations = AppLocalizations.of(context)!;
    final lat = latitude.toStringAsFixed(6);
    final lon = longitude.toStringAsFixed(6);

    final candidates = <Uri>[
      Uri.parse('geo:$lat,$lon?q=$lat,$lon'),
      Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lon'),
      Uri.parse(
        'https://www.openstreetmap.org/?mlat=$lat&mlon=$lon#map=18/$lat/$lon',
      ),
    ];

    for (final uri in candidates) {
      try {
        if (await canLaunchUrl(uri)) {
          final launched =
              await launchUrl(uri, mode: LaunchMode.externalApplication);
          if (launched) return;
        }
      } catch (_) {}
    }

    if (!context.mounted) return;
    CustomAlert.showError(
      context,
      localizations.openMapFailed,
      duration: const Duration(seconds: 2),
    );
  }

  Widget _buildHeader(BuildContext context, ColorScheme glass) {
    return Container(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back, color: glass.onSurface),
            onPressed: () {
              if (widget.onBack != null) {
                widget.onBack!();
              } else {
                Navigator.pop(context);
              }
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              AppLocalizations.of(context)!.moreData,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCoordinateInputField(
    BuildContext context, {
    required String label,
    required TextEditingController controller,
    required FocusNode focusNode,
  }) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: glass.outlineVariant, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: Color(0xFF999999), fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: controller,
            focusNode: focusNode,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
            textInputAction: label == AppLocalizations.of(context)!.longitude
                ? TextInputAction.next
                : TextInputAction.done,
            onSubmitted: (_) {
              if (label == AppLocalizations.of(context)!.longitude) {
                _manualLatitudeFocusNode.requestFocus();
              } else {
                focusNode.unfocus();
              }
            },
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[-0-9.,]')),
            ],
            style: TextStyle(color: glass.onSurface, fontSize: 14),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
              hintText: '0.000000',
              hintStyle: TextStyle(
                color: glass.onSurfaceVariant.withValues(alpha: 0.6),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDataField(
    BuildContext context, {
    required String label,
    required String value,
    bool showCopy = false,
    VoidCallback? onCopy,
  }) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: glass.outlineVariant, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: Color(0xFF999999), fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  value,
                  style: TextStyle(color: glass.onSurface, fontSize: 14),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (showCopy && onCopy != null)
                GestureDetector(
                  onTap: onCopy,
                  child: Icon(Icons.copy, size: 16, color: glass.onSurface),
                ),
            ],
          ),
        ],
      ),
    );
  }

  String _getGpsFixTypeText(BuildContext context, int fixType) {
    final localizations = AppLocalizations.of(context)!;
    switch (fixType) {
      case 0:
        return localizations.noGps;
      case 1:
        return localizations.gpsNotLocked;
      case 2:
        return localizations.lock2d;
      case 3:
        return localizations.lock3d;
      case 4:
        return localizations.dgps;
      case 5:
        return localizations.rtkFloat;
      case 6:
        return localizations.rtkFixed;
      default:
        return localizations.unknown;
    }
  }

  static String _formatMeters(double value) => '${value.toStringAsFixed(1)}m';

  static String _formatSpeedMs(double value) =>
      '${value.toStringAsFixed(1)} m/s';

  static String _formatDeg(double value) => '${value.toStringAsFixed(1)}°';

  static String _formatRadAsDeg(double rad) =>
      '${(rad * 180 / math.pi).toStringAsFixed(1)}°';

  static String _formatRadPerSecAsDeg(double radPerSec) =>
      '${_formatRadPerSecAsDegValue(radPerSec)}/s';

  static String _formatRadPerSecAsDegValue(double radPerSec) =>
      (radPerSec * 180 / math.pi).toStringAsFixed(1);

  static String _formatHeadingDeg(int headingCdeg) {
    final deg = headingCdeg / 100.0;
    final normalized = ((deg % 360) + 360) % 360;
    return '${normalized.round()}°';
  }

  static String _formatCourseDeg(double courseDeg) {
    if (!courseDeg.isFinite || courseDeg <= 0) return '--';
    final normalized = ((courseDeg % 360) + 360) % 360;
    return '${normalized.toStringAsFixed(0)}°';
  }

  static String _formatMilliVolts(int millivolts) {
    if (millivolts <= 0) return '--';
    return '${(millivolts / 1000.0).toStringAsFixed(1)} V';
  }

  static String _formatDbm(int? dbm) {
    if (dbm == null) return '--';
    return '$dbm dBm';
  }

  static String _formatDb(int? db) {
    if (db == null) return '--';
    return '$db dB';
  }

  static String _formatOptionalInt(int? value, AppLocalizations l10n) {
    if (value == null) return l10n.moreDataNotAvailable;
    return '$value';
  }

  static String _formatRtkSummary(
    AppLocalizations l10n,
    int? nsats,
    int? health,
    int? accuracyMm,
  ) {
    if (nsats == null && health == null && accuracyMm == null) {
      return l10n.moreDataNotAvailable;
    }
    final sat = nsats?.toString() ?? '--';
    final h = health?.toString() ?? '--';
    final acc = accuracyMm != null ? '${accuracyMm}mm' : '--';
    return '$sat / $h / $acc';
  }

  static String _formatBootDuration(BuildContext context, int bootMs) {
    final l10n = AppLocalizations.of(context)!;
    if (bootMs <= 0) return l10n.moreDataNotAvailable;
    final duration = Duration(milliseconds: bootMs);
    return l10n.moreDataBootDuration(
      duration.inHours,
      duration.inMinutes.remainder(60),
      duration.inSeconds.remainder(60),
    );
  }

  static String _formatLastUpdate(BuildContext context, DateTime lastUpdate) {
    final l10n = AppLocalizations.of(context)!;
    final diff = DateTime.now().difference(lastUpdate);
    if (diff.inMinutes >= 1) {
      return l10n.moreDataMinutesAgo(diff.inMinutes);
    }
    return l10n.moreDataSecondsAgo(diff.inSeconds);
  }
}

/// 输出界面状态数据（用于 Selector 优化性能）
class _MoreDataViewState {
  final double longitude;
  final double latitude;
  final double altitudeM;
  final double relativeAltitudeM;
  final int heading;
  final double courseOverGround;
  final double localX;
  final double localY;
  final double localZ;
  final int gpsFixType;
  final int satellitesVisible;
  final double gpsEph;
  final double gpsEpv;
  final int gps2FixType;
  final int gps2Satellites;
  final int? rtkGps1Nsats;
  final int? rtkGps1Health;
  final int? rtkGps1AccuracyMm;
  final int? rtkGps2Nsats;
  final int? rtkGps2Health;
  final int? rtkGps2AccuracyMm;
  final double groundSpeed;
  final double airSpeed;
  final double speedKmh;
  final double airSpeedKmh;
  final double vx;
  final double vy;
  final double vz;
  final double localVx;
  final double localVy;
  final double localVz;
  final double roll;
  final double pitch;
  final double yaw;
  final double rollSpeed;
  final double pitchSpeed;
  final double yawSpeed;
  final double voltage;
  final double current;
  final int batteryRemaining;
  final int load;
  final int vcc;
  final int vservo;
  final int rssi;
  final int lq;
  final int linkQualityGcs;
  final int rcChannelCount;
  final int? crsfUplinkRssi1Dbm;
  final int? crsfDownlinkRssiDbm;
  final int? crsfUplinkSnrDb;
  final int? crsfDownlinkSnrDb;
  final int? crsfRfMode;
  final int? crsfTxPower;
  final String flightMode;
  final bool isArmed;
  final bool prearmOk;
  final bool isConnected;
  final bool isCrsfProtocol;
  final int customMode;
  final int systemId;
  final int componentId;
  final int mavType;
  final int autopilotType;
  final String? firmwareDisplay;
  final String? flightControllerName;
  final int systemTimeBootMs;
  final DateTime lastUpdate;
  final int missionCount;
  final int missionCurrent;
  final double navWpDist;
  final double navAltError;
  final double navAspdError;
  final double navXtrackError;
  final double navBearing;
  final double imuXacc;
  final double imuYacc;
  final double imuZacc;
  final double imuXgyro;
  final double imuYgyro;
  final double imuZgyro;
  final double imuXmag;
  final double imuYmag;
  final double imuZmag;
  final double distanceSensorDistance;
  final int distanceSensorType;
  final VehicleType vehicleType;
  final int parametersCount;

  _MoreDataViewState({
    required this.longitude,
    required this.latitude,
    required this.altitudeM,
    required this.relativeAltitudeM,
    required this.heading,
    required this.courseOverGround,
    required this.localX,
    required this.localY,
    required this.localZ,
    required this.gpsFixType,
    required this.satellitesVisible,
    required this.gpsEph,
    required this.gpsEpv,
    required this.gps2FixType,
    required this.gps2Satellites,
    required this.rtkGps1Nsats,
    required this.rtkGps1Health,
    required this.rtkGps1AccuracyMm,
    required this.rtkGps2Nsats,
    required this.rtkGps2Health,
    required this.rtkGps2AccuracyMm,
    required this.groundSpeed,
    required this.airSpeed,
    required this.speedKmh,
    required this.airSpeedKmh,
    required this.vx,
    required this.vy,
    required this.vz,
    required this.localVx,
    required this.localVy,
    required this.localVz,
    required this.roll,
    required this.pitch,
    required this.yaw,
    required this.rollSpeed,
    required this.pitchSpeed,
    required this.yawSpeed,
    required this.voltage,
    required this.current,
    required this.batteryRemaining,
    required this.load,
    required this.vcc,
    required this.vservo,
    required this.rssi,
    required this.lq,
    required this.linkQualityGcs,
    required this.rcChannelCount,
    required this.crsfUplinkRssi1Dbm,
    required this.crsfDownlinkRssiDbm,
    required this.crsfUplinkSnrDb,
    required this.crsfDownlinkSnrDb,
    required this.crsfRfMode,
    required this.crsfTxPower,
    required this.flightMode,
    required this.isArmed,
    required this.prearmOk,
    required this.isConnected,
    required this.isCrsfProtocol,
    required this.customMode,
    required this.systemId,
    required this.componentId,
    required this.mavType,
    required this.autopilotType,
    required this.firmwareDisplay,
    required this.flightControllerName,
    required this.systemTimeBootMs,
    required this.lastUpdate,
    required this.missionCount,
    required this.missionCurrent,
    required this.navWpDist,
    required this.navAltError,
    required this.navAspdError,
    required this.navXtrackError,
    required this.navBearing,
    required this.imuXacc,
    required this.imuYacc,
    required this.imuZacc,
    required this.imuXgyro,
    required this.imuYgyro,
    required this.imuZgyro,
    required this.imuXmag,
    required this.imuYmag,
    required this.imuZmag,
    required this.distanceSensorDistance,
    required this.distanceSensorType,
    required this.vehicleType,
    required this.parametersCount,
  });

  factory _MoreDataViewState.fromProvider(TelemetryProvider provider) {
    final t = provider.telemetryData;
    final vehicleType = VehicleTypeDetector.detectVehicleType(
      provider.parameters,
      t.mavType,
      firmwareVersion: t.firmwareVersion,
      firmwareName: t.firmwareName,
    );
    return _MoreDataViewState(
      longitude: t.longitude,
      latitude: t.latitude,
      altitudeM: t.altitudeM,
      relativeAltitudeM: t.relativeAltitudeM,
      heading: t.heading,
      courseOverGround: t.courseOverGround,
      localX: t.localX,
      localY: t.localY,
      localZ: t.localZ,
      gpsFixType: t.gpsFixType,
      satellitesVisible: t.satellitesVisible,
      gpsEph: t.gpsEph,
      gpsEpv: t.gpsEpv,
      gps2FixType: t.gps2FixType,
      gps2Satellites: t.gps2Satellites,
      rtkGps1Nsats: t.rtkGps1Nsats,
      rtkGps1Health: t.rtkGps1Health,
      rtkGps1AccuracyMm: t.rtkGps1AccuracyMm,
      rtkGps2Nsats: t.rtkGps2Nsats,
      rtkGps2Health: t.rtkGps2Health,
      rtkGps2AccuracyMm: t.rtkGps2AccuracyMm,
      groundSpeed: t.groundSpeed,
      airSpeed: t.airSpeed,
      speedKmh: t.speedKmh,
      airSpeedKmh: t.airSpeedKmh,
      vx: t.vx,
      vy: t.vy,
      vz: t.vz,
      localVx: t.localVx,
      localVy: t.localVy,
      localVz: t.localVz,
      roll: t.roll,
      pitch: t.pitch,
      yaw: t.yaw,
      rollSpeed: t.rollSpeed,
      pitchSpeed: t.pitchSpeed,
      yawSpeed: t.yawSpeed,
      voltage: t.voltage,
      current: t.current,
      batteryRemaining: t.batteryRemaining,
      load: t.load,
      vcc: t.vcc,
      vservo: t.vservo,
      rssi: t.rssi,
      lq: t.lq,
      linkQualityGcs: t.linkQualityGcs,
      rcChannelCount: t.rcChannelCount,
      crsfUplinkRssi1Dbm: t.crsfUplinkRssi1Dbm,
      crsfDownlinkRssiDbm: t.crsfDownlinkRssiDbm,
      crsfUplinkSnrDb: t.crsfUplinkSnrDb,
      crsfDownlinkSnrDb: t.crsfDownlinkSnrDb,
      crsfRfMode: t.crsfRfMode,
      crsfTxPower: t.crsfTxPower,
      flightMode: t.flightMode,
      isArmed: provider.isArmedForDisplay,
      prearmOk: t.prearmOk,
      isConnected: provider.isConnected,
      isCrsfProtocol: provider.isCrsfProtocol,
      customMode: t.customMode,
      systemId: t.systemId,
      componentId: t.componentId,
      mavType: t.mavType,
      autopilotType: t.autopilotType,
      firmwareDisplay: t.firmwareDisplay,
      flightControllerName: t.flightControllerName,
      systemTimeBootMs: t.systemTimeBootMs,
      lastUpdate: t.lastUpdate,
      missionCount: t.missionCount,
      missionCurrent: t.missionCurrent,
      navWpDist: t.navWpDist,
      navAltError: t.navAltError,
      navAspdError: t.navAspdError,
      navXtrackError: t.navXtrackError,
      navBearing: t.navBearing,
      imuXacc: t.imuXacc,
      imuYacc: t.imuYacc,
      imuZacc: t.imuZacc,
      imuXgyro: t.imuXgyro,
      imuYgyro: t.imuYgyro,
      imuZgyro: t.imuZgyro,
      imuXmag: t.imuXmag,
      imuYmag: t.imuYmag,
      imuZmag: t.imuZmag,
      distanceSensorDistance: t.distanceSensorDistance,
      distanceSensorType: t.distanceSensorType,
      vehicleType: vehicleType,
      parametersCount: provider.parameters.length,
    );
  }

  bool shouldRebuildFrom(_MoreDataViewState next) {
    bool moved(double a, double b, double threshold) =>
        (a - b).abs() > threshold;

    if (isConnected != next.isConnected ||
        isArmed != next.isArmed ||
        isCrsfProtocol != next.isCrsfProtocol ||
        prearmOk != next.prearmOk ||
        gpsFixType != next.gpsFixType ||
        gps2FixType != next.gps2FixType ||
        satellitesVisible != next.satellitesVisible ||
        gps2Satellites != next.gps2Satellites ||
        heading != next.heading ||
        batteryRemaining != next.batteryRemaining ||
        load != next.load ||
        rssi != next.rssi ||
        lq != next.lq ||
        linkQualityGcs != next.linkQualityGcs ||
        rcChannelCount != next.rcChannelCount ||
        customMode != next.customMode ||
        systemId != next.systemId ||
        componentId != next.componentId ||
        mavType != next.mavType ||
        autopilotType != next.autopilotType ||
        missionCount != next.missionCount ||
        missionCurrent != next.missionCurrent ||
        vcc != next.vcc ||
        vservo != next.vservo ||
        distanceSensorType != next.distanceSensorType ||
        vehicleType != next.vehicleType ||
        parametersCount != next.parametersCount ||
        flightMode != next.flightMode ||
        firmwareDisplay != next.firmwareDisplay ||
        flightControllerName != next.flightControllerName ||
        rtkGps1Nsats != next.rtkGps1Nsats ||
        rtkGps1Health != next.rtkGps1Health ||
        rtkGps1AccuracyMm != next.rtkGps1AccuracyMm ||
        rtkGps2Nsats != next.rtkGps2Nsats ||
        rtkGps2Health != next.rtkGps2Health ||
        rtkGps2AccuracyMm != next.rtkGps2AccuracyMm ||
        crsfUplinkRssi1Dbm != next.crsfUplinkRssi1Dbm ||
        crsfDownlinkRssiDbm != next.crsfDownlinkRssiDbm ||
        crsfUplinkSnrDb != next.crsfUplinkSnrDb ||
        crsfDownlinkSnrDb != next.crsfDownlinkSnrDb ||
        crsfRfMode != next.crsfRfMode ||
        crsfTxPower != next.crsfTxPower) {
      return true;
    }

    if (moved(longitude, next.longitude,
            _MoreDataScreenState._positionThreshold) ||
        moved(
            latitude, next.latitude, _MoreDataScreenState._positionThreshold) ||
        moved(
            altitudeM, next.altitudeM, _MoreDataScreenState._metricThreshold) ||
        moved(
          relativeAltitudeM,
          next.relativeAltitudeM,
          _MoreDataScreenState._metricThreshold,
        ) ||
        moved(courseOverGround, next.courseOverGround, 1.0) ||
        moved(localX, next.localX, _MoreDataScreenState._metricThreshold) ||
        moved(localY, next.localY, _MoreDataScreenState._metricThreshold) ||
        moved(localZ, next.localZ, _MoreDataScreenState._metricThreshold) ||
        moved(gpsEph, next.gpsEph, _MoreDataScreenState._metricThreshold) ||
        moved(gpsEpv, next.gpsEpv, _MoreDataScreenState._metricThreshold) ||
        moved(groundSpeed, next.groundSpeed,
            _MoreDataScreenState._metricThreshold) ||
        moved(airSpeed, next.airSpeed, _MoreDataScreenState._metricThreshold) ||
        moved(speedKmh, next.speedKmh, _MoreDataScreenState._metricThreshold) ||
        moved(airSpeedKmh, next.airSpeedKmh,
            _MoreDataScreenState._metricThreshold) ||
        moved(vx, next.vx, _MoreDataScreenState._metricThreshold) ||
        moved(vy, next.vy, _MoreDataScreenState._metricThreshold) ||
        moved(vz, next.vz, _MoreDataScreenState._metricThreshold) ||
        moved(localVx, next.localVx, _MoreDataScreenState._metricThreshold) ||
        moved(localVy, next.localVy, _MoreDataScreenState._metricThreshold) ||
        moved(localVz, next.localVz, _MoreDataScreenState._metricThreshold) ||
        moved(voltage, next.voltage, 0.05) ||
        moved(current, next.current, 0.05) ||
        moved(roll, next.roll, _MoreDataScreenState._angleRadThreshold) ||
        moved(pitch, next.pitch, _MoreDataScreenState._angleRadThreshold) ||
        moved(yaw, next.yaw, _MoreDataScreenState._angleRadThreshold) ||
        moved(rollSpeed, next.rollSpeed,
            _MoreDataScreenState._angleRadThreshold) ||
        moved(pitchSpeed, next.pitchSpeed,
            _MoreDataScreenState._angleRadThreshold) ||
        moved(
            yawSpeed, next.yawSpeed, _MoreDataScreenState._angleRadThreshold) ||
        moved(
            navWpDist, next.navWpDist, _MoreDataScreenState._metricThreshold) ||
        moved(navAltError, next.navAltError,
            _MoreDataScreenState._metricThreshold) ||
        moved(navAspdError, next.navAspdError,
            _MoreDataScreenState._metricThreshold) ||
        moved(navXtrackError, next.navXtrackError,
            _MoreDataScreenState._metricThreshold) ||
        moved(navBearing, next.navBearing, 1.0) ||
        moved(imuXacc, next.imuXacc, 0.5) ||
        moved(imuYacc, next.imuYacc, 0.5) ||
        moved(imuZacc, next.imuZacc, 0.5) ||
        moved(
            imuXgyro, next.imuXgyro, _MoreDataScreenState._angleRadThreshold) ||
        moved(
            imuYgyro, next.imuYgyro, _MoreDataScreenState._angleRadThreshold) ||
        moved(
            imuZgyro, next.imuZgyro, _MoreDataScreenState._angleRadThreshold) ||
        moved(imuXmag, next.imuXmag, 0.05) ||
        moved(imuYmag, next.imuYmag, 0.05) ||
        moved(imuZmag, next.imuZmag, 0.05) ||
        moved(
          distanceSensorDistance,
          next.distanceSensorDistance,
          _MoreDataScreenState._metricThreshold,
        ) ||
        systemTimeBootMs != next.systemTimeBootMs) {
      return true;
    }

    final ageDiff = DateTime.now().difference(lastUpdate).inSeconds -
        DateTime.now().difference(next.lastUpdate).inSeconds;
    if (ageDiff.abs() >= 5) return true;

    return false;
  }
}
