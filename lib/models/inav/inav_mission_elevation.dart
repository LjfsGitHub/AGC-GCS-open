import 'dart:math' as math;

/// 地形高程采样的加载状态。
///
/// 官方在 `plotElevation()` 里直接 `fetch` 一次，失败时 `catch` 后整条地形线消失
/// （`mission_control.js:4850-4856`）。我方走本地 SRTM 缓存，可能「部分点没有」，
/// 所以单独建一个状态给界面显示提示，而不是静默丢线。
enum InavTerrainState {
  /// 还没开始取（未打开剖面或任务为空）。
  idle,

  /// 正在采样。
  loading,

  /// 取到了至少一半的点。
  ready,

  /// 取不到（无 DEM 缓存/无网络），只画任务高度线。
  unavailable,
}

/// 高程剖面数据（官方 `mission_control.js:4663-4860 plotElevation()`）。
///
/// 官方用 Chart.js 画两条线：
/// - `WGS84 elevation`：地形高程（`api.opentopodata.org/v1/aster30m` 采样）；
/// - `Mission altitude`：任务高度（`altPoint2measure[i]/100 + HOME.getAlt()*(1-ref)`，
///   即相对高度要加上起飞点海拔、绝对高度直接用）。
///
/// x 轴是**累计航程**（米）。任务高度线的 x 用逐段累计距离
/// （`lengthMission.map((x,i)=>x)`），地形线的 x 用等分采样
/// （`x_elevation[i] = i*totalDistance/samples`）。
///
/// 官方 y 轴范围 = `floor(min-10) .. ceil(max+10)`（两条线一起取极值）。
class InavElevationProfile {
  /// 任务高度线的 x（累计距离，米）。
  final List<double> distances;

  /// 任务高度线的 y（米，已折算到海拔或相对起飞点）。
  final List<double> altitudes;

  /// 地形高程采样值（米）；取不到的点为 null。
  ///
  /// 官方采样点数 `samples+1` 均匀铺在 `0..totalDistance` 上（`plotElevation` 的
  /// `x_elevation`），因此这里只存 y，x 由 [terrainDistanceAt] 现算。
  final List<double?> terrain;

  /// 多任务时显示在标题里的任务号（官方 `chartTitle = 'Mission' + n + ' Elevation Profile'`），
  /// 单任务/全部显示时为 0。
  final int missionNumber;

  const InavElevationProfile({
    required this.distances,
    required this.altitudes,
    this.terrain = const <double?>[],
    this.missionNumber = 0,
  });

  static const InavElevationProfile empty =
      InavElevationProfile(distances: [], altitudes: []);

  bool get isEmpty => altitudes.isEmpty;

  double get totalDistanceM => distances.isEmpty ? 0 : distances.last;

  /// 地形线第 [i] 个采样点的 x（等分）。
  double terrainDistanceAt(int i) {
    if (terrain.length <= 1) return 0;
    return i * totalDistanceM / (terrain.length - 1);
  }

  /// 官方 y 轴下限：`Math.floor(-10 + min(...))`。
  double get yMin {
    var min = double.infinity;
    for (final v in altitudes) {
      min = math.min(min, v);
    }
    for (final v in terrain) {
      if (v != null) min = math.min(min, v);
    }
    if (!min.isFinite) return 0;
    return (-10 + min).floorToDouble();
  }

  /// 官方 y 轴上限：`Math.ceil(10 + max(...))`。
  double get yMax {
    var max = double.negativeInfinity;
    for (final v in altitudes) {
      max = math.max(max, v);
    }
    for (final v in terrain) {
      if (v != null) max = math.max(max, v);
    }
    if (!max.isFinite) return 100;
    // 全是同一个值时给一点高度，否则折线贴边看不出东西。
    if ((max + 10).ceilToDouble() <= (yMin - 1)) return yMin + 20;
    return (10 + max).ceilToDouble();
  }

  /// 官方标题：`'Mission' + (' ' + n) + ' Elevation Profile'`。
  String get title =>
      'Mission${missionNumber > 0 ? ' $missionNumber' : ''} Elevation Profile';

  InavElevationProfile withTerrain(List<double?> terrain) => InavElevationProfile(
        distances: distances,
        altitudes: altitudes,
        terrain: terrain,
        missionNumber: missionNumber,
      );
}
