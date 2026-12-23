class InavMissionInfo {
  final int maxWaypoints;
  final int validMission;
  final int busyPoints;

  const InavMissionInfo(
      {required this.maxWaypoints,
      required this.validMission,
      required this.busyPoints});
}

/// 航点动作类型（官方 `js/mwnp.js:6-15 MWNP.WPTYPE`）。
///
/// 数值直接进 MSP 载荷，顺序不能改。官方航点编辑下拉里只放
/// WAYPOINT / POSHOLD_TIME / SET_POI / LAND 四项（`mission_control.html:443-451`），
/// 其余类型（JUMP / SET_HEAD / RTH）只作为「附加选项」出现在选项表里。
class InavWpType {
  static const int waypoint = 1;
  static const int posHoldUnlim = 2;
  static const int posHoldTime = 3;
  static const int rth = 4;
  static const int setPoi = 5;
  static const int jump = 6;
  static const int setHead = 7;
  static const int land = 8;
}

/// 航点 P3 的位定义（官方 `js/mwnp.js:17-23 MWNP.P3`）。
class InavWpP3 {
  /// 0 = 相对家高度，1 = 绝对海拔（AMSL）。
  static const int altType = 0;
  static const int userAction1 = 1;
  static const int userAction2 = 2;
  static const int userAction3 = 3;
  static const int userAction4 = 4;
}

class InavWaypoint {
  final int number; // 1..N
  final int action; // MWNP.WPTYPE
  final int latE7;
  final int lonE7;
  final int altCm;
  final int p1;
  final int p2;
  final int p3;
  final int endMission;

  const InavWaypoint({
    required this.number,
    required this.action,
    required this.latE7,
    required this.lonE7,
    required this.altCm,
    required this.p1,
    required this.p2,
    required this.p3,
    required this.endMission,
  });

  double get latDeg => latE7 / 10000000.0;
  double get lonDeg => lonE7 / 10000000.0;

  /// 官方 `missionControlTab.isBitSet(P3Value, bit)`（`mission_control.js:2830-2837`）。
  bool p3Has(int bit) => (p3 & (1 << bit)) != 0;

  /// 官方 `missionControlTab.setBit(...)`（同文件 3245-3300 的 4 个用户动作勾选框）。
  InavWaypoint withP3Bit(int bit, bool on) =>
      copyWith(p3: on ? (p3 | (1 << bit)) : (p3 & ~(1 << bit)));

  InavWaypoint copyWith({
    int? number,
    int? action,
    int? latE7,
    int? lonE7,
    int? altCm,
    int? p1,
    int? p2,
    int? p3,
    int? endMission,
  }) {
    return InavWaypoint(
      number: number ?? this.number,
      action: action ?? this.action,
      latE7: latE7 ?? this.latE7,
      lonE7: lonE7 ?? this.lonE7,
      altCm: altCm ?? this.altCm,
      p1: p1 ?? this.p1,
      p2: p2 ?? this.p2,
      p3: p3 ?? this.p3,
      endMission: endMission ?? this.endMission,
    );
  }
}

/// 「航点选项」行 = 一个附加点（JUMP / SET_HEAD / RTH）在父点下的视图。
///
/// 官方不把 attached 信息存在 MSP 载荷里，而是 `update()` 时按**顺序**推导：
/// 紧跟在一个普通航点后面的 JUMP/SET_HEAD/RTH 属于该父点，`attachedNumber`
/// 是在父点下的 0 基序号（`js/waypointCollection.js:170-200`）。
/// 我方同样按顺序派生，不额外存字段，避免插入/删除后两份状态不同步。
class InavWpOption {
  final InavWaypoint waypoint;

  /// 在父点下的序号（官方 `attachedNumber`，0 基；显示时 +1）。
  final int index;

  const InavWpOption({required this.waypoint, required this.index});
}

/// Safehome（备用返航点）。
///
/// 对应固件 `navigation/navigation.h:47` 的 `navSafeHome_t`
/// （`enabled + lat + lon`）与命令
/// `MSP2_INAV_SAFEHOME(0x2038)` / `MSP2_INAV_SET_SAFEHOME(0x2039)`。
/// 载荷读写都是 10 字节：`[0]=编号 [1]=启用 [2..5]=lat(E7) [6..9]=lon(E7)`。
/// 官方固定读/写满 `MAX_SAFE_HOMES = 8` 个槽位，飞控不会因为空槽返回短包，
/// 所以「空槽」只能靠 `enabled == 0 && lat == 0 && lon == 0` 判断。
class InavSafehome {
  final int index;
  final bool enabled;
  final int latE7;
  final int lonE7;

  const InavSafehome({
    required this.index,
    required this.enabled,
    required this.latE7,
    required this.lonE7,
  });

  double get latDeg => latE7 / 10000000.0;
  double get lonDeg => lonE7 / 10000000.0;

  /// 官方 `configurator` 里「这个槽位有没有点」的判据：没启用且坐标全 0。
  bool get isBlank => !enabled && latE7 == 0 && lonE7 == 0;

  InavSafehome copyWith({bool? enabled, int? latE7, int? lonE7}) => InavSafehome(
        index: index,
        enabled: enabled ?? this.enabled,
        latE7: latE7 ?? this.latE7,
        lonE7: lonE7 ?? this.lonE7,
      );
}

/// 固件容量上限（`navigation/navigation.h:47`、`target/common.h:455`）。
class InavMissionLimits {
  static const int maxSafehomes = 8;
  static const int maxGeozones = 63;
  static const int maxGeozoneVertices = 126;

  /// `MAX_FW_LAND_APPOACH_SETTINGS = MAX_SAFE_HOMES + 9`（navigation.h:71）。
  static const int maxFwApproaches = maxSafehomes + 9;
}

/// 固定翼自动进场（FW Approach）。
///
/// 数据结构见固件 `MSP2_INAV_FW_APPROACH(0x204A)` /
/// `MSP2_INAV_SET_FW_APPROACH(0x204B)`：
/// 读写都是 15 字节
/// `[0]=编号 [1..4]=进场高度 [5..8]=降落高度 [9]=进场方向
///  [10..11]=降落航向 1 [12..13]=降落航向 2 [14]=海拔基准`。
/// 进场方向只有 LEFT/RIGHT 两个值（`fwAutolandApproachDirection_e`）。
class InavFwApproach {
  final int index;
  final int approachAltitude;
  final int landAltitude;
  final int direction;
  final int heading1;
  final int heading2;
  final int seaLevelRef;

  const InavFwApproach({
    required this.index,
    required this.approachAltitude,
    required this.landAltitude,
    required this.direction,
    required this.heading1,
    required this.heading2,
    required this.seaLevelRef,
  });

  /// 全 0 表示这个槽位没用过（固件不会清空，只能靠值判断）。
  bool get isBlank =>
      approachAltitude == 0 &&
      landAltitude == 0 &&
      direction == 0 &&
      heading1 == 0 &&
      heading2 == 0;

  InavFwApproach copyWith({
    int? index,
    int? approachAltitude,
    int? landAltitude,
    int? direction,
    int? heading1,
    int? heading2,
    int? seaLevelRef,
  }) =>
      InavFwApproach(
        index: index ?? this.index,
        approachAltitude: approachAltitude ?? this.approachAltitude,
        landAltitude: landAltitude ?? this.landAltitude,
        direction: direction ?? this.direction,
        heading1: heading1 ?? this.heading1,
        heading2: heading2 ?? this.heading2,
        seaLevelRef: seaLevelRef ?? this.seaLevelRef,
      );
}

/// 进场方向（`fwAutolandApproachDirection_e`）。
class InavFwApproachDirection {
  static const int left = 0;
  static const int right = 1;
}

/// 围栏形状（官方 `js/geozone.js` `GeozoneShapes`，值直接写进飞控）。
class InavGeozoneShape {
  static const int circular = 0;
  static const int polygon = 1;
}

/// 围栏类型（官方 `GeozoneType`）。
class InavGeozoneType {
  static const int exclusive = 0;
  static const int inclusive = 1;
}

/// 触界动作（官方 `GeozoneFenceAction`）。
class InavGeozoneFenceAction {
  static const int none = 0;
  static const int avoid = 1;
  static const int posHold = 2;
  static const int rth = 3;
}

class InavGeozoneVertex {
  final int number;
  final int latE7;
  final int lonE7;

  const InavGeozoneVertex({
    required this.number,
    required this.latE7,
    required this.lonE7,
  });

  double get latDeg => latE7 / 10000000.0;
  double get lonDeg => lonE7 / 10000000.0;

  InavGeozoneVertex copyWith({int? number, int? latE7, int? lonE7}) =>
      InavGeozoneVertex(
        number: number ?? this.number,
        latE7: latE7 ?? this.latE7,
        lonE7: lonE7 ?? this.lonE7,
      );
}

/// Geozone（地理围栏）。
///
/// 读：`MSP2_INAV_GEOZONE(0x2210)` 载荷
/// `[0]=编号 [1]=type [2]=shape [3..6]=minAlt(u32) [7..10]=maxAlt(u32)
///  [11]=海拔基准 [12]=fenceAction [13]=顶点数`；
/// 圆形围栏的半径不在 zone 载荷里，而是存在**顶点 0** 的第 10..13 字节
/// （见固件 `MSP2_INAV_SET_GEOZONE_VERTEX`：圆形的 `vertexId+1` 被当作半径写入）。
class InavGeozone {
  final int index;
  final int type;
  final int shape;
  final int minAltitude;
  final int maxAltitude;
  final int seaLevelRef;
  final int fenceAction;
  final List<InavGeozoneVertex> vertices;
  final int radius;

  const InavGeozone({
    required this.index,
    required this.type,
    required this.shape,
    required this.minAltitude,
    required this.maxAltitude,
    required this.seaLevelRef,
    required this.fenceAction,
    required this.vertices,
    required this.radius,
  });

  bool get isCircular => shape == InavGeozoneShape.circular;
  int get vertexCount => vertices.length;

  InavGeozone copyWith({
    int? index,
    int? type,
    int? shape,
    int? minAltitude,
    int? maxAltitude,
    int? seaLevelRef,
    int? fenceAction,
    List<InavGeozoneVertex>? vertices,
    int? radius,
  }) =>
      InavGeozone(
        index: index ?? this.index,
        type: type ?? this.type,
        shape: shape ?? this.shape,
        minAltitude: minAltitude ?? this.minAltitude,
        maxAltitude: maxAltitude ?? this.maxAltitude,
        seaLevelRef: seaLevelRef ?? this.seaLevelRef,
        fenceAction: fenceAction ?? this.fenceAction,
        vertices: vertices ?? this.vertices,
        radius: radius ?? this.radius,
      );
}
