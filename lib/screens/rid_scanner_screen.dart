import 'dart:async';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/rid_detected_aircraft.dart';
import '../models/rid_scan_transport_mode.dart';
import '../services/rid_nearby_scan_controller.dart';
import '../widgets/rid_aircraft_detail_sheet.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';

/// 主菜单：附近航空器 Remote ID 接收。
/// Android：蓝牙 + Wi‑Fi（Beacon / NaN）；iOS / Windows / 桌面：仅蓝牙扫描。
/// 打开「主界面地图显示」即自动开始扫描并同步主地图；列表为卡片，点击查看详情。
class RidScannerScreen extends StatefulWidget {
  const RidScannerScreen({super.key});

  @override
  State<RidScannerScreen> createState() => _RidScannerScreenState();
}

class _RidScannerScreenState extends State<RidScannerScreen> {
  late final TextEditingController _proximityRadiusController;

  @override
  void initState() {
    super.initState();
    _proximityRadiusController = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final c = context.read<RidNearbyScanController>();
      _proximityRadiusController.text =
          c.proximityAlertRadiusMeters.round().toString();
    });
  }

  @override
  void dispose() {
    _proximityRadiusController.dispose();
    super.dispose();
  }

  bool _locationOk(PermissionStatus s) => s.isGranted || s.isLimited;

  bool _bluetoothRuntimeOk(PermissionStatus? s) => s?.isGranted ?? false;

  void _commitProximityRadius(RidNearbyScanController ridCtl) {
    final raw = int.tryParse(_proximityRadiusController.text.trim());
    if (raw == null) {
      _proximityRadiusController.text =
          ridCtl.proximityAlertRadiusMeters.round().toString();
      return;
    }
    final clamped = raw.clamp(10, 10000).toDouble();
    unawaited(ridCtl.setProximityAlertRadiusMeters(clamped));
    _proximityRadiusController.text = clamped.round().toString();
  }

  Future<bool> _ensurePermissions(RidScanTransportMode scanMode) async {
    final loc = AppLocalizations.of(context)!;
    if (Platform.isIOS) {
      final bt = await Permission.bluetooth.request();
      final locRes = await Permission.locationWhenInUse.request();
      if (!bt.isGranted || !_locationOk(locRes)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(loc.ridScannerPermissionHint)),
          );
        }
        return false;
      }
      return true;
    }
    if (!Platform.isAndroid) return true;

    final sdk = (await DeviceInfoPlugin().androidInfo).version.sdkInt;

    final locRes = sdk >= 29
        ? await Permission.locationWhenInUse.request()
        : await Permission.location.request();
    if (!_locationOk(locRes)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(loc.ridScannerPermissionHint)),
        );
      }
      return false;
    }

    final needBle = scanMode != RidScanTransportMode.wifiOnly;
    if (sdk >= 31 && needBle) {
      final bt = await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
      ].request();
      final scanOk = _bluetoothRuntimeOk(bt[Permission.bluetoothScan]);
      final connOk = _bluetoothRuntimeOk(bt[Permission.bluetoothConnect]);
      if (!scanOk || !connOk) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(loc.ridScannerPermissionHint)),
          );
        }
        return false;
      }
    }

    final needWifi = scanMode != RidScanTransportMode.bleOnly;
    if (sdk >= 33 && needWifi) {
      final nw = await Permission.nearbyWifiDevices.request();
      if (!nw.isGranted && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(loc.ridScannerNearbyWifiOptional)),
        );
      }
    }

    return true;
  }

  Future<void> _onMapOverlayToggled(
    bool enabled,
    RidNearbyScanController ridCtl,
  ) async {
    if (enabled) {
      final ok = await _ensurePermissions(ridCtl.scanTransportMode);
      if (!mounted) return;
      if (!ok) return;
      await ridCtl.setMapOverlayEnabled(true);
    } else {
      await ridCtl.setMapOverlayEnabled(false);
    }
    if (mounted) setState(() {});
  }

  Future<void> _onScanModeChanged(
    RidNearbyScanController ridCtl,
    RidScanTransportMode mode,
  ) async {
    if (ridCtl.scanTransportMode == mode) return;
    if (ridCtl.mapOverlayEnabled) {
      final ok = await _ensurePermissions(mode);
      if (!mounted) return;
      if (!ok) return;
    }
    await ridCtl.setScanTransportMode(mode);
    if (mounted) setState(() {});
  }

  /// 至少保留一种扫描路径；关闭蓝牙时若 Wi‑Fi 已关则不生效。
  Future<void> _setBleScanEnabled(
    RidNearbyScanController ridCtl,
    bool enabled,
  ) async {
    final wifiOn = ridCtl.scanTransportMode != RidScanTransportMode.bleOnly;
    if (!enabled && !wifiOn) return;
    final next = enabled
        ? (wifiOn ? RidScanTransportMode.both : RidScanTransportMode.bleOnly)
        : RidScanTransportMode.wifiOnly;
    await _onScanModeChanged(ridCtl, next);
  }

  /// 至少保留一种扫描路径。
  Future<void> _setWifiScanEnabled(
    RidNearbyScanController ridCtl,
    bool enabled,
  ) async {
    final bleOn = ridCtl.scanTransportMode != RidScanTransportMode.wifiOnly;
    if (!enabled && !bleOn) return;
    final next = enabled
        ? (bleOn ? RidScanTransportMode.both : RidScanTransportMode.wifiOnly)
        : RidScanTransportMode.bleOnly;
    await _onScanModeChanged(ridCtl, next);
  }

  /// 蓝牙 / Wi‑Fi 扫描开关：固定外框，与左侧开关行对齐且控制总高度。
  static const double _kRidSourcePillSize = 48;

  Widget _ridScanSourcePill({
    required BuildContext context,
    required ColorScheme glass,
    required String tooltip,
    required bool selected,
    required VoidCallback onTap,
    required IconData icon,
    required String captionBelow,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final accent = selected ? scheme.primary : glass.onSurfaceVariant;
    final iconColor =
        selected ? scheme.primary : glass.onSurfaceVariant.withValues(alpha: 0.5);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: _kRidSourcePillSize,
            height: _kRidSourcePillSize,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: selected
                    ? scheme.primaryContainer.withValues(alpha: 0.55)
                    : scheme.surfaceContainerHighest.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: selected
                      ? accent.withValues(alpha: 0.75)
                      : glass.onSurfaceVariant.withValues(alpha: 0.22),
                  width: selected ? 2 : 1,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 20, color: iconColor),
                  const SizedBox(height: 1),
                  Text(
                    captionBelow,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                      height: 1,
                      color: iconColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showHelp(AppLocalizations loc) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(loc.ridScannerHelpTitle),
        content: SingleChildScrollView(
          child: Text(
            loc.ridScannerHelpBody,
            style: TextStyle(
              color: Theme.of(ctx).colorScheme.onSurface,
              height: 1.35,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(loc.ridScannerHelpClose),
          ),
        ],
      ),
    );
  }

  String _lastSeenLabel(RidDetectedAircraft a) {
    final t = a.lastSeen;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }

  String _sourceLabel(AppLocalizations loc, RidDetectedAircraft a) {
    return a.source == RidObservationSource.ble
        ? loc.ridScannerSourceBle
        : (a.source == RidObservationSource.wifiNan
            ? loc.ridScannerSourceWifiNan
            : loc.ridScannerSourceWifi);
  }

  /// 卡片 / 详情里说明当前合并了哪些路径（蓝牙 / Wi‑Fi / NaN）。
  String _sourcesTooltip(AppLocalizations loc, RidDetectedAircraft a) {
    final mask = a.observedSourceMask;
    final parts = <String>[];
    if ((mask & RidDetectedAircraft.kMaskBle) != 0) {
      parts.add(loc.ridScannerSourceBle);
    }
    if ((mask & RidDetectedAircraft.kMaskWifiBeacon) != 0) {
      parts.add(loc.ridScannerSourceWifi);
    }
    if ((mask & RidDetectedAircraft.kMaskWifiNan) != 0) {
      parts.add(loc.ridScannerSourceWifiNan);
    }
    if (parts.isEmpty) return _sourceLabel(loc, a);
    return parts.join('、');
  }

  Widget _sourceBadges(
    AppLocalizations loc,
    ColorScheme glass,
    ColorScheme scheme,
    RidDetectedAircraft a,
  ) {
    final mask = a.observedSourceMask;
    final wifiAny = (mask &
            (RidDetectedAircraft.kMaskWifiBeacon |
                RidDetectedAircraft.kMaskWifiNan)) !=
        0;
    final icons = <Widget>[];
    if ((mask & RidDetectedAircraft.kMaskBle) != 0) {
      icons.add(Icon(Icons.bluetooth, size: 16, color: glass.onSurface));
    }
    if (wifiAny) {
      icons.add(Icon(Icons.wifi, size: 16, color: glass.onSurface));
    }
    if (icons.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          _sourceLabel(loc, a),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: glass.onSurface,
          ),
        ),
      );
    }
    return Tooltip(
      message: _sourcesTooltip(loc, a),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < icons.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              icons[i],
            ],
          ],
        ),
      ),
    );
  }

  String _shortLatLon(double? v) {
    if (v == null || !v.isFinite) return '—';
    if (v == 0.0) return '—';
    return v.toStringAsFixed(4);
  }

  String _shortAlt(AppLocalizations loc, double? v) {
    if (v == null || !v.isFinite) return '—';
    return '${v.toStringAsFixed(0)}m';
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final ColorScheme glass = Theme.of(context).colorScheme;
    return AgcPageScaffold(
      title: loc.ridScannerTitle,
      accentColor: AgcPalette.system,
      actions: [
        IconButton(
          tooltip: loc.ridScannerHelpTitle,
          icon: Icon(Icons.help_outline, color: glass.onSurface),
          onPressed: () => _showHelp(loc),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
            child: AgcFlatMissionPanel(
              margin: EdgeInsets.zero,
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
              child: Consumer<RidNearbyScanController>(
                builder: (context, ridCtl, _) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (Platform.isAndroid)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    child: Text(
                                      loc.ridScannerMapOverlayTitle,
                                      style: TextStyle(
                                        color: glass.onSurface,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Transform.scale(
                                    scale: 0.92,
                                    alignment: Alignment.centerRight,
                                    child: Switch.adaptive(
                                      materialTapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      value: ridCtl.mapOverlayEnabled,
                                      onChanged: (v) => unawaited(
                                        _onMapOverlayToggled(v, ridCtl),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Text(
                                  loc.ridScannerScanModeTitle,
                                  style: TextStyle(
                                    color: glass.onSurfaceVariant,
                                    fontSize: AgcType.micro,
                                    fontWeight: FontWeight.w600,
                                    height: 1,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _ridScanSourcePill(
                                      context: context,
                                      glass: glass,
                                      tooltip: loc.ridScannerScanModeBle,
                                      selected: ridCtl.scanTransportMode !=
                                          RidScanTransportMode.wifiOnly,
                                      onTap: () {
                                        final on = ridCtl.scanTransportMode !=
                                            RidScanTransportMode.wifiOnly;
                                        unawaited(
                                            _setBleScanEnabled(ridCtl, !on));
                                      },
                                      icon: Icons.bluetooth,
                                      captionBelow: 'BLE',
                                    ),
                                    const SizedBox(width: 6),
                                    _ridScanSourcePill(
                                      context: context,
                                      glass: glass,
                                      tooltip: loc.ridScannerScanModeWifi,
                                      selected: ridCtl.scanTransportMode !=
                                          RidScanTransportMode.bleOnly,
                                      onTap: () {
                                        final on = ridCtl.scanTransportMode !=
                                            RidScanTransportMode.bleOnly;
                                        unawaited(
                                            _setWifiScanEnabled(ridCtl, !on));
                                      },
                                      icon: Icons.wifi,
                                      captionBelow: 'WIFI',
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        )
                      else
                        SwitchListTile.adaptive(
                          dense: true,
                          visualDensity: VisualDensity.compact,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            loc.ridScannerMapOverlayTitle,
                            style: TextStyle(
                              color: glass.onSurface,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          value: ridCtl.mapOverlayEnabled,
                          onChanged: (v) =>
                              unawaited(_onMapOverlayToggled(v, ridCtl)),
                        ),
                      if (!Platform.isAndroid) ...[
                        const SizedBox(height: 4),
                        Text(
                          Platform.isIOS
                              ? loc.ridScannerIosBleOnlyNote
                              : loc.ridScannerDesktopNoScanNote,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: glass.onSurfaceVariant,
                            fontSize: 11,
                            height: 1.3,
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Text(
                              loc.ridScannerProximityAlertTitle,
                              style: TextStyle(
                                color: glass.onSurface,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Transform.scale(
                            scale: 0.92,
                            alignment: Alignment.centerRight,
                            child: Switch.adaptive(
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              value: ridCtl.proximityAlertEnabled,
                              onChanged: (v) =>
                                  unawaited(ridCtl.setProximityAlertEnabled(v)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Text(
                              loc.ridScannerProximityDistanceLabel,
                              style: TextStyle(
                                color: glass.onSurface,
                                fontSize: AgcType.bodySmall,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 88,
                            child: TextField(
                              controller: _proximityRadiusController,
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: glass.onSurface,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                hintText: loc.ridScannerProximityDistanceHint,
                                hintStyle: TextStyle(
                                  color: glass.onSurfaceVariant
                                      .withValues(alpha: 0.65),
                                  fontSize: AgcType.micro,
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 4,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                                ),
                              ),
                              onEditingComplete: () =>
                                  _commitProximityRadius(ridCtl),
                              onSubmitted: (_) =>
                                  _commitProximityRadius(ridCtl),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'm',
                            style: TextStyle(
                              color: glass.onSurfaceVariant,
                              fontSize: AgcType.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          Expanded(
            child: Consumer<RidNearbyScanController>(
              builder: (context, ridCtl, _) {
                final list = ridCtl.merge.aircraft;
                if (!ridCtl.mapOverlayEnabled) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        loc.ridScannerEmptyWhenSwitchOff,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: glass.onSurfaceVariant,
                          fontSize: 13,
                          height: 1.35,
                        ),
                      ),
                    ),
                  );
                }
                if (list.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        loc.ridScannerNoAircraft,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: glass.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final a = list[i];
                    return _buildListCard(context, loc, glass, a);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildListCard(
    BuildContext context,
    AppLocalizations loc,
    ColorScheme glass,
    RidDetectedAircraft a,
  ) {
    final title = (a.displayUasId != null && a.displayUasId!.trim().isNotEmpty)
        ? a.displayUasId!.trim()
        : (a.deviceKey ?? a.bssid ?? '?');
    final mapDisp = a.wgs84ForMapDisplay;
    final showAltRow =
        a.heightM != null || a.altitudeGeoM != null || a.directionDeg != null;
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AgcRadius.md),
          onTap: () => showRidAircraftDetailBottomSheet(context, a),
          child: AgcFlatMissionPanel(
            margin: EdgeInsets.zero,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: glass.onSurface,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _sourceBadges(loc, glass, scheme, a),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _lastSeenLabel(a),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: AgcType.bodySmall,
                                color: glass.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${loc.remoteIdLatitude}: ${_shortLatLon(mapDisp.$1)} · ${loc.remoteIdLongitude}: ${_shortLatLon(mapDisp.$2)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: AgcType.bodySmall,
                          color: glass.onSurfaceVariant,
                        ),
                      ),
                      if (showAltRow) ...[
                        const SizedBox(height: 4),
                        Text(
                          '${loc.ridScannerRelativeAlt}: ${_shortAlt(loc, a.heightM)} · ${loc.ridScannerSeaAlt}: ${_shortAlt(loc, a.altitudeGeoM)} · ${loc.ridScannerHeading}: ${a.directionDeg != null ? '${a.directionDeg!.toStringAsFixed(0)}°' : '—'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: glass.onSurfaceVariant.withValues(alpha: 0.95),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.chevron_right,
                  color: glass.onSurfaceVariant,
                  size: 28,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
