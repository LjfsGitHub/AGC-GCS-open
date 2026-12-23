import 'dart:async';

import 'package:dart_mavlink/dialects/ardupilotmega.dart' as ap;
import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../l10n/app_localizations.dart';
import '../models/rid_detected_aircraft.dart';
import '../services/remote_id_prefs.dart';
import '../services/storage_service.dart';
import 'agc/agc_center_sheet.dart';
import 'frosted_glass.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 主地图 / 列表共用：附近 Remote ID 航空器详情居中弹窗。
void showRidAircraftDetailBottomSheet(
  BuildContext context,
  RidDetectedAircraft aircraft,
) {
  final loc = AppLocalizations.of(context)!;
  final glass = FrostedGlassTheme.of(context);
  showAgcCenterSheet<void>(
    context: context,
    backgroundTransparent: true,
    scrollable: false,
    builder: (ctx) {
      return SizedBox(
        height: agcCenterSheetMaxHeight(ctx),
        child: MissionPlanningGlassPanel(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      loc.ridScannerDetailTitle,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: glass.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: glass.iconColor),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              Expanded(
                child: SingleChildScrollView(
                  child: RidAircraftDetailBody(aircraft: aircraft),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// 详情正文（与 [RidScannerScreen] 列表内详情一致）。
class RidAircraftDetailBody extends StatelessWidget {
  static String _i18nShort(AppLocalizations loc, String zh, String en) {
    return loc.localeName.toLowerCase().startsWith('zh') ? zh : en;
  }

  const RidAircraftDetailBody({super.key, required this.aircraft});

  final RidDetectedAircraft aircraft;

  static String _uaTypeLabel(AppLocalizations loc, int? t) {
    switch (t) {
      case 1:
        return loc.remoteIdUaTypeAeroplane;
      case 2:
        return loc.remoteIdUaTypeMultirotor;
      case 0:
        return loc.remoteIdUaTypeNone;
      default:
        return loc.remoteIdUaTypeOther;
    }
  }

  static String _opLocLabel(AppLocalizations loc, int? t) {
    switch (t) {
      case 0:
        return _i18nShort(loc, AppText.ui('起飞点'), 'Takeoff');
      case 1:
        return loc.remoteIdLocationLiveGnss;
      case 2:
        return loc.remoteIdLocationFixed;
      default:
        return loc.ridScannerUnknown;
    }
  }

  static String _statusLabel(AppLocalizations loc, int? s) {
    if (s == null) return loc.ridScannerUnknown;
    switch (s) {
      case 0:
        return loc.ridScannerUnknown;
      case 1:
        return _i18nShort(loc, AppText.ui('地面'), 'Ground');
      case 2:
        return _i18nShort(loc, AppText.ui('空中'), 'Airborne');
      case 3:
        return _i18nShort(loc, AppText.ui('紧急'), 'Emergency');
      default:
        return '${loc.ridScannerUnknown} ($s)';
    }
  }

  static String _sourceLabel(AppLocalizations loc, RidDetectedAircraft a) {
    return a.source == RidObservationSource.ble
        ? loc.ridScannerSourceBle
        : (a.source == RidObservationSource.wifiNan
            ? loc.ridScannerSourceWifiNan
            : loc.ridScannerSourceWifi);
  }

  static String _sourcesTooltip(AppLocalizations loc, RidDetectedAircraft a) {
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

  static Widget _sourceBadges(
    BuildContext context,
    AppLocalizations loc,
    FrostedGlassTheme glass,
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
      icons.add(Icon(Icons.bluetooth, size: 16, color: glass.textPrimary));
    }
    if (wifiAny) {
      icons.add(Icon(Icons.wifi, size: 16, color: glass.textPrimary));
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
            color: glass.textPrimary,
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

  static String _fmtMapDispLatLon(AppLocalizations loc, double v) {
    if (!v.isFinite) return loc.ridScannerUnknown;
    if (v == 0.0) return loc.ridScannerUnknown;
    return v.toStringAsFixed(6);
  }

  static String _fmtLatLon(AppLocalizations loc, double? v) {
    if (v == null) return loc.ridScannerUnknown;
    if (v == 0.0) return loc.ridScannerUnknown;
    return v.toStringAsFixed(6);
  }

  static String _fmtAlt(AppLocalizations loc, double? v) {
    if (v == null) return loc.ridScannerUnknown;
    return '${v.toStringAsFixed(1)} m';
  }

  static Widget _kv(
    AppLocalizations loc,
    String k,
    String v,
    FrostedGlassTheme glass,
  ) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              k,
              style: TextStyle(color: glass.textSecondary, fontSize: 11),
            ),
          ),
          Expanded(
            child: Text(
              v,
              style: TextStyle(color: glass.textPrimary, fontSize: AgcType.bodySmall),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _setAsMine(BuildContext context) async {
    final id = aircraft.displayUasId?.trim();
    if (id == null || id.isEmpty) return;
    final storage = StorageService();
    await storage.init();
    await storage.setString(RemoteIdPrefsKeys.uasId, id);
    if (aircraft.uaType != null) {
      await storage.setInt(RemoteIdPrefsKeys.uaType, aircraft.uaType!);
    } else {
      await storage.setInt(
          RemoteIdPrefsKeys.uaType, ap.mavOdidUaTypeHelicopterOrMultirotor);
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context)!.save)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final glass = FrostedGlassTheme.of(context);
    final a = aircraft;
    final displayId = a.displayUasId?.trim();
    final hasDisplayId = displayId != null && displayId.isNotEmpty;
    final reg = a.registrationBasicId;
    final serial = a.serialBasicId;
    final addr = (a.deviceKey ?? a.bssid ?? '').trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                loc.ridScannerDroneId,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: glass.textPrimary,
                  fontSize: 13,
                ),
              ),
            ),
            TextButton(
              onPressed:
                  hasDisplayId ? () => unawaited(_setAsMine(context)) : null,
              child: Text(loc.ridScannerSetAsMine),
            ),
          ],
        ),
        if (reg != null) ...[
          Text(
            _i18nShort(loc, AppText.ui('注册号'), 'Registration ID'),
            style: TextStyle(
              fontSize: 11,
              color: glass.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          SelectableText(
            reg.uasId.trim(),
            style: TextStyle(color: glass.textPrimary, fontSize: 13),
          ),
        ] else
          SelectableText(
            hasDisplayId ? displayId! : loc.ridScannerNone,
            style: TextStyle(color: glass.textPrimary, fontSize: 13),
          ),
        if (serial != null) ...[
          const SizedBox(height: 8),
          Text(
            _i18nShort(loc, AppText.ui('序列号'), 'Serial Number'),
            style: TextStyle(
              fontSize: 11,
              color: glass.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          SelectableText(
            serial.uasId.trim(),
            style: TextStyle(color: glass.textPrimary, fontSize: AgcType.bodySmall),
          ),
        ],
        if (!hasDisplayId && addr.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            loc.ridScannerDeviceAddress,
            style: TextStyle(
              fontSize: 11,
              color: glass.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          SelectableText(
            addr,
            style: TextStyle(color: glass.textPrimary, fontSize: AgcType.bodySmall),
          ),
        ],
        const SizedBox(height: 4),
        Text(
          _uaTypeLabel(loc, a.uaType),
          style: TextStyle(color: glass.textSecondary, fontSize: AgcType.bodySmall),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: _sourceBadges(
            context,
            loc,
            glass,
            Theme.of(context).colorScheme,
            a,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          loc.ridScannerDroneLocation,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: glass.textPrimary,
            fontSize: 13,
          ),
        ),
        _kv(
          loc,
          '${loc.remoteIdLatitude}:',
          _fmtMapDispLatLon(loc, a.wgs84ForMapDisplay.$1),
          glass,
        ),
        _kv(
          loc,
          '${loc.remoteIdLongitude}:',
          _fmtMapDispLatLon(loc, a.wgs84ForMapDisplay.$2),
          glass,
        ),
        _kv(
          loc,
          '${loc.ridScannerStatus}:',
          _statusLabel(loc, a.status),
          glass,
        ),
        _kv(
          loc,
          '${loc.ridScannerHeading}:',
          a.directionDeg != null
              ? '${a.directionDeg!.toStringAsFixed(0)}°'
              : loc.ridScannerUnknown,
          glass,
        ),
        _kv(
          loc,
          '${loc.ridScannerRelativeAlt}:',
          _fmtAlt(loc, a.heightM),
          glass,
        ),
        _kv(
          loc,
          '${loc.ridScannerSeaAlt}:',
          _fmtAlt(loc, a.altitudeGeoM),
          glass,
        ),
        const SizedBox(height: 14),
        Text(
          loc.ridScannerOperatorLocation,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: glass.textPrimary,
            fontSize: 13,
          ),
        ),
        _kv(
          loc,
          '${loc.remoteIdLatitude}:',
          _fmtLatLon(loc, a.operatorLatitude),
          glass,
        ),
        _kv(
          loc,
          '${loc.remoteIdLongitude}:',
          _fmtLatLon(loc, a.operatorLongitude),
          glass,
        ),
        _kv(
          loc,
          '${loc.ridScannerOpLocType}:',
          _opLocLabel(loc, a.operatorLocationType),
          glass,
        ),
        _kv(
          loc,
          '${loc.remoteIdAltitude}:',
          _fmtAlt(loc, a.operatorAltitudeGeoM),
          glass,
        ),
        if (a.operatorIdText != null && a.operatorIdText!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            loc.remoteIdOperatorId,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: glass.textPrimary,
              fontSize: 13,
            ),
          ),
          SelectableText(
            a.operatorIdText!,
            style: TextStyle(color: glass.textPrimary, fontSize: AgcType.bodySmall),
          ),
        ],
      ],
    );
  }
}

/// 主地图标记旁简要文字（完整 UAS ID / 射频地址；换行与省略由 [Text] 控制）。
String ridMapMarkerBriefLabel(AppLocalizations loc, RidDetectedAircraft a) {
  final u = a.displayUasId?.trim();
  if (u != null && u.isNotEmpty) return u;
  final d = (a.deviceKey ?? a.bssid ?? '').trim();
  if (d.isNotEmpty) return d;
  return loc.ridScannerUnknown;
}
