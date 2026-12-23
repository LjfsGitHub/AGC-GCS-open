import 'dart:math' as math;
import 'dart:ui' as ui;
import '../../models/telemetry_data.dart';
import '../../providers/telemetry_provider.dart';
import '../guided_move_service.dart';
import '../voice_service.dart';
import 'voice_command_parser.dart';
import '../../utils/app_text.dart';

/// 下行问答：从遥测拼简短 TTS 文案。
class VoiceQueryHandler {
  VoiceQueryHandler._();
  static final VoiceQueryHandler instance = VoiceQueryHandler._();

  final VoiceService _voice = VoiceService();

  bool _isZh() {
    final lang = ui.PlatformDispatcher.instance.locale.languageCode;
    return lang.startsWith('zh');
  }

  Future<void> answer(
      ParsedVoiceInput input, TelemetryProvider provider) async {
    if (!_voice.isInitialized) {
      await _voice.init();
    }
    final t = provider.telemetryData;
    final zh = _isZh();
    String msg;
    switch (input.queryType) {
      case VoiceQueryType.battery:
        msg = zh
            ? '${AppText.ui('电压')}${t.voltage.toStringAsFixed(1)}${AppText.ui('伏')}${t.batteryRemaining > 0 ? '，剩余电量约${t.batteryRemaining}百分之' : ''}'
            : 'Voltage ${t.voltage.toStringAsFixed(1)} volts${t.batteryRemaining > 0 ? ', about ${t.batteryRemaining} percent remaining' : ''}';
        break;
      case VoiceQueryType.flightMode:
        msg = zh ? '当前模式${t.flightMode}' : 'Flight mode ${t.flightMode}';
        break;
      case VoiceQueryType.altitude:
        msg = zh
            ? '${AppText.ui('相对高度约')}${t.relativeAltitudeM.toStringAsFixed(0)}${AppText.ui('米，海拔约')}${t.altitudeM.toStringAsFixed(0)}${AppText.ui('米')}'
            : 'Relative altitude about ${t.relativeAltitudeM.toStringAsFixed(0)} meters, AMSL about ${t.altitudeM.toStringAsFixed(0)}';
        break;
      case VoiceQueryType.speed:
        msg = zh
            ? '${AppText.ui('地速约')}${t.speedKmh.toStringAsFixed(1)}${AppText.ui('公里每小时，空速约')}${t.airSpeedKmh.toStringAsFixed(1)}${AppText.ui('公里每小时')}'
            : 'Ground speed about ${t.speedKmh.toStringAsFixed(1)} km/h, airspeed about ${t.airSpeedKmh.toStringAsFixed(1)} km/h';
        break;
      case VoiceQueryType.gps:
        msg = zh
            ? '${AppText.ui('GPS定位类型')}${t}${AppText.ui('.gpsFixType，可见卫星')}${t.satellitesVisible}${AppText.ui('颗')}'
            : 'GPS fix $t.gpsFixType, ${t.satellitesVisible} satellites';
        break;
      case VoiceQueryType.armed:
        msg = zh
            ? (t.isArmed ? '已解锁' : AppText.ui('未解锁'))
            : (t.isArmed ? 'Armed' : 'Disarmed');
        break;
      case VoiceQueryType.link:
        msg = zh
            ? '${AppText.ui('链路质量约')}${t.linkQualityGcs}${AppText.ui('百分之')}'
            : 'Link quality about ${t.linkQualityGcs} percent';
        break;
      case VoiceQueryType.summary:
        msg = _summary(t, zh);
        break;
      case VoiceQueryType.heading:
        final deg = t.yaw * 180.0 / math.pi;
        var hn = deg % 360.0;
        if (hn < 0) hn += 360.0;
        msg = zh
            ? '${AppText.ui('机头约')}${hn.toStringAsFixed(0)}${AppText.ui('度')}'
            : 'Heading about ${hn.toStringAsFixed(0)} degrees';
        break;
      case VoiceQueryType.distanceHome:
        final home = provider.lastTelemetryHomePosition;
        double? hLat = home?.lat;
        double? hLon = home?.lon;
        if (hLat == null ||
            hLon == null ||
            (hLat.abs() < 1e-9 && hLon.abs() < 1e-9)) {
          final mh = provider.missionPlanningHome;
          hLat = mh.$1;
          hLon = mh.$2;
        }
        if (hLat == null ||
            hLon == null ||
            (hLat.abs() < 1e-9 && hLon.abs() < 1e-9) ||
            (t.latitude.abs() < 1e-6 && t.longitude.abs() < 1e-6)) {
          msg = zh ? '暂无返航点或当前位置，无法计算距离' : 'Home or position unavailable';
        } else {
          final d = GuidedMoveService.distanceMeters(
            t.latitude,
            t.longitude,
            hLat,
            hLon,
          );
          msg = zh
              ? '${AppText.ui('距返航点约')}${d.toStringAsFixed(0)}${AppText.ui('米')}'
              : 'About ${d.toStringAsFixed(0)} meters from home';
        }
        break;
      default:
        msg = zh ? '无法回答该问题' : 'Cannot answer';
    }
    await _voice.speak(msg, priority: true);
  }

  String _summary(TelemetryData t, bool zh) {
    if (zh) {
      return '${AppText.ui('模式')}${t.flightMode}${'，'}${t.isArmed ? '已解锁' : '未解锁'}${'，'}' +
          '${AppText.ui('相对高度')}${t.relativeAltitudeM.toStringAsFixed(0)}${AppText.ui('米，')}' +
          '${AppText.ui('地速')}${t.speedKmh.toStringAsFixed(0)}${AppText.ui('公里每小时，')}' +
          '${AppText.ui('电压')}${t.voltage.toStringAsFixed(1)}${AppText.ui('伏')}';
    }
    return '${t.flightMode}, ${t.isArmed ? 'armed' : 'disarmed'}, '
        'rel alt ${t.relativeAltitudeM.toStringAsFixed(0)} m, '
        'ground speed ${t.speedKmh.toStringAsFixed(0)} km/h, '
        '${t.voltage.toStringAsFixed(1)} V';
  }
}
