import '../models/mission.dart';
import '../models/mission_execution_policy.dart';
import '../models/mission_item.dart';
import 'vehicle_type_detector.dart';

// -----------------------------------------------------------------------------
// 约定（与 [MissionService.uploadMission] 配合）
//
// 1) 本函数在 **用户任务** 上改写：`mission.items` **不含** 上传时插入的 HOME(seq=0)。
// 2) `uploadMission` 会在最前插入 HOME，故 **第一条用户航点** 在飞控侧序号为 **seq=1**。
// 3) `MAV_CMD_DO_JUMP`(177) 的 **param1** 为「要跳转到的任务序号」，此处固定为 **1**，
//    表示从任务末尾跳回第一条用户航点（插入 HOME 之后），**不要** 填 0（HOME）。
// 4) param2（repeat）语义依 ArduPilot 固件：常见为 **-1=无限循环**；有限次循环用
//    `loopRepeatCount - 1` 作为重复跳转次数（例如总共飞 3 圈时，在末项 DO_JUMP 上
//    使用 repeat=2，具体以实机/SITL 验证为准）。
// -----------------------------------------------------------------------------

/// 上传前根据 [Mission.metadata.executionPolicy] 改写任务序列（闭合、爬升拆分、转弯参数、
/// DO_JUMP 循环、末尾 RTL/LOITER/LAND）。
///
/// [vehicleType] 用于 Copter 转弯：ArduPilot Copter 仅 NAV_WAYPOINT **param1=Delay** 有效
///（见 https://ardupilot.org/copter/docs/auto-mode.html ）。
///
/// [expandCopterWaypointYaw]：ArduCopter 忽略航点 param4，为 true 时把非零偏航角展开为
/// [CONDITION_YAW](https://ardupilot.org/copter/docs/mission-command-list.html#condition-yaw)。
/// PX4 航点 param4 本身生效，应传 false。
Mission applyExecutionPolicyForUpload(
  Mission mission, {
  VehicleType? vehicleType,
  bool expandCopterWaypointYaw = true,
}) {
  if (mission.items.isEmpty) {
    return mission;
  }

  final policy = mission.metadata.executionPolicy;
  final isCopter = vehicleType == VehicleType.copter;
  // 编辑器已同步过「跳转+返航」时必须先剥离，否则会再追加一组，返航被夹进循环。
  // 不剥降落/盘旋：用户手加的结束航点由 _appendFinishAction 判断是否还要追加返航。
  var items = stripPolicyGeneratedMissionItems(
    mission.items,
    mission.metadata,
    stripLandingAndLoiter: false,
  );
  if (items.isEmpty) {
    return Mission(
      items: const [],
      currentSeq: mission.currentSeq,
      metadata: mission.metadata,
    );
  }

  items = _applyStartPoint(items, mission.metadata, policy, isCopter: isCopter);
  items = _applySegmentedClimb(items, policy, isCopter: isCopter);
  items = items
      .map((e) => _applyTurnMode(e, policy.turnMode, isCopter: isCopter))
      .toList();

  if (policy.closedRoute && items.isNotEmpty) {
    items = _appendClosedRouteLeg(items, policy, isCopter: isCopter);
  }

  final bool infiniteLoop = policy.loopBehavior == MissionLoopBehavior.infinite;
  final bool finiteLoop = policy.loopBehavior == MissionLoopBehavior.finite &&
      policy.loopRepeatCount > 1;

  if (infiniteLoop || finiteLoop) {
    final int repeat;
    if (infiniteLoop) {
      repeat = -1;
    } else {
      repeat = policy.loopRepeatCount - 1;
    }
    final jumpSeq = items.length;
    items.add(
      MissionItem.jump(
        seq: jumpSeq,
        targetSeq: kFirstUserSeqAfterHomeInsert,
        repeat: repeat,
      ),
    );
  }

  if (!infiniteLoop && policy.finishAction != MissionFinishAction.none) {
    items = _appendFinishAction(
      items,
      mission.metadata,
      policy,
      isCopter: isCopter,
    );
  }

  items = _expandCopterWaypointYaw(
    items,
    isCopter: isCopter,
    enabled: expandCopterWaypointYaw,
  );
  items = _renumberSeq(items);

  return Mission(
    items: items,
    currentSeq: mission.currentSeq,
    metadata: mission.metadata,
  );
}

/// 是否为由高级设置自动维护的结束动作命令。
bool isMissionFinishActionCommand(int command) {
  return command == 20 ||
      command == 21 ||
      command == 17 ||
      command == 18 ||
      command == 19;
}

/// 是否为由高级设置自动维护的 DO_JUMP。
bool isMissionPolicyJumpCommand(int command) => command == 177;

const double _kNavCoordEpsDeg = 1e-5;

/// 是否为与 [MissionMetadata.customReturnLatitude/Longitude] 重合的自定义返航 NAV 航点。
bool missionItemMatchesCustomReturnCoordinates(
  MissionItem item,
  MissionMetadata metadata,
) {
  final customLat = metadata.customReturnLatitude;
  final customLon = metadata.customReturnLongitude;
  if (customLat == null || customLon == null) return false;
  if (item.command != 16 && item.command != 82) return false;
  return (item.latitude - customLat).abs() < _kNavCoordEpsDeg &&
      (item.longitude - customLon).abs() < _kNavCoordEpsDeg;
}

/// 从编辑器任务列表中移除 **全部** 策略生成的跳转/结束动作（及自定义返航前插航点），
/// 避免仅剥末尾一项时在中间残留重复「跳转+返航」。
List<MissionItem> stripPolicyGeneratedMissionItems(
  List<MissionItem> items,
  MissionMetadata metadata, {
  bool stripLandingAndLoiter = true,
}) {
  final customLat = metadata.customReturnLatitude;
  final customLon = metadata.customReturnLongitude;
  final stripCustomReturn = customLat != null && customLon != null;

  return items.where((item) {
    if (isMissionPolicyJumpCommand(item.command)) return false;
    if (item.command == 20) return false;
    if (stripLandingAndLoiter && isMissionFinishActionCommand(item.command)) {
      return false;
    }
    if (stripCustomReturn &&
        (item.command == 16 || item.command == 82) &&
        (item.latitude - customLat).abs() < _kNavCoordEpsDeg &&
        (item.longitude - customLon).abs() < _kNavCoordEpsDeg) {
      return false;
    }
    return true;
  }).toList();
}

/// 按当前 [Mission.metadata.executionPolicy] 重建末尾：循环体只有用户航点，
/// [DO_JUMP] 在循环外，结束动作（返航等）至多一个且必须在最后。
Mission normalizeMissionPolicyTail(Mission mission) {
  return syncEditorMissionEndWithPolicy(
    mission: mission,
    previousPolicy: mission.metadata.executionPolicy,
    updatedMetadata: mission.metadata,
  );
}

/// 下载或编辑后若出现多组「跳转+返航」，或返航不在最后，则收成一组正确末尾。
Mission collapseDuplicateLoopAndFinish(Mission mission) {
  final jumpCount =
      mission.items.where((e) => isMissionPolicyJumpCommand(e.command)).length;
  final rtlCount = mission.items.where((e) => e.command == 20).length;
  final hasJump = jumpCount > 0;
  final rtlNotLast =
      rtlCount > 0 && (mission.items.isEmpty || mission.items.last.command != 20);
  if (jumpCount > 1 || rtlCount > 1 || (hasJump && rtlNotLast)) {
    return normalizeMissionPolicyTail(mission);
  }
  return mission;
}

/// 高级设置点「确定」后，在编辑器内同步 **末尾循环 DO_JUMP + 结束动作**（RTL/LAND/盘旋等），
/// 与 [applyExecutionPolicyForUpload] 尾部逻辑一致，无需上传/下载即可刷新右侧列表与地图。
///
/// 不处理转弯/爬升/闭合航线等中间航点（仍仅在上传时完整展开）。
/// 顺序固定为：用户航点 →（可选）一个 DO_JUMP →（可选）一个结束动作。返航不进入循环。
Mission syncEditorMissionEndWithPolicy({
  required Mission mission,
  required MissionExecutionPolicy previousPolicy,
  required MissionMetadata updatedMetadata,
}) {
  if (mission.items.isEmpty) {
    return Mission(
      items: const [],
      currentSeq: mission.currentSeq,
      metadata: updatedMetadata,
    );
  }

  // 与上传路径 applyExecutionPolicyForUpload 保持一致：不剥降落/盘旋。
  // 此前编辑器用默认 stripLandingAndLoiter:true，把用户手加的 LAND/LOITER
  // 当成自动生成的结束动作删掉/改坐标，导致「空间类型选降落点 land 地图不
  // 显示、加个航点后 LAND 又消失」（工单#30）。_appendFinishAction 已有
  // 「末尾已是降落/盘旋就不再重复追加」的保护，无需强剥。
  var items = stripPolicyGeneratedMissionItems(
    mission.items,
    mission.metadata,
    stripLandingAndLoiter: false,
  );
  final newPolicy = updatedMetadata.executionPolicy;

  final bool infiniteLoop =
      newPolicy.loopBehavior == MissionLoopBehavior.infinite;
  final bool finiteLoop =
      newPolicy.loopBehavior == MissionLoopBehavior.finite &&
          newPolicy.loopRepeatCount > 1;

  if (infiniteLoop || finiteLoop) {
    final int repeat = infiniteLoop ? -1 : newPolicy.loopRepeatCount - 1;
    final jumpSeq = items.length;
    items.add(
      MissionItem.jump(
        seq: jumpSeq,
        targetSeq: kFirstUserSeqAfterHomeInsert,
        repeat: repeat,
      ),
    );
  }

  if (!infiniteLoop && newPolicy.finishAction != MissionFinishAction.none) {
    items = _appendFinishAction(items, updatedMetadata, newPolicy);
  }

  return Mission(
    items: items,
    currentSeq: mission.currentSeq,
    metadata: updatedMetadata,
  ).normalizePlanningSequences();
}

/// 插入 HOME 后，第一条用户航点的序号（MAV_CMD_DO_JUMP.param1）
const int kFirstUserSeqAfterHomeInsert = 1;

/// ArduCopter NAV_WAYPOINT param1（Delay）：协调/样条=0，定点/停转=1。
double _copterDelayForTurnMode(MissionTurnMode mode) {
  switch (mode) {
    case MissionTurnMode.fixedPointTurn:
    case MissionTurnMode.stopTurning:
      return 1.0;
    case MissionTurnMode.coordinated:
    case MissionTurnMode.adaptiveCoordinated:
    case MissionTurnMode.noTurn:
      return 0.0;
  }
}

List<MissionItem> _applyStartPoint(
  List<MissionItem> items,
  MissionMetadata metadata,
  MissionExecutionPolicy policy, {
  required bool isCopter,
}) {
  switch (policy.startPoint) {
    case MissionStartPointMode.takeoff:
    case MissionStartPointMode.nearestFirstWaypoint:
      return items;
    case MissionStartPointMode.custom:
      final lat = metadata.customStartLatitude;
      final lon = metadata.customStartLongitude;
      if (lat == null || lon == null) return items;
      final baseAlt = items.isNotEmpty ? items.first.altitude : 30.0;
      if (isCopter) {
        return [
          MissionItem.waypoint(
            seq: 0,
            latitude: lat,
            longitude: lon,
            altitude: baseAlt,
            param1: _copterDelayForTurnMode(policy.turnMode),
          ),
          ...items,
        ];
      }
      return [
        MissionItem.waypoint(
          seq: 0,
          latitude: lat,
          longitude: lon,
          altitude: baseAlt,
          param2: 3.0,
        ),
        ...items,
      ];
  }
}

bool _isPositionedNav(MissionItem i) {
  final c = i.command;
  return c == 16 ||
      c == 82 ||
      c == 22 ||
      c == 21 ||
      c == 17 ||
      c == 18 ||
      c == 19;
}

List<MissionItem> _applySegmentedClimb(
  List<MissionItem> items,
  MissionExecutionPolicy policy, {
  required bool isCopter,
}) {
  if (policy.climbMode != MissionClimbMode.segmented || items.length < 2) {
    return items;
  }
  const dzMin = 0.5;
  final out = <MissionItem>[];
  for (var i = 0; i < items.length; i++) {
    out.add(items[i]);
    if (i >= items.length - 1) break;
    final a = items[i];
    final b = items[i + 1];
    if (!_isPositionedNav(a) || !_isPositionedNav(b)) continue;
    if ((b.altitude - a.altitude).abs() <= dzMin) continue;
    if (isCopter) {
      out.add(
        MissionItem.waypoint(
          seq: 0,
          latitude: b.latitude,
          longitude: b.longitude,
          altitude: a.altitude,
          param1: _copterDelayForTurnMode(policy.turnMode),
        ),
      );
    } else {
      out.add(
        MissionItem.waypoint(
          seq: 0,
          latitude: b.latitude,
          longitude: b.longitude,
          altitude: a.altitude,
          param2: a.param2 > 0 ? a.param2 : 3.0,
        ),
      );
    }
  }
  return out;
}

/// 转弯方式改写 NAV_WAYPOINT(16) / NAV_SPLINE_WAYPOINT(82)。
///
/// **ArduCopter**（[官方文档](https://ardupilot.org/copter/docs/common-mavlink-mission-command-messages-mav_cmd.html)）：
/// param1=Delay；Delay=0 平滑切弯，Delay≥1 到点停留。
///
/// **非 Copter**：沿用 param2 接受半径（Plane 等），后续可单独对齐 param2/param3。
MissionItem _applyTurnMode(
  MissionItem item,
  MissionTurnMode mode, {
  required bool isCopter,
}) {
  if (item.command != 16 && item.command != 82) {
    return item;
  }

  if (isCopter) {
    switch (mode) {
      case MissionTurnMode.adaptiveCoordinated:
        if (item.command == 16) {
          return MissionItem.splineWaypoint(
            seq: item.seq,
            latitude: item.latitude,
            longitude: item.longitude,
            altitude: item.altitude,
            param1: 0,
            param4: item.param4,
          );
        }
        return item.copyWith(param1: 0);
      case MissionTurnMode.coordinated:
        return item.copyWith(
          command: 16,
          param1: 0,
          param2: 0,
          param3: 0,
        );
      case MissionTurnMode.stopTurning:
      case MissionTurnMode.fixedPointTurn:
        return item.copyWith(
          command: 16,
          param1: 1,
          param2: 0,
          param3: 0,
        );
      case MissionTurnMode.noTurn:
        // 不转弯依赖 WP_YAW_BEHAVIOR，不能清空用户填写的偏航角。
        return item.copyWith(command: 16);
    }
  }

  switch (mode) {
    case MissionTurnMode.adaptiveCoordinated:
      if (item.command == 16) {
        return MissionItem.splineWaypoint(
          seq: item.seq,
          latitude: item.latitude,
          longitude: item.longitude,
          altitude: item.altitude,
          param1: item.param1,
          param2: item.param2 > 0 ? item.param2 : 3.0,
        );
      }
      return item.copyWith(param2: item.param2 > 0 ? item.param2 : 3.0);
    case MissionTurnMode.coordinated:
      return item.copyWith(
        command: 16,
        param2: item.param2 > 0 ? item.param2 : 3.0,
        param3: 0,
      );
    case MissionTurnMode.stopTurning:
    case MissionTurnMode.fixedPointTurn:
      return item.copyWith(
        command: 16,
        param2: 2.0,
        param3: 0,
      );
    case MissionTurnMode.noTurn:
      return item.copyWith(command: 16);
  }
}

const int _kConditionYawCmd = 115;
const double _kYawSpecifiedEps = 1e-6;

bool _hasSpecifiedNavYaw(MissionItem item) {
  return (item.command == 16 || item.command == 82) &&
      !item.param4.isNaN &&
      item.param4.abs() >= _kYawSpecifiedEps;
}

/// 自动插入的 CONDITION_YAW：绝对角、最短转向、默认速率。
bool _isAutoConditionYaw(MissionItem item) {
  return item.command == _kConditionYawCmd &&
      item.param2.abs() < _kYawSpecifiedEps &&
      item.param3.abs() < _kYawSpecifiedEps &&
      item.param4.abs() < _kYawSpecifiedEps;
}

bool _sameAbsoluteYaw(MissionItem yawCmd, double yawDeg) {
  return _isAutoConditionYaw(yawCmd) && (yawCmd.param1 - yawDeg).abs() < 0.51;
}

/// ArduCopter 不使用 NAV_WAYPOINT/SPLINE 的 param4（官方文档标为 not supported）。
/// 上传时在该航点后插入 CONDITION_YAW；Delay=0 时改为 1 秒以便到点停稳再转向。
List<MissionItem> _expandCopterWaypointYaw(
  List<MissionItem> items, {
  required bool isCopter,
  required bool enabled,
}) {
  if (!isCopter || !enabled || items.isEmpty) {
    return items;
  }

  final out = <MissionItem>[];
  for (var i = 0; i < items.length; i++) {
    var item = items[i];
    if (!_hasSpecifiedNavYaw(item)) {
      out.add(item);
      continue;
    }

    if (item.param1 < 0.5) {
      item = item.copyWith(param1: 1.0);
    }
    out.add(item);

    final next = i + 1 < items.length ? items[i + 1] : null;
    if (next != null && _sameAbsoluteYaw(next, item.param4)) {
      continue;
    }
    out.add(MissionItem.conditionYaw(seq: 0, yawDeg: item.param4));
  }
  return out;
}

/// 下载后把自动插入的 CONDITION_YAW 折回上一航点 param4，编辑框仍显示「偏航角」。
List<MissionItem> foldCopterConditionYawIntoWaypoints(List<MissionItem> items) {
  if (items.isEmpty) return items;
  final out = <MissionItem>[];
  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    final next = i + 1 < items.length ? items[i + 1] : null;
    if ((item.command == 16 || item.command == 82) &&
        next != null &&
        _isAutoConditionYaw(next)) {
      out.add(item.copyWith(param4: next.param1));
      i++;
      continue;
    }
    out.add(item);
  }
  return out;
}

/// 闭合：追加与 **当前列表中第一个可定位航点** 相同坐标的一条 NAV_WAYPOINT。
List<MissionItem> _appendClosedRouteLeg(
  List<MissionItem> items,
  MissionExecutionPolicy policy, {
  required bool isCopter,
}) {
  final first = items.firstWhere(
    (e) => e.command == 16 || e.command == 82,
    orElse: () => items.first,
  );
  if (isCopter) {
    return [
      ...items,
      MissionItem.waypoint(
        seq: 0,
        latitude: first.latitude,
        longitude: first.longitude,
        altitude: first.altitude,
        param1: _copterDelayForTurnMode(policy.turnMode),
      ),
    ];
  }
  return [
    ...items,
    MissionItem.waypoint(
      seq: 0,
      latitude: first.latitude,
      longitude: first.longitude,
      altitude: first.altitude,
      param2: first.param2 > 0 ? first.param2 : 3.0,
    ),
  ];
}

MissionItem? _lastNavForFinish(List<MissionItem> items) {
  for (var i = items.length - 1; i >= 0; i--) {
    final e = items[i];
    if (e.command == 16 || e.command == 82) return e;
  }
  return items.isNotEmpty ? items.last : null;
}

/// 若任务末尾 **已有** 与策略相同的结束动作（用户手加航点），不再重复追加，避免上传两条返航、下载仍两条。
List<MissionItem> _appendFinishAction(
  List<MissionItem> items,
  MissionMetadata metadata,
  MissionExecutionPolicy policy, {
  bool isCopter = false,
}) {
  final lastNav = _lastNavForFinish(items);
  var out = List<MissionItem>.from(items);

  // 末尾已是降落：任务已结束，不再追加返航/盘旋/重复降落。
  if (out.isNotEmpty && out.last.command == 21) {
    return out;
  }

  final customReturnLat = metadata.customReturnLatitude;
  final customReturnLon = metadata.customReturnLongitude;
  final hasCustomReturn = policy.returnPoint == MissionReferencePoint.custom &&
      customReturnLat != null &&
      customReturnLon != null;

  if (hasCustomReturn) {
    final refAlt = lastNav?.altitude ?? 30.0;
    out.add(
      MissionItem.waypoint(
        seq: out.length,
        latitude: customReturnLat,
        longitude: customReturnLon,
        altitude: refAlt,
        param1: isCopter ? _copterDelayForTurnMode(policy.turnMode) : 0,
        param2: isCopter ? 0 : 3.0,
      ),
    );
  }

  final seq = out.length;
  switch (policy.finishAction) {
    case MissionFinishAction.none:
      return out;
    case MissionFinishAction.rtl:
      if (out.isNotEmpty && out.last.command == 20) {
        return out;
      }
      return [
        ...out,
        MissionItem.returnToLaunch(seq: seq),
      ];
    case MissionFinishAction.loiter:
      final loiterRef = _lastNavForFinish(out);
      if (loiterRef == null) return out;
      final lc = out.last.command;
      if (lc == 17 || lc == 18 || lc == 19) {
        return out;
      }
      return [
        ...out,
        MissionItem.loiterUnlimited(
          seq: seq,
          latitude: loiterRef.latitude,
          longitude: loiterRef.longitude,
          altitude: loiterRef.altitude,
          radiusM: 30,
        ),
      ];
    case MissionFinishAction.land:
      final landRef = _lastNavForFinish(out);
      if (landRef == null) return out;
      if (out.isNotEmpty && out.last.command == 21) {
        return out;
      }
      return [
        ...out,
        MissionItem.land(
          seq: seq,
          latitude: landRef.latitude,
          longitude: landRef.longitude,
        ),
      ];
  }
}

List<MissionItem> _renumberSeq(List<MissionItem> items) {
  return [
    for (var i = 0; i < items.length; i++) items[i].copyWith(seq: i),
  ];
}

// -----------------------------------------------------------------------------
// 下载反推：从飞控任务项恢复 [MissionExecutionPolicy]（高级设置）
// -----------------------------------------------------------------------------

bool _isNavItemForTurnInference(MissionItem item) {
  final c = item.command;
  return c == 16 || c == 82;
}

bool _navCoordsMatch(MissionItem a, MissionItem b) {
  return (a.latitude - b.latitude).abs() < _kNavCoordEpsDeg &&
      (a.longitude - b.longitude).abs() < _kNavCoordEpsDeg;
}

/// 用于转弯反推的 NAV 航点：仅 cmd 16/82；若末点与首点同坐标则视为闭合段并排除末点。
List<MissionItem> navItemsForTurnInference(List<MissionItem> items) {
  final nav = items.where(_isNavItemForTurnInference).toList();
  if (nav.length >= 3 &&
      _navCoordsMatch(nav.first, nav.last) &&
      !_navCoordsMatch(nav.first, nav[nav.length - 2])) {
    return nav.sublist(0, nav.length - 1);
  }
  return nav;
}

/// 从下载任务反推转弯模式；无法唯一确定时返回 null（保留 [fallback]）。
MissionTurnMode? inferTurnModeFromDownloadedItems(
  List<MissionItem> items, {
  VehicleType? vehicleType,
}) {
  final nav = navItemsForTurnInference(items);
  if (nav.isEmpty) return null;

  if (vehicleType == VehicleType.copter) {
    return _inferCopterTurnMode(nav);
  }
  if (vehicleType == VehicleType.plane || vehicleType == VehicleType.vtol) {
    return _inferPlaneTurnMode(nav);
  }
  return null;
}

MissionTurnMode? _inferCopterTurnMode(List<MissionItem> nav) {
  final splineCount = nav.where((e) => e.command == 82).length;
  final waypointCount = nav.length - splineCount;

  if (splineCount > 0 && waypointCount == 0) {
    return MissionTurnMode.adaptiveCoordinated;
  }
  if (splineCount > 0 && waypointCount > 0) {
    if (splineCount > waypointCount) {
      return MissionTurnMode.adaptiveCoordinated;
    }
    return null;
  }

  final delays = nav.map((e) => e.param1).toList();
  if (delays.every((d) => d < 0.5)) {
    return MissionTurnMode.coordinated;
  }
  if (delays.every((d) => d >= 0.5)) {
    // 定点与停转上传均为 Delay≥1，无法区分，统一映射为定点转弯。
    return MissionTurnMode.fixedPointTurn;
  }
  return null;
}

MissionTurnMode? _inferPlaneTurnMode(List<MissionItem> nav) {
  if (nav.any((e) => e.command == 82)) {
    return MissionTurnMode.adaptiveCoordinated;
  }
  final radii = nav.map((e) => e.param2).toList();
  if (radii.every((r) => r >= 1.5 && r <= 2.5)) {
    return MissionTurnMode.fixedPointTurn;
  }
  if (radii.every((r) => r == 0 || r >= 2.5)) {
    return MissionTurnMode.coordinated;
  }
  return null;
}

/// 从末尾 DO_JUMP / RTL / LAND / LOITER 反推循环与结束动作。
MissionExecutionPolicy _applyDownloadTailPolicyInference(
  List<MissionItem> items,
  MissionExecutionPolicy base,
) {
  var policy = base;
  var tail = List<MissionItem>.from(items);

  MissionItem? jump;
  for (var i = tail.length - 1; i >= 0; i--) {
    if (tail[i].command == 177) {
      jump = tail[i];
      tail.removeAt(i);
      break;
    }
  }

  if (jump != null) {
    final repeat = jump.param2.round();
    if (repeat == -1) {
      policy = policy.copyWith(loopBehavior: MissionLoopBehavior.infinite);
    } else if (repeat > 0) {
      policy = policy.copyWith(
        loopBehavior: MissionLoopBehavior.finite,
        loopRepeatCount: repeat + 1,
      );
    }
  }

  if (tail.isEmpty) return policy;
  final lastCmd = tail.last.command;
  switch (lastCmd) {
    case 20:
      policy = policy.copyWith(finishAction: MissionFinishAction.rtl);
      break;
    case 21:
      policy = policy.copyWith(finishAction: MissionFinishAction.land);
      break;
    case 17:
    case 18:
    case 19:
      policy = policy.copyWith(finishAction: MissionFinishAction.loiter);
      break;
  }
  return policy;
}

bool _inferClosedRouteFromDownloadedItems(List<MissionItem> items) {
  final nav = items.where(_isNavItemForTurnInference).toList();
  if (nav.length < 2) return false;
  return _navCoordsMatch(nav.first, nav.last);
}

/// 合并下载任务与本地 metadata：反推 [MissionExecutionPolicy] 并保留名称/自定义点等。
Mission applyDownloadedMissionMetadata(
  Mission downloaded, {
  MissionMetadata? previousMetadata,
  VehicleType? vehicleType,
}) {
  final prev = previousMetadata ?? downloaded.metadata;
  var policy = prev.executionPolicy;
  var items = downloaded.items;
  if (vehicleType == VehicleType.copter) {
    items = foldCopterConditionYawIntoWaypoints(items);
    if (items.length != downloaded.items.length) {
      items = _renumberSeq(items);
    }
  }

  final inferredTurn = inferTurnModeFromDownloadedItems(
    items,
    vehicleType: vehicleType,
  );
  if (inferredTurn != null) {
    policy = policy.copyWith(turnMode: inferredTurn);
  }

  policy = _applyDownloadTailPolicyInference(items, policy);
  final inferredClosed = _inferClosedRouteFromDownloadedItems(items);
  // 本地已开启闭合航线时，下载项未必含重复末点；优先保留规划 metadata。
  final closedRoute =
      prev.executionPolicy.closedRoute ? true : inferredClosed;
  policy = policy.copyWith(closedRoute: closedRoute);

  return collapseDuplicateLoopAndFinish(
    Mission(
      items: items,
      currentSeq: downloaded.currentSeq,
      metadata: prev.copyWith(
        executionPolicy: policy,
        modifiedAt: DateTime.now(),
      ),
    ),
  );
}
