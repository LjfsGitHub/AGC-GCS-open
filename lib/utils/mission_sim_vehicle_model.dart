import 'dart:math' as math;

/// 地图任务仿真飞机图标机型（SITL 遥测跟踪复用）。
enum MissionSimVehicleKind {
  multirotor,
  fixedWing,
  vtolFixedWing,
  helicopter,
  rover,
  boat,
  blimp,
  sub,
  antennaTracker,
}

/// 简化运动学常数：巡航地速、加减速、爬升率、坡度（用于最小转弯半径）。
class MissionSimVehicleModel {
  const MissionSimVehicleModel({
    required this.cruiseMps,
    required this.maxAccelMps2,
    required this.maxClimbMps,
    required this.maxDescentMps,
    required this.maxBankDeg,
    required this.vtolHoverMps,
    required this.vtolTransitionDistM,
    required this.maxHeadingRateDegPerSec,
  });

  final double cruiseMps;
  final double maxAccelMps2;
  final double maxClimbMps;
  final double maxDescentMps;
  final double maxBankDeg;

  /// 垂起：前段近似悬停地速。
  final double vtolHoverMps;

  /// 垂起：沿路径弧长过渡距离（米）。
  final double vtolTransitionDistM;

  /// 多旋翼/垂起转弯时节流航向变化（度/秒），避免拐角瞬间甩头。
  final double maxHeadingRateDegPerSec;

  static const double _g = 9.81;

  /// \(R \approx v^2 / (g \tan\phi)\)（示意协调转弯）。
  double minTurnRadiusM(double speedMps) {
    final rad = maxBankDeg * math.pi / 180.0;
    final t = math.tan(rad);
    if (t < 0.05) return 200.0;
    return (speedMps * speedMps) / (_g * t).clamp(20.0, 800.0);
  }

  static MissionSimVehicleModel forKind(MissionSimVehicleKind kind) {
    switch (kind) {
      case MissionSimVehicleKind.multirotor:
        return const MissionSimVehicleModel(
          cruiseMps: 11.0,
          maxAccelMps2: 4.0,
          maxClimbMps: 3.5,
          maxDescentMps: 2.5,
          maxBankDeg: 35.0,
          vtolHoverMps: 6.0,
          vtolTransitionDistM: 90.0,
          maxHeadingRateDegPerSec: 90.0,
        );
      case MissionSimVehicleKind.fixedWing:
        return const MissionSimVehicleModel(
          cruiseMps: 26.0,
          maxAccelMps2: 2.0,
          maxClimbMps: 5.0,
          maxDescentMps: 4.0,
          maxBankDeg: 40.0,
          vtolHoverMps: 8.0,
          vtolTransitionDistM: 120.0,
          maxHeadingRateDegPerSec: 35.0,
        );
      case MissionSimVehicleKind.vtolFixedWing:
        return const MissionSimVehicleModel(
          cruiseMps: 23.0,
          maxAccelMps2: 3.0,
          maxClimbMps: 4.0,
          maxDescentMps: 3.5,
          maxBankDeg: 38.0,
          vtolHoverMps: 6.0,
          vtolTransitionDistM: 100.0,
          maxHeadingRateDegPerSec: 55.0,
        );
      case MissionSimVehicleKind.helicopter:
        return const MissionSimVehicleModel(
          cruiseMps: 14.0,
          maxAccelMps2: 3.5,
          maxClimbMps: 4.0,
          maxDescentMps: 3.0,
          maxBankDeg: 30.0,
          vtolHoverMps: 5.0,
          vtolTransitionDistM: 80.0,
          maxHeadingRateDegPerSec: 70.0,
        );
      case MissionSimVehicleKind.rover:
        return const MissionSimVehicleModel(
          cruiseMps: 6.0,
          maxAccelMps2: 2.0,
          maxClimbMps: 0.5,
          maxDescentMps: 0.5,
          maxBankDeg: 15.0,
          vtolHoverMps: 4.0,
          vtolTransitionDistM: 40.0,
          maxHeadingRateDegPerSec: 45.0,
        );
      case MissionSimVehicleKind.boat:
        return const MissionSimVehicleModel(
          cruiseMps: 5.0,
          maxAccelMps2: 1.5,
          maxClimbMps: 0.0,
          maxDescentMps: 0.0,
          maxBankDeg: 20.0,
          vtolHoverMps: 3.0,
          vtolTransitionDistM: 30.0,
          maxHeadingRateDegPerSec: 25.0,
        );
      case MissionSimVehicleKind.blimp:
        return const MissionSimVehicleModel(
          cruiseMps: 8.0,
          maxAccelMps2: 1.0,
          maxClimbMps: 2.0,
          maxDescentMps: 2.0,
          maxBankDeg: 25.0,
          vtolHoverMps: 4.0,
          vtolTransitionDistM: 50.0,
          maxHeadingRateDegPerSec: 30.0,
        );
      case MissionSimVehicleKind.sub:
        return const MissionSimVehicleModel(
          cruiseMps: 3.0,
          maxAccelMps2: 1.0,
          maxClimbMps: 1.0,
          maxDescentMps: 1.0,
          maxBankDeg: 20.0,
          vtolHoverMps: 2.0,
          vtolTransitionDistM: 20.0,
          maxHeadingRateDegPerSec: 20.0,
        );
      case MissionSimVehicleKind.antennaTracker:
        return const MissionSimVehicleModel(
          cruiseMps: 0.0,
          maxAccelMps2: 0.5,
          maxClimbMps: 0.0,
          maxDescentMps: 0.0,
          maxBankDeg: 10.0,
          vtolHoverMps: 0.0,
          vtolTransitionDistM: 0.0,
          maxHeadingRateDegPerSec: 60.0,
        );
    }
  }
}
