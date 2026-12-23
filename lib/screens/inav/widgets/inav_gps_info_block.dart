import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/inav/inav_setup_models.dart';
import 'inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// GPS 页「GPS 状态」表，对齐官方 `tabs/gps.html:107-136` 的 `table.cf_table`
/// 与 `tabs/gps.js:476-486` 的 `update_gps_ui()`：
///
/// | 官方 td | 官方写法 |
/// |---|---|
/// | `.fix` | `gpsFixNone` / `gpsFix2D` / `gpsFix3D`（后两者是带 class 的 span） |
/// | `.alt` | `FC.GPS_DATA.alt + ' m'`（原值是 cm，官方直接当 m 印，见 D-28） |
/// | `.lat` / `.lon` | `(lat / 1e7).toFixed(4) + ' deg'` |
/// | `.speed` | `FC.GPS_DATA.speed + ' cm/s'`（协议原值，不换算） |
/// | `.sats` | `numSat` |
/// | `.distToHome` | `FC.GPS_DATA.distanceToHome + ' m'`（米，`fc_msp.c:1056`） |
class InavGpsInfoBlock extends StatelessWidget {
  final InavRawGps? gps;
  final InavCompGps? compGps;

  const InavGpsInfoBlock({super.key, this.gps, this.compGps});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (gps == null) {
      return Padding(
        padding: const EdgeInsets.all(10),
        child: Text(l10n.inavGpsWaiting,
            style: const TextStyle(
                color: InavWebColors.textSecondary, fontSize: 13)),
      );
    }

    final g = gps!;
    // 行序按官方 DOM：定位类型 / 高度 / 纬度 / 经度 / 速度 / 卫星数 / 离家距离。
    // 无定位时官方印 0.0000 deg（默认值），我方给 '-' —— 见 `docs/inav_deferred.md` D-29。
    return Table(
      columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth(1)},
      children: [
        _rowWidget(l10n.inavGpsFixType, InavGpsFixBadge(fixType: g.fixType)),
        _row(l10n.inavGpsAlt,
            g.fixType > 0 ? '${g.altM.toStringAsFixed(1)} m' : '-'),
        _row(l10n.inavGpsLat,
            g.fixType > 0 ? '${g.latDeg.toStringAsFixed(4)} deg' : '-'),
        _row(l10n.inavGpsLon,
            g.fixType > 0 ? '${g.lonDeg.toStringAsFixed(4)} deg' : '-'),
        _row(l10n.inavGpsSpeed,
            g.fixType > 0 ? '${g.speedCmS} cm/s' : '-'),
        _row(l10n.inavGpsSatCount, '${g.numSat}'),
        if (compGps != null)
          _row(l10n.inavGpsDistanceToHome, '${compGps!.distanceToHomeM} m'),
      ],
    );
  }

  TableRow _row(String label, String value) =>
      _rowWidget(label, Text(value, style: _valueStyle));

  TableRow _rowWidget(String label, Widget value) {
    return TableRow(
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 16, bottom: 8),
          child: Text(label,
              style: const TextStyle(
                  color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall)),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Align(alignment: Alignment.centerLeft, child: value),
        ),
      ],
    );
  }
}

/// GPS 页「GPS 统计」表，对齐官方 `tabs/gps.html:143-174` + `gps.js:493-499`：
/// HDOP / EPH / EPV / 更新时间 / 所有信息 / 错误 / 超时，标签取官方
/// `locale/zh_CN/messages.json:2219-2262` 的 `gpsHDOP` / `gpsEPH` / `gpsEPV` /
/// `gpsMessageRate` / `gpsTotalMessages` / `gpsErrors` / `gpsTimeouts`。
class InavGpsStatsBlock extends StatelessWidget {
  final InavGpsStatistics stats;

  const InavGpsStatsBlock({super.key, required this.stats});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Table(
      columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth(1)},
      children: [
        // hdop/eph/epv 在固件里是「厘米/0.01」量级（`fc_msp.c:1087` 起原样输出），
        // 官方 `gps.js:497-499` 除以 100 后再显示两位小数，这里对齐，
        // 否则会看到 hdop=120 这种怪值。
        _row(l10n.inavGpsHdop, (stats.hdop / 100).toStringAsFixed(2)),
        _row(l10n.inavGpsEph, '${(stats.eph / 100).toStringAsFixed(2)} m'),
        _row(l10n.inavGpsEpv, '${(stats.epv / 100).toStringAsFixed(2)} m'),
        _row(l10n.inavGpsMessageRate,
            '${stats.messageRateHz.toStringAsFixed(1)} Hz'),
        _row(l10n.inavGpsTotalMessages, stats.packetCount.toString()),
        _row(l10n.inavGpsErrors, stats.errors.toString()),
        _row(l10n.inavGpsTimeouts, stats.timeouts.toString()),
      ],
    );
  }

  TableRow _row(String label, String value) {
    return TableRow(
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 16, bottom: 8),
          child: Text(label,
              style: const TextStyle(
                  color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall)),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(value, style: _valueStyle),
        ),
      ],
    );
  }
}

const _valueStyle = TextStyle(
    color: InavWebColors.textPrimary,
    fontSize: 13,
    fontWeight: FontWeight.w500);

/// 定位类型徽标。官方 `locale/*/messages.json` 里 `gpsFix2D` / `gpsFix3D` 是带
/// class 的 `<span>`，样式在 `src/css/main.css:1848-1864`：3D 底 `#56ac1d`、
/// 2D 底 `#bcbf10`，白字 10px、`padding: 2px 5px`、圆角 3。
/// `gpsFixNone` 在官方没有对应 CSS 类，就是一段纯文本。
class InavGpsFixBadge extends StatelessWidget {
  final int fixType;
  const InavGpsFixBadge({super.key, required this.fixType});

  static const Color fix3dColor = Color(0xFF56AC1D);
  static const Color fix2dColor = Color(0xFFBCBF10);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (fixType >= 2) {
      return _badge(l10n.inavGpsFix3d, fix3dColor);
    }
    if (fixType >= 1) {
      return _badge(l10n.inavGpsFix2d, fix2dColor);
    }
    if (fixType == 0) {
      return Text(l10n.inavGpsFixNone, style: _valueStyle);
    }
    return Text(l10n.inavGpsUnknown('$fixType'), style: _valueStyle);
  }

  Widget _badge(String text, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(text,
          style: const TextStyle(
              color: Colors.white, fontSize: AgcType.micro, fontWeight: FontWeight.w600)),
    );
  }
}
