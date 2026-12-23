import '../l10n/app_localizations.dart';
import '../models/mission_item.dart';

/// 任务航点高度在界面上的展示（与 MAVLink frame 一致，非遥测「高度设置」）。
class MissionItemAltitudeDisplay {
  MissionItemAltitudeDisplay._();

  /// frame 3/6/10：相对；frame 0：AMSL（HOME seq=0）。
  static bool isRelativeFrame(int frame) =>
      frame == 3 || frame == 6 || frame == 10;

  static bool isAbsoluteFrame(int frame) => frame == 0;

  static bool isTerrainFrame(int frame) => frame == 10;

  static String labelFor(
    AppLocalizations l10n, {
    required int frame,
    bool isHome = false,
  }) {
    if (isHome || isAbsoluteFrame(frame)) return l10n.absoluteAltitude;
    if (isTerrainFrame(frame)) return l10n.terrainAltitudeM;
    return l10n.relativeAltitude;
  }

  /// 航点列表行：`相对高度: 80.0m (≈163m 绝对高度)`（frame=3 且已知 HOME 海拔时附参考）。
  static String listRowText(
    MissionItem item,
    AppLocalizations l10n, {
    double? homeAltitudeMsl,
  }) {
    final alt = item.altitude;
    final label = labelFor(l10n, frame: item.frame, isHome: item.seq == 0);
    final base = '$label: ${alt.toStringAsFixed(1)}m';
    if (item.seq != 0 &&
        isRelativeFrame(item.frame) &&
        !isTerrainFrame(item.frame) &&
        homeAltitudeMsl != null &&
        homeAltitudeMsl.abs() > 0.01) {
      final msl = alt + homeAltitudeMsl;
      return '$base (≈${msl.toStringAsFixed(0)}m ${l10n.absoluteAltitude})';
    }
    return base;
  }
}
