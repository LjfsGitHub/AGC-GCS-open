/// 任务地图航点渲染策略。
///
/// - **高性能（默认）**：完整航点 Marker + 全部线段距离/方位标签（附图 2）。
/// - **低性能模式**：圆点、无标签、采样与视野裁剪（附图 1）。
class MissionMapRenderPolicy {
  const MissionMapRenderPolicy._();

  /// Hard upper bound for the expensive widget-based waypoint markers.
  ///
  /// Dense missions use [CircleLayer] for the remaining points, so this cap
  /// applies even when every mission item is a command that normally prefers
  /// a full marker (for example, a loiter or landing point).
  static const int maxWaypointMarkerWidgets = 64;

  /// Above this count the map switches to the paint-based dense-point layer.
  static const int safeDenseWaypointThreshold = 96;

  /// 超过该数量后，普通巡航点改用 [CircleLayer]；高性能模式下不启用。
  static int denseCircleThreshold({
    required bool isMobile,
    bool lowPerformanceMode = false,
  }) {
    if (!lowPerformanceMode) {
      return safeDenseWaypointThreshold;
    }
    return isMobile ? 30 : 50;
  }

  /// 超过该数量后按当前视野裁剪；仅低性能模式。
  static int viewportCullThreshold({bool lowPerformanceMode = false}) =>
      lowPerformanceMode ? 24 : (1 << 30);

  static int lodBucket(double zoom) {
    if (zoom < 12) return 0;
    if (zoom < 14) return 1;
    if (zoom < 16) return 2;
    return 3;
  }

  /// 视野格子：平移超过约 1/4 屏后才刷新采样/裁剪（低性能 LOD）。
  static String viewCellKey({
    required double latitude,
    required double longitude,
    required double zoom,
  }) {
    final step = switch (lodBucket(zoom)) {
      0 => 0.02,
      1 => 0.006,
      2 => 0.002,
      _ => 0.0007,
    };
    final latCell = (latitude / step).round();
    final lngCell = (longitude / step).round();
    return '$latCell,$lngCell';
  }

  static int markerSampleInterval({
    required int waypointCount,
    required double zoom,
    required bool isMobile,
    bool lowPerformanceMode = false,
  }) {
    final enforceSafeMarkerBudget = waypointCount >= safeDenseWaypointThreshold;
    final minimumSafeInterval = enforceSafeMarkerBudget
        ? (waypointCount / maxWaypointMarkerWidgets).ceil()
        : 1;
    int budgeted(int interval) =>
        interval < minimumSafeInterval ? minimumSafeInterval : interval;

    if (!lowPerformanceMode) {
      // 小任务保留历史显示密度；达到安全阈值后强制遵守 Marker 预算。
      const threshold = 200;
      if (waypointCount <= threshold) return minimumSafeInterval;
      if (zoom < 12) {
        return budgeted((waypointCount / 100).ceil().clamp(10, 50));
      }
      if (zoom < 14) {
        return budgeted((waypointCount / 200).ceil().clamp(5, 20));
      }
      if (zoom < 16) {
        return budgeted((waypointCount / 400).ceil().clamp(2, 10));
      }
      return budgeted((waypointCount / 800).ceil().clamp(1, 5));
    }

    final threshold = isMobile ? 40 : 80;
    if (waypointCount <= threshold) return minimumSafeInterval;

    if (zoom < 12) {
      return budgeted((waypointCount / 60).ceil().clamp(8, 40));
    }
    if (zoom < 14) {
      return budgeted((waypointCount / 120).ceil().clamp(4, 20));
    }
    if (zoom < 16) {
      return budgeted((waypointCount / 240).ceil().clamp(2, 10));
    }
    return budgeted((waypointCount / 400).ceil().clamp(1, 4));
  }

  /// 高性能：绘制全部线段标签；低性能：一律不画。
  static bool showSegmentLabels({
    required int waypointCount,
    required double zoom,
    bool lowPerformanceMode = false,
  }) {
    return !lowPerformanceMode && waypointCount < safeDenseWaypointThreshold;
  }

  /// 盘旋半径圈和方向箭头是航线本身的一部分，航点多少、低性能模式都不隐藏。
  /// 低性能时由绘制侧减少圆周采样点数。
  static bool showLoiterDecorations({
    required int waypointCount,
    bool lowPerformanceMode = false,
  }) {
    return true;
  }

  /// 采样过滤后仍必须保留的 [waypointItems] 下标（用户标号 1、2 与末点）。
  static void applyMandatoryWaypointSampleIndices(
    Set<int> indices,
    int waypointCount,
  ) {
    if (waypointCount <= 0) return;
    indices.add(0);
    if (waypointCount >= 2) indices.add(1);
    indices.add(waypointCount - 1);
  }

  /// 起飞/降落/返航/盘旋等必须保留完整 Marker（含序号或专用图标）。
  static bool keepFullWaypointMarker(int command) {
    switch (command) {
      case 17:
      case 18:
      case 19:
      case 20:
      case 21:
      case 22:
      case 31:
      case 84:
      case 85:
      case 93:
      case 189: // DO_LAND_START：降落段起点标记必须始终可见/可拖（工单#30）
        return true;
      default:
        return false;
    }
  }

  static bool shouldViewportCull(
    int waypointCount, {
    bool lowPerformanceMode = false,
  }) {
    if (!lowPerformanceMode) return false;
    return waypointCount >= viewportCullThreshold(lowPerformanceMode: true);
  }

  static bool useCircleDots({
    required int waypointCount,
    required bool isMobile,
    bool lowPerformanceMode = false,
  }) {
    if (waypointCount >= safeDenseWaypointThreshold) return true;
    if (!lowPerformanceMode) return false;
    return waypointCount >=
        denseCircleThreshold(
          isMobile: isMobile,
          lowPerformanceMode: true,
        );
  }

  /// 低性能模式下跳过过短线段标签；高性能始终绘制。
  static bool skipSegmentLabelForScreenLength(
    double screenLenPx, {
    bool lowPerformanceMode = false,
  }) =>
      lowPerformanceMode && screenLenPx < 72;

  static bool pointInPaddedBounds({
    required double latitude,
    required double longitude,
    required double south,
    required double north,
    required double west,
    required double east,
    double padFactor = 0.25,
  }) {
    final latPad = (north - south) * padFactor;
    final lngPad = (east - west) * padFactor;
    return latitude >= south - latPad &&
        latitude <= north + latPad &&
        longitude >= west - lngPad &&
        longitude <= east + lngPad;
  }
}
