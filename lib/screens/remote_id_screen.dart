import 'dart:async';

import 'package:dart_mavlink/dialects/ardupilotmega.dart' as ap;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../providers/telemetry_provider.dart';
import '../services/remote_id_outbound_service.dart';
import '../services/remote_id_prefs.dart';
import '../services/storage_service.dart';
import '../config/app_theme.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';
import '../utils/remote_id_arm_error_hints.dart';
import '../utils/app_text.dart';

/// Main menu → Remote ID (GCS OpenDroneID outbound + local GNSS display).
class RemoteIdScreen extends StatefulWidget {
  final VoidCallback? onBack;

  /// When false, omit the top back row (e.g. full-screen route with [AppBar]).
  final bool showInternalBack;

  /// Hub 工具全屏：不使用 300px 侧栏宽度。
  final bool standalone;

  const RemoteIdScreen({
    super.key,
    this.onBack,
    this.showInternalBack = true,
    this.standalone = false,
  });

  @override
  State<RemoteIdScreen> createState() => _RemoteIdScreenState();
}

class _RemoteIdScreenState extends State<RemoteIdScreen> {
  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  final StorageService _storage = StorageService();
  final TextEditingController _uasIdController = TextEditingController();
  final TextEditingController _operatorIdController = TextEditingController();
  final TextEditingController _selfIdController = TextEditingController();
  final TextEditingController _fixedLatController = TextEditingController();
  final TextEditingController _fixedLonController = TextEditingController();
  final TextEditingController _fixedAltController = TextEditingController();

  /// 仅驱动「实时 GNSS」读数区，避免每条定位回调 [setState] 重建整页。
  final ValueNotifier<Position?> _gnssDisplay = ValueNotifier<Position?>(null);

  StreamSubscription<Position>? _posSub;
  LocationPermission? _lastPermission;

  /// 合并磁盘写入，避免开关/单选上连续 await 阻塞 UI。
  Timer? _persistDebounce;
  static const Duration _persistDebounceDuration = Duration(milliseconds: 350);

  bool _sendEnabled = false;
  bool _requireArm = true;
  bool _locationLive = true;
  bool _sendOperator = false;
  bool _sendSelf = false;
  int _uaType = ap.mavOdidUaTypeHelicopterOrMultirotor;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
    _startDisplayLocationStream();
  }

  Future<void> _loadPrefs() async {
    await _storage.init();
    if (!mounted) return;
    setState(() {
      _sendEnabled = _storage.getBool(RemoteIdPrefsKeys.sendEnabled, false);
      _requireArm = _storage.getBool(RemoteIdPrefsKeys.requireArmStatus, true);
      _locationLive = _storage.getBool(RemoteIdPrefsKeys.locationLive, true);
      _sendOperator = _storage.getBool(RemoteIdPrefsKeys.sendOperator, false);
      _sendSelf = _storage.getBool(RemoteIdPrefsKeys.sendSelf, false);
      _uaType = _storage.getInt(
        RemoteIdPrefsKeys.uaType,
        ap.mavOdidUaTypeHelicopterOrMultirotor,
      );
      _uasIdController.text = _storage.getString(RemoteIdPrefsKeys.uasId) ?? '';
      _operatorIdController.text =
          _storage.getString(RemoteIdPrefsKeys.operatorId) ?? '';
      _selfIdController.text =
          _storage.getString(RemoteIdPrefsKeys.selfDescription) ?? '';
      _fixedLatController.text =
          _storage.getDouble(RemoteIdPrefsKeys.fixedLat, 0.0).toString();
      _fixedLonController.text =
          _storage.getDouble(RemoteIdPrefsKeys.fixedLon, 0.0).toString();
      _fixedAltController.text =
          _storage.getDouble(RemoteIdPrefsKeys.fixedAlt, 0.0).toString();
    });
    if (!_locationLive) {
      await _posSub?.cancel();
      _posSub = null;
    }
  }

  void _schedulePersist() {
    _persistDebounce?.cancel();
    _persistDebounce = Timer(_persistDebounceDuration, () {
      unawaited(_persistAndNotifyOutbound());
    });
  }

  Future<void> _persistAndNotifyOutbound() async {
    final sendEnabled = _sendEnabled;
    final requireArm = _requireArm;
    final locationLive = _locationLive;
    final sendOperator = _sendOperator;
    final sendSelf = _sendSelf;
    final uaType = _uaType;
    final uasId = _uasIdController.text.trim();
    final operatorId = _operatorIdController.text.trim();
    final selfDescription = _selfIdController.text.trim();
    final lat = double.tryParse(_fixedLatController.text.trim()) ?? 0.0;
    final lon = double.tryParse(_fixedLonController.text.trim()) ?? 0.0;
    final alt = double.tryParse(_fixedAltController.text.trim()) ?? 0.0;

    await _storage.init();
    if (!mounted) return;
    await Future.wait<void>([
      _storage.setBool(RemoteIdPrefsKeys.sendEnabled, sendEnabled),
      _storage.setBool(RemoteIdPrefsKeys.requireArmStatus, requireArm),
      _storage.setBool(RemoteIdPrefsKeys.locationLive, locationLive),
      _storage.setBool(RemoteIdPrefsKeys.sendOperator, sendOperator),
      _storage.setBool(RemoteIdPrefsKeys.sendSelf, sendSelf),
      _storage.setInt(RemoteIdPrefsKeys.uaType, uaType),
      _storage.setString(RemoteIdPrefsKeys.uasId, uasId),
      _storage.setString(RemoteIdPrefsKeys.operatorId, operatorId),
      _storage.setString(RemoteIdPrefsKeys.selfDescription, selfDescription),
      _storage.setInt(RemoteIdPrefsKeys.idType, ap.mavOdidIdTypeSerialNumber),
    ]);
    await _storage.setDoublesParallel({
      RemoteIdPrefsKeys.fixedLat: lat,
      RemoteIdPrefsKeys.fixedLon: lon,
      RemoteIdPrefsKeys.fixedAlt: alt,
    });
    RemoteIdOutboundService.instance.onSettingsChanged();
    if (!locationLive) {
      RemoteIdGcsPosition.setFixed(lat, lon, alt);
    }
  }

  Future<void> _startDisplayLocationStream() async {
    await _posSub?.cancel();
    _posSub = null;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (!mounted) return;
    setState(() => _lastPermission = perm);
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      return;
    }
    try {
      _posSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          distanceFilter: 8,
        ),
      ).listen((p) {
        RemoteIdGcsPosition.setFromPosition(p);
        _gnssDisplay.value = p;
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _persistDebounce?.cancel();
    _gnssDisplay.dispose();
    _posSub?.cancel();
    _uasIdController.dispose();
    _operatorIdController.dispose();
    _selfIdController.dispose();
    _fixedLatController.dispose();
    _fixedLonController.dispose();
    _fixedAltController.dispose();
    super.dispose();
  }

  static const BorderRadius _fieldRadius = BorderRadius.all(Radius.circular(6));

  /// 与飞控 Drone ID / 地图设置等侧栏内的输入框风格一致（filled + 弱描边）。
  InputDecoration _glassFieldDecoration(
    ColorScheme glass, {
    String? labelText,
    String? hintText,
    bool enabled = true,
  }) {
    final borderColor = glass.outlineVariant.withValues(alpha: 0.3);
    final outline = OutlineInputBorder(
      borderRadius: _fieldRadius,
      borderSide: BorderSide(color: borderColor),
    );
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      hintStyle: TextStyle(color: glass.onSurfaceVariant),
      labelStyle: TextStyle(color: glass.onSurfaceVariant, fontSize: 13),
      floatingLabelStyle: TextStyle(color: glass.onSurface, fontSize: 13),
      border: outline,
      enabledBorder: outline,
      disabledBorder: outline,
      focusedBorder: const OutlineInputBorder(
        borderRadius: _fieldRadius,
        borderSide: BorderSide(color: AgcStatus.info, width: 2),
      ),
      filled: true,
      fillColor: enabled
          ? glass.surfaceContainerHighest
          : glass.surfaceContainerHighest.withValues(alpha: 0.45),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );
  }

  Widget _card(BuildContext context, {required List<Widget> children}) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: glass.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: glass.outlineVariant.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final ColorScheme glass = Theme.of(context).colorScheme;
    final uaEntries = <MapEntry<int, String>>[
      MapEntry(ap.mavOdidUaTypeNone, loc.remoteIdUaTypeNone),
      MapEntry(ap.mavOdidUaTypeAeroplane, loc.remoteIdUaTypeAeroplane),
      MapEntry(
          ap.mavOdidUaTypeHelicopterOrMultirotor, loc.remoteIdUaTypeMultirotor),
      MapEntry(ap.mavOdidUaTypeOther, loc.remoteIdUaTypeOther),
    ];

    // 与 MapSettingsScreen / LanguageSettingsScreen 一致：侧栏 300 宽毛玻璃面板，避免标题与地图叠字。
    final panelBody = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showInternalBack && !widget.standalone)
          Container(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                IconButton(
                  icon: Icon(Icons.arrow_back, color: glass.onSurface),
                  onPressed: () {
                    if (widget.onBack != null) {
                      widget.onBack!();
                    } else {
                      Navigator.of(context).maybePop();
                    }
                  },
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    loc.remoteId,
                    style: TextStyle(
                      color: glass.onSurface,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: RepaintBoundary(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _card(context, children: [
                    Text(loc.remoteIdScreenSubtitle,
                        style: TextStyle(
                            color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall)),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(loc.remoteIdSendWhenConnected,
                          style: TextStyle(color: glass.onSurface)),
                      value: _sendEnabled,
                      onChanged: (v) {
                        setState(() => _sendEnabled = v);
                        _schedulePersist();
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(loc.remoteIdRequireArmStatus,
                          style:
                              TextStyle(color: glass.onSurface, fontSize: 13)),
                      value: _requireArm,
                      onChanged: (v) {
                        setState(() => _requireArm = v);
                        _schedulePersist();
                      },
                    ),
                  ]),
                  _card(context, children: [
                    Text(loc.remoteIdUaGrade,
                        style: TextStyle(
                            color: glass.onSurface,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<int>(
                      value: _uaType,
                      dropdownColor: AppTheme.dropdownMenuBackground(context),
                      style: TextStyle(color: glass.onSurface, fontSize: 14),
                      decoration: _glassFieldDecoration(glass),
                      items: uaEntries
                          .map((e) => DropdownMenuItem(
                                value: e.key,
                                child: Text(e.value),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() => _uaType = v);
                        _schedulePersist();
                      },
                    ),
                    const SizedBox(height: 12),
                    Text(loc.remoteIdUasId,
                        style: TextStyle(
                            color: glass.onSurface,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    TextField(
                      controller: _uasIdController,
                      style: TextStyle(color: glass.onSurface),
                      decoration: _glassFieldDecoration(glass,
                          hintText: _t(zh: '无人机ID（UAS ID）', en: 'UAS ID')),
                      onSubmitted: (_) {
                        _persistDebounce?.cancel();
                        unawaited(_persistAndNotifyOutbound());
                      },
                    ),
                  ]),
                  _card(context, children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(loc.remoteIdSendOperatorId,
                          style: TextStyle(color: glass.onSurface)),
                      value: _sendOperator,
                      onChanged: (v) {
                        setState(() => _sendOperator = v);
                        _schedulePersist();
                      },
                    ),
                    TextField(
                      controller: _operatorIdController,
                      enabled: _sendOperator,
                      style: TextStyle(color: glass.onSurface),
                      decoration: _glassFieldDecoration(
                        glass,
                        labelText: loc.remoteIdOperatorId,
                        enabled: _sendOperator,
                      ),
                      onSubmitted: (_) {
                        _persistDebounce?.cancel();
                        unawaited(_persistAndNotifyOutbound());
                      },
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(loc.remoteIdSendSelfId,
                          style: TextStyle(color: glass.onSurface)),
                      value: _sendSelf,
                      onChanged: (v) {
                        setState(() => _sendSelf = v);
                        _schedulePersist();
                      },
                    ),
                    TextField(
                      controller: _selfIdController,
                      enabled: _sendSelf,
                      maxLength: 23,
                      style: TextStyle(color: glass.onSurface),
                      decoration: _glassFieldDecoration(
                        glass,
                        labelText: loc.remoteIdSelfId,
                        enabled: _sendSelf,
                      ),
                      onSubmitted: (_) {
                        _persistDebounce?.cancel();
                        unawaited(_persistAndNotifyOutbound());
                      },
                    ),
                  ]),
                  _card(context, children: [
                    Text(loc.remoteIdGroundStationPosition,
                        style: TextStyle(
                            color: glass.onSurface,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    RadioListTile<bool>(
                      dense: true,
                      title: Text(loc.remoteIdLocationLiveGnss,
                          style:
                              TextStyle(color: glass.onSurface, fontSize: 14)),
                      value: true,
                      groupValue: _locationLive,
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() => _locationLive = v);
                        _schedulePersist();
                        unawaited(_startDisplayLocationStream());
                      },
                    ),
                    RadioListTile<bool>(
                      dense: true,
                      title: Text(loc.remoteIdLocationFixed,
                          style:
                              TextStyle(color: glass.onSurface, fontSize: 14)),
                      value: false,
                      groupValue: _locationLive,
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() => _locationLive = v);
                        _posSub?.cancel();
                        _posSub = null;
                        _schedulePersist();
                      },
                    ),
                    if (_locationLive &&
                        (_lastPermission == LocationPermission.denied ||
                            _lastPermission ==
                                LocationPermission.deniedForever))
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(loc.remoteIdLocationPermissionHint,
                            style: const TextStyle(
                                color: AgcStatus.warning, fontSize: AgcType.bodySmall)),
                      ),
                    const SizedBox(height: 8),
                    if (_locationLive)
                      ValueListenableBuilder<Position?>(
                        valueListenable: _gnssDisplay,
                        builder: (context, pos, _) {
                          if (pos != null) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _kv(loc.remoteIdLatitude,
                                    pos.latitude.toStringAsFixed(8), glass),
                                _kv(loc.remoteIdLongitude,
                                    pos.longitude.toStringAsFixed(8), glass),
                                _kv(loc.remoteIdAltitude,
                                    pos.altitude.toStringAsFixed(2), glass),
                                _kv(
                                    loc.remoteIdHeading,
                                    pos.heading >= 0
                                        ? '${pos.heading.toStringAsFixed(1)}°'
                                        : loc.remoteIdHeadingNA,
                                    glass),
                                _kv(
                                    loc.remoteIdHorizontalAccuracy,
                                    pos.accuracy >= 0
                                        ? '~${pos.accuracy.toStringAsFixed(1)} m'
                                        : '—',
                                    glass),
                              ],
                            );
                          }
                          return Text('…',
                              style: TextStyle(color: glass.onSurfaceVariant));
                        },
                      ),
                    if (!_locationLive) ...[
                      TextField(
                        controller: _fixedLatController,
                        keyboardType: const TextInputType.numberWithOptions(
                            signed: true, decimal: true),
                        style: TextStyle(color: glass.onSurface),
                        decoration: _glassFieldDecoration(
                          glass,
                          labelText: loc.remoteIdFixedLat,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _fixedLonController,
                        keyboardType: const TextInputType.numberWithOptions(
                            signed: true, decimal: true),
                        style: TextStyle(color: glass.onSurface),
                        decoration: _glassFieldDecoration(
                          glass,
                          labelText: loc.remoteIdFixedLon,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _fixedAltController,
                        keyboardType: const TextInputType.numberWithOptions(
                            signed: true, decimal: true),
                        style: TextStyle(color: glass.onSurface),
                        decoration: _glassFieldDecoration(
                          glass,
                          labelText: loc.remoteIdFixedAlt,
                        ),
                      ),
                    ],
                  ]),
                  Selector<TelemetryProvider, String>(
                    selector: (_, p) =>
                        '${p.telemetryData.openDroneIdArmStatus}|${p.telemetryData.openDroneIdArmError ?? ''}',
                    builder: (context, _, __) {
                      final tp = Provider.of<TelemetryProvider>(context,
                          listen: false);
                      final st = tp.telemetryData.openDroneIdArmStatus;
                      final err = tp.telemetryData.openDroneIdArmError;
                      String statusText;
                      Color col;
                      if (st == null) {
                        statusText = loc.remoteIdWaitingArmStatus;
                        col = glass.onSurfaceVariant;
                      } else if (st == ap.mavOdidArmStatusGoodToArm) {
                        statusText = loc.remoteIdArmGood;
                        col = AgcStatus.success;
                      } else {
                        final errRaw = err?.trim();
                        if (errRaw != null && errRaw.isNotEmpty) {
                          final hint = openDroneIdArmErrorUserHint(errRaw, loc);
                          statusText =
                              '${loc.remoteIdArmBlocked}: $errRaw\n${loc.remoteIdArmErrorHintPrefix}$hint';
                        } else {
                          statusText = loc.remoteIdArmBlocked;
                        }
                        col = AgcStatus.warning;
                      }
                      return _card(context, children: [
                        Text(loc.remoteIdArmStatusTitle,
                            style: TextStyle(
                                color: glass.onSurface,
                                fontWeight: FontWeight.w600)),
                        const SizedBox(height: 8),
                        Text(statusText,
                            style: TextStyle(color: col, fontSize: 13)),
                      ]);
                    },
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () {
                        _persistDebounce?.cancel();
                        unawaited(_persistAndNotifyOutbound());
                      },
                      child: Text(loc.save),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );

    if (widget.onBack != null && !widget.standalone) {
      return SizedBox(
        width: 300,
        child: AgcFlatPanel(
          radius: AgcRadius.md,
          child: panelBody,
        ),
      );
    }
    if (widget.standalone) {
      return AgcFlatPanel(
        radius: AgcRadius.md,
        child: panelBody,
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: AgcFlatPanel(
        radius: AgcRadius.md,
        child: panelBody,
      ),
    );
  }

  Widget _kv(String k, String v, ColorScheme glass) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(k,
                style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall)),
          ),
          Expanded(
            child:
                Text(v, style: TextStyle(color: glass.onSurface, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}
