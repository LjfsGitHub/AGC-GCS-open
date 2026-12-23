/// 任务高级设置：执行策略（与竞品「高级设置」面板对应，持久化在 MissionMetadata）。

/// 转弯方式（与竞品 5 档对齐；旧版 JSON `stopAndTurn` 会映射为 [stopTurning]）
enum MissionTurnMode {
  /// 停止转弯
  stopTurning,

  /// 定点转弯
  fixedPointTurn,

  /// 协调转弯
  coordinated,

  /// 自适应协调转弯（地面站侧优先用样条航点近似）
  adaptiveCoordinated,

  /// 不转弯（完整语义依赖 WP_YAW_BEHAVIOR；用户填写的航点偏航角应保留）
  noTurn,
}

/// 爬升方式
enum MissionClimbMode {
  /// 协调爬升：沿航迹同时变高（默认，不插入中间点）
  coordinated,

  /// 定点爬升：先到下一航点水平位置再变高（插入同经纬、上一航点高度）
  segmented,
}

/// 循环行为
enum MissionLoopBehavior {
  none,
  finite,
  infinite,
}

/// 任务结束后行为
enum MissionFinishAction {
  /// 不追加结束命令（用户可在列表中自行安排，或循环结束后任务自然结束）
  none,

  rtl,
  loiter,
  land,
}

/// 返航点 / 起始点参考（起飞点、HOME、自定义）
enum MissionReferencePoint {
  takeoff,
  home,
  custom,
}

/// 起始点策略（起飞点、距首航点最近、自定义）
enum MissionStartPointMode {
  takeoff,
  nearestFirstWaypoint,
  custom,
}

class MissionExecutionPolicy {
  const MissionExecutionPolicy({
    required this.turnMode,
    required this.climbMode,
    required this.closedRoute,
    required this.loopBehavior,
    this.loopRepeatCount = 2,
    required this.finishAction,
    required this.returnPoint,
    required this.startPoint,
  });

  /// 默认与竞品常见预设一致
  factory MissionExecutionPolicy.defaults() => const MissionExecutionPolicy(
        turnMode: MissionTurnMode.coordinated,
        climbMode: MissionClimbMode.coordinated,
        closedRoute: false,
        loopBehavior: MissionLoopBehavior.none,
        loopRepeatCount: 2,
        finishAction: MissionFinishAction.rtl,
        returnPoint: MissionReferencePoint.takeoff,
        startPoint: MissionStartPointMode.takeoff,
      );

  final MissionTurnMode turnMode;
  final MissionClimbMode climbMode;
  final bool closedRoute;
  final MissionLoopBehavior loopBehavior;

  /// 当 [loopBehavior] == [MissionLoopBehavior.finite] 时有效（>=1）
  final int loopRepeatCount;

  final MissionFinishAction finishAction;
  final MissionReferencePoint returnPoint;
  final MissionStartPointMode startPoint;

  MissionExecutionPolicy copyWith({
    MissionTurnMode? turnMode,
    MissionClimbMode? climbMode,
    bool? closedRoute,
    MissionLoopBehavior? loopBehavior,
    int? loopRepeatCount,
    MissionFinishAction? finishAction,
    MissionReferencePoint? returnPoint,
    MissionStartPointMode? startPoint,
  }) {
    return MissionExecutionPolicy(
      turnMode: turnMode ?? this.turnMode,
      climbMode: climbMode ?? this.climbMode,
      closedRoute: closedRoute ?? this.closedRoute,
      loopBehavior: loopBehavior ?? this.loopBehavior,
      loopRepeatCount: loopRepeatCount ?? this.loopRepeatCount,
      finishAction: finishAction ?? this.finishAction,
      returnPoint: returnPoint ?? this.returnPoint,
      startPoint: startPoint ?? this.startPoint,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'turnMode': turnMode.name,
      'climbMode': climbMode.name,
      'closedRoute': closedRoute,
      'loopBehavior': loopBehavior.name,
      'loopRepeatCount': loopRepeatCount,
      'finishAction': finishAction.name,
      'returnPoint': returnPoint.name,
      'startPoint': startPoint.name,
    };
  }

  factory MissionExecutionPolicy.fromJson(Map<String, dynamic>? json) {
    if (json == null || json.isEmpty) {
      return MissionExecutionPolicy.defaults();
    }

    MissionTurnMode parseTurn(String? s) {
      switch (s) {
        case 'stopTurning':
        case 'stopAndTurn':
          return MissionTurnMode.stopTurning;
        case 'fixedPointTurn':
          return MissionTurnMode.fixedPointTurn;
        case 'coordinated':
          return MissionTurnMode.coordinated;
        case 'adaptiveCoordinated':
          return MissionTurnMode.adaptiveCoordinated;
        case 'noTurn':
          return MissionTurnMode.noTurn;
        default:
          return MissionTurnMode.coordinated;
      }
    }

    MissionClimbMode parseClimb(String? s) =>
        MissionClimbMode.values.firstWhere((e) => e.name == s,
            orElse: () => MissionClimbMode.coordinated);
    MissionLoopBehavior parseLoop(String? s) => MissionLoopBehavior.values
        .firstWhere((e) => e.name == s, orElse: () => MissionLoopBehavior.none);
    MissionFinishAction parseFinish(String? s) => MissionFinishAction.values
        .firstWhere((e) => e.name == s, orElse: () => MissionFinishAction.rtl);
    MissionReferencePoint parseRef(String? s) =>
        MissionReferencePoint.values.firstWhere((e) => e.name == s,
            orElse: () => MissionReferencePoint.takeoff);
    MissionStartPointMode parseStart(String? s) =>
        MissionStartPointMode.values.firstWhere((e) => e.name == s,
            orElse: () => MissionStartPointMode.takeoff);

    final loopCount = json['loopRepeatCount'];
    int n = 2;
    if (loopCount is int) {
      n = loopCount.clamp(1, 999);
    } else if (loopCount is num) {
      n = loopCount.toInt().clamp(1, 999);
    }

    return MissionExecutionPolicy(
      turnMode: parseTurn(json['turnMode'] as String?),
      climbMode: parseClimb(json['climbMode'] as String?),
      closedRoute: json['closedRoute'] as bool? ?? false,
      loopBehavior: parseLoop(json['loopBehavior'] as String?),
      loopRepeatCount: n,
      finishAction: parseFinish(json['finishAction'] as String?),
      returnPoint: parseRef(json['returnPoint'] as String?),
      startPoint: parseStart(json['startPoint'] as String?),
    );
  }
}
