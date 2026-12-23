import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../utils/coordinate_converter.dart';
import 'custom_alert.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

/// 构造外部地图 URI（坐标已是国内地图用的 GCJ-02）。
///
/// 优先高德 `viewMap`/`navi` 钉到精确点，避免 `viewReGeo` 吸附到附近 POI。
List<Uri> buildExternalMapUris({
  required double latitudeGcj02,
  required double longitudeGcj02,
  required String label,
}) {
  final lat = latitudeGcj02.toStringAsFixed(6);
  final lon = longitudeGcj02.toStringAsFixed(6);
  final name = Uri.encodeComponent(label);
  return [
    Uri.parse(
      'androidamap://viewMap?sourceApplication=AGC&poiname=$name&lat=$lat&lon=$lon&dev=0',
    ),
    Uri.parse(
      'androidamap://navi?sourceApplication=AGC&poiname=$name&lat=$lat&lon=$lon&dev=0&style=2',
    ),
    Uri.parse(
      'iosamap://viewMap?sourceApplication=AGC&poiname=$name&lat=$lat&lon=$lon&dev=0',
    ),
    Uri.parse(
      'iosamap://navi?sourceApplication=AGC&poiname=$name&lat=$lat&lon=$lon&dev=0&style=2',
    ),
    Uri.parse(
      'baidumap://map/marker?location=$lat,$lon&title=$name&coord_type=gcj02&src=AGC',
    ),
    Uri.parse('geo:$lat,$lon?q=$lat,$lon($name)'),
    Uri.parse(
      'https://uri.amap.com/marker?position=$lon,$lat&name=$name&coordinate=gaode&callnative=1',
    ),
    Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lon'),
    Uri.parse(
      'https://www.openstreetmap.org/?mlat=$lat&mlon=$lon#map=18/$lat/$lon',
    ),
  ];
}

/// 打开外部地图 App 导航到 WGS84 坐标（国内先转 GCJ-02）。
Future<void> openCoordinateInMapApp(
  BuildContext context, {
  required double latitudeWgs84,
  required double longitudeWgs84,
  String? label,
}) async {
  final localizations = AppLocalizations.of(context)!;
  final gcj = CoordinateConverter.wgs84ToGcj02(longitudeWgs84, latitudeWgs84);
  final name = label ?? localizations.dtu4gNavigateTarget;
  final candidates = buildExternalMapUris(
    latitudeGcj02: gcj.latitude,
    longitudeGcj02: gcj.longitude,
    label: name,
  );

  for (final uri in candidates) {
    try {
      if (await canLaunchUrl(uri)) {
        final launched =
            await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (launched) return;
      }
    } catch (_) {}
  }

  await Clipboard.setData(
    ClipboardData(
      text:
          '${latitudeWgs84.toStringAsFixed(6)},${longitudeWgs84.toStringAsFixed(6)}',
    ),
  );
  if (!context.mounted) return;
  CustomAlert.showError(
    context,
    localizations.dtu4gNavigateFallbackCopied,
    duration: const Duration(seconds: 3),
  );
}

Future<void> copyCoordinateToClipboard(
  double latitudeWgs84,
  double longitudeWgs84,
) async {
  await Clipboard.setData(
    ClipboardData(
      text:
          '${latitudeWgs84.toStringAsFixed(6)},${longitudeWgs84.toStringAsFixed(6)}',
    ),
  );
}
