import 'inav_mission_models.dart';

/// 任务段末标记。固件只在收到 `flag == 0xA5` 时把 `waypointListValid` 置真
/// （`navigation.c:5542`，官方 `js/waypoint.js` 的 `endMission` 字段、
/// `js/msp/MSPHelper.js` 载荷第 21 字节）。
///
/// 「多任务」不是单独的 MSP 命令，而是**同一条航点流里用这个标记分段**：
/// 每段最后一个航点的 `endMission = 0xA5`，段数 = 标记数
/// （官方 `mission_control.js:1340-1355`：`missions += element.getEndMission() == 0xA5 ? 1 : 0`）。
const int kInavMissionEndFlag = 0xA5;

/// 多任务段数上限（官方 `mission_control.js:592` `maxMultimissionCount = 9`）。
const int kInavMaxMissionCount = 9;

/// 按段末标记把整条航点流切成若干任务段。
///
/// 官方 `mission_control.js:1418-1450 editMultimission()` 的做法是
/// 「找到第 N 个 0xA5 就截断」，这里用等价的一次扫描实现。
///
/// - 没有标记 → 只有一段（单任务，最常见）；
/// - 末尾有残留航点（数据里最后一个标记不在末尾）→ 也作为一段，
///   否则这些航点会凭空消失（官方这种情况下同样把它们当成下一段显示）；
/// - 空列表 → 返回空列表（不是「一段空任务」）。
List<List<InavWaypoint>> inavSplitMissions(List<InavWaypoint> waypoints) {
  if (waypoints.isEmpty) return const <List<InavWaypoint>>[];
  final out = <List<InavWaypoint>>[];
  var current = <InavWaypoint>[];
  for (final wp in waypoints) {
    current.add(wp);
    if (wp.endMission == kInavMissionEndFlag) {
      out.add(current);
      current = <InavWaypoint>[];
    }
  }
  if (current.isNotEmpty) out.add(current);
  return out;
}

/// 给一段任务重新编号 1..k 并打/清段末标记。
///
/// 官方在两处做同样的事：`updateAllMultimission()` 把 MM 仓库整体
/// `element.setNumber(i)` 重排（`mission_control.js:1379-1384`），
/// `editMultimission()` 把单段写回地图时 `mission.get()[i].setNumber(i)`
/// （`:1436-1440`）。**单任务**时也必须给最后一点打 0xA5，否则固件不认任务。
List<InavWaypoint> inavRenumberMission(List<InavWaypoint> mission) {
  if (mission.isEmpty) return const <InavWaypoint>[];
  final out = <InavWaypoint>[];
  for (var i = 0; i < mission.length; i++) {
    final isLast = i == mission.length - 1;
    out.add(mission[i].copyWith(
      number: i + 1,
      endMission: isLast ? kInavMissionEndFlag : 0,
    ));
  }
  return out;
}

/// 把若干任务段拼成一条航点流：**全局**重编号 1..N，每段末点打段末标记。
///
/// 官方「Update All」（`mission_control.js:1372-1404`）就是先合并、再
/// `multimission.get().forEach(element => element.setNumber(i))` 全表重排，
/// 编号是跨段的全局序号；只有「选单段」时才 `mission.get()[i].setNumber(i)`
/// 变成 1..k（[inavRenumberMission]）。
List<InavWaypoint> inavFlattenMissions(List<List<InavWaypoint>> missions) {
  final out = <InavWaypoint>[];
  var number = 1;
  for (final m in missions) {
    if (m.isEmpty) continue;
    for (var i = 0; i < m.length; i++) {
      final isLast = i == m.length - 1;
      out.add(m[i].copyWith(
        number: number++,
        endMission: isLast ? kInavMissionEndFlag : 0,
      ));
    }
  }
  return out;
}

/// 某条航点在整条流里所属的任务序号（1 基）；空列表返回 0。
///
/// 官方 `mapSelectEditMultimission(WPNumber)`：统计编号小于该点的 0xA5 个数
/// （`mission_control.js:1450-1462`），这里用同义的顺序扫描。
int inavMissionIndexAt(List<InavWaypoint> waypoints, int number) {
  var index = 1;
  for (final wp in waypoints) {
    if (wp.number == number) return index;
    if (wp.endMission == kInavMissionEndFlag) index++;
  }
  return index;
}
