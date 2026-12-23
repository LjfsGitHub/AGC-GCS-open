import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../providers/telemetry_provider.dart';
import '../services/dtu_gps_service.dart';
import 'map_navigation.dart';
import '../utils/app_text.dart';

bool isValidAircraftCoord(double lat, double lon) {
  if (lat.abs() < 1e-6 && lon.abs() < 1e-6) return false;
  if (lat < -90 || lat > 90 || lon < -180 || lon > 180) return false;
  return true;
}

/// 解析手动输入的经纬度：兼容全角数字、中文句号、逗号小数点。
double? parseManualAircraftCoord(String raw) {
  final normalized = raw.trim().runes.map((rune) {
    final ch = String.fromCharCode(rune);
    const fullwidth = '０１２３４５６７８９．－＋';
    const halfwidth = '0123456789.-+';
    final index = fullwidth.indexOf(ch);
    if (index >= 0) return halfwidth[index];
    if (ch == '。' || ch == '，' || ch == ',') return '.';
    if (ch == ' ' || ch == '\u00A0') return '';
    return ch;
  }).join();
  if (normalized.isEmpty) return null;
  return double.tryParse(normalized);
}

String _localText(BuildContext context,
    {required String zh, required String en}) {
  final code = Localizations.localeOf(context).languageCode;
  return code.startsWith('zh') ? zh : en;
}

/// 首页飞机图标：优先用遥测/4G 缓存坐标直接打开外部地图，否则进入找飞机页。
Future<void> hubOpenFindAircraftNavigation(BuildContext context) async {
  final provider = context.read<TelemetryProvider>();

  if (provider.isConnected) {
    final t = provider.telemetryData;
    if (isValidAircraftCoord(t.latitude, t.longitude)) {
      await openCoordinateInMapApp(
        context,
        latitudeWgs84: t.latitude,
        longitudeWgs84: t.longitude,
        label: _localText(context, zh: AppText.tr('飞机位置', 'Aircraft position'), en: 'Aircraft location'),
      );
      return;
    }
  }

  final cached = DtuGpsService().fixNotifier.value;
  if (cached != null && isValidAircraftCoord(cached.lat, cached.lon)) {
    await openCoordinateInMapApp(
      context,
      latitudeWgs84: cached.lat,
      longitudeWgs84: cached.lon,
      label: _localText(context, zh: AppText.tr('飞机位置', 'Aircraft position'), en: 'Aircraft location'),
    );
    return;
  }

  if (!context.mounted) return;
  context.push('/find-aircraft');
}
