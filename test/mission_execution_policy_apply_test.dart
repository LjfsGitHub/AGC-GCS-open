import 'package:agc_flutter/models/mission.dart';
import 'package:agc_flutter/models/mission_execution_policy.dart';
import 'package:agc_flutter/models/mission_item.dart';
import 'package:agc_flutter/utils/mission_execution_policy_apply.dart';
import 'package:agc_flutter/utils/vehicle_type_detector.dart';
import 'package:flutter_test/flutter_test.dart';

Mission _missionWithPolicy(
  List<MissionItem> items,
  MissionExecutionPolicy policy,
) {
  return Mission(
    items: items,
    metadata: MissionMetadata(executionPolicy: policy),
  );
}

MissionItem _firstNavWaypoint(Mission mission) {
  return mission.items.firstWhere((e) => e.command == 16 || e.command == 82);
}

void main() {
  group('applyExecutionPolicyForUpload', () {
    test('DO_JUMP 目标序号为 1（插入 HOME 后首条用户航点）', () {
      final base = [
        MissionItem.waypoint(seq: 0, latitude: 31.0, longitude: 120.0, altitude: 10),
        MissionItem.waypoint(seq: 1, latitude: 31.01, longitude: 120.01, altitude: 20),
      ];
      final m = _missionWithPolicy(
        base,
        MissionExecutionPolicy(
          turnMode: MissionTurnMode.coordinated,
          climbMode: MissionClimbMode.coordinated,
          closedRoute: false,
          loopBehavior: MissionLoopBehavior.infinite,
          loopRepeatCount: 2,
          finishAction: MissionFinishAction.rtl,
          returnPoint: MissionReferencePoint.home,
          startPoint: MissionStartPointMode.takeoff,
        ),
      );
      final out = applyExecutionPolicyForUpload(m);
      final jump = out.items.lastWhere((e) => e.command == 177);
      expect(jump.param1, 1.0);
      expect(jump.param2, -1.0);
    });

    test('无循环时末尾为 RTL', () {
      final base = [
        MissionItem.waypoint(seq: 0, latitude: 31.0, longitude: 120.0, altitude: 10),
      ];
      final m = _missionWithPolicy(
        base,
        MissionExecutionPolicy.defaults().copyWith(
          loopBehavior: MissionLoopBehavior.none,
          finishAction: MissionFinishAction.rtl,
        ),
      );
      final out = applyExecutionPolicyForUpload(m);
      expect(out.items.last.command, 20);
    });

    test('闭合航线追加与首航点同坐标的一条航点', () {
      final base = [
        MissionItem.waypoint(seq: 0, latitude: 31.0, longitude: 120.0, altitude: 10),
        MissionItem.waypoint(seq: 1, latitude: 31.02, longitude: 120.02, altitude: 15),
      ];
      final m = _missionWithPolicy(
        base,
        MissionExecutionPolicy.defaults().copyWith(
          closedRoute: true,
          loopBehavior: MissionLoopBehavior.none,
        ),
      );
      final out = applyExecutionPolicyForUpload(m);
      final closedLeg = out.items[out.items.length - 2];
      expect(closedLeg.command, 16);
      expect(closedLeg.latitude, base.first.latitude);
      expect(closedLeg.longitude, base.first.longitude);
      expect(out.items.last.command, 20);
    });

    test('有限循环时返航只有一个且在跳转之后', () {
      final base = [
        MissionItem.waypoint(seq: 0, latitude: 31.0, longitude: 120.0, altitude: 10),
        MissionItem.waypoint(seq: 1, latitude: 31.01, longitude: 120.01, altitude: 20),
        MissionItem.waypoint(seq: 2, latitude: 31.02, longitude: 120.02, altitude: 20),
      ];
      final m = _missionWithPolicy(
        base,
        MissionExecutionPolicy.defaults().copyWith(
          loopBehavior: MissionLoopBehavior.finite,
          loopRepeatCount: 2,
          finishAction: MissionFinishAction.rtl,
        ),
      );
      final out = applyExecutionPolicyForUpload(m);
      expect(out.items.where((e) => e.command == 177).length, 1);
      expect(out.items.where((e) => e.command == 20).length, 1);
      expect(out.items.last.command, 20);
      expect(out.items[out.items.length - 2].command, 177);
      expect(out.items.where((e) => e.command == 16).length, 3);
    });

    test('编辑器已有跳转+返航时上传不再追加第二组', () {
      final base = [
        MissionItem.waypoint(seq: 1, latitude: 31.0, longitude: 120.0, altitude: 10),
        MissionItem.waypoint(seq: 2, latitude: 31.01, longitude: 120.01, altitude: 20),
        MissionItem.waypoint(seq: 3, latitude: 31.02, longitude: 120.02, altitude: 20),
        MissionItem.jump(seq: 4, targetSeq: 1, repeat: 1),
        MissionItem.returnToLaunch(seq: 5),
      ];
      final m = _missionWithPolicy(
        base,
        MissionExecutionPolicy.defaults().copyWith(
          loopBehavior: MissionLoopBehavior.finite,
          loopRepeatCount: 2,
          finishAction: MissionFinishAction.rtl,
        ),
      );
      final out = applyExecutionPolicyForUpload(m);
      expect(out.items.where((e) => e.command == 177).length, 1);
      expect(out.items.where((e) => e.command == 20).length, 1);
      expect(out.items.last.command, 20);
      expect(out.items[out.items.length - 2].command, 177);
    });

    test('无限循环时不追加结束动作航点', () {
      final base = [
        MissionItem.waypoint(seq: 0, latitude: 31.0, longitude: 120.0, altitude: 10),
      ];
      final m = _missionWithPolicy(
        base,
        MissionExecutionPolicy.defaults().copyWith(
          loopBehavior: MissionLoopBehavior.infinite,
          finishAction: MissionFinishAction.rtl,
        ),
      );
      final out = applyExecutionPolicyForUpload(m);
      expect(out.items.any((e) => e.command == 20), isFalse);
      expect(out.items.any((e) => e.command == 177), isTrue);
    });

    test('末尾已是降落时不追加 RTL', () {
      final base = [
        MissionItem.waypoint(seq: 0, latitude: 31.0, longitude: 120.0, altitude: 10),
        MissionItem.waypoint(seq: 1, latitude: 31.01, longitude: 120.01, altitude: 20),
        MissionItem.land(seq: 2, latitude: 31.01, longitude: 120.01),
      ];
      final m = _missionWithPolicy(
        base,
        MissionExecutionPolicy.defaults().copyWith(
          loopBehavior: MissionLoopBehavior.none,
          finishAction: MissionFinishAction.rtl,
        ),
      );
      final out = applyExecutionPolicyForUpload(m);
      expect(out.items.last.command, 21);
      expect(out.items.where((e) => e.command == 20).length, 0);
    });

    test('Copter 协调转弯：NAV_WAYPOINT param1=0', () {
      final base = [
        MissionItem.waypoint(
            seq: 0, latitude: 31.0, longitude: 120.0, altitude: 10),
      ];
      final m = _missionWithPolicy(
        base,
        MissionExecutionPolicy.defaults().copyWith(
          turnMode: MissionTurnMode.coordinated,
          loopBehavior: MissionLoopBehavior.none,
        ),
      );
      final out = applyExecutionPolicyForUpload(
        m,
        vehicleType: VehicleType.copter,
      );
      final wp = _firstNavWaypoint(out);
      expect(wp.command, 16);
      expect(wp.param1, 0.0);
      expect(wp.param2, 0.0);
      expect(wp.param3, 0.0);
    });

    test('Copter 定点转弯：NAV_WAYPOINT param1=1', () {
      final base = [
        MissionItem.waypoint(
            seq: 0, latitude: 31.0, longitude: 120.0, altitude: 10),
      ];
      final m = _missionWithPolicy(
        base,
        MissionExecutionPolicy.defaults().copyWith(
          turnMode: MissionTurnMode.fixedPointTurn,
          loopBehavior: MissionLoopBehavior.none,
        ),
      );
      final out = applyExecutionPolicyForUpload(
        m,
        vehicleType: VehicleType.copter,
      );
      final wp = _firstNavWaypoint(out);
      expect(wp.command, 16);
      expect(wp.param1, 1.0);
      expect(wp.param2, 0.0);
    });

    test('Copter 停止转弯：NAV_WAYPOINT param1=1', () {
      final base = [
        MissionItem.waypoint(
            seq: 0, latitude: 31.0, longitude: 120.0, altitude: 10),
      ];
      final m = _missionWithPolicy(
        base,
        MissionExecutionPolicy.defaults().copyWith(
          turnMode: MissionTurnMode.stopTurning,
          loopBehavior: MissionLoopBehavior.none,
        ),
      );
      final out = applyExecutionPolicyForUpload(
        m,
        vehicleType: VehicleType.copter,
      );
      final wp = _firstNavWaypoint(out);
      expect(wp.param1, 1.0);
    });

    test('Copter 自适应协调转弯：SPLINE param1=0', () {
      final base = [
        MissionItem.waypoint(
            seq: 0, latitude: 31.0, longitude: 120.0, altitude: 10),
      ];
      final m = _missionWithPolicy(
        base,
        MissionExecutionPolicy.defaults().copyWith(
          turnMode: MissionTurnMode.adaptiveCoordinated,
          loopBehavior: MissionLoopBehavior.none,
        ),
      );
      final out = applyExecutionPolicyForUpload(
        m,
        vehicleType: VehicleType.copter,
      );
      final wp = _firstNavWaypoint(out);
      expect(wp.command, 82);
      expect(wp.param1, 0.0);
    });

    test('Copter 闭合航线段 param1 随定点转弯策略', () {
      final base = [
        MissionItem.waypoint(
            seq: 0, latitude: 31.0, longitude: 120.0, altitude: 10),
        MissionItem.waypoint(
            seq: 1, latitude: 31.02, longitude: 120.02, altitude: 15),
      ];
      final m = _missionWithPolicy(
        base,
        MissionExecutionPolicy.defaults().copyWith(
          turnMode: MissionTurnMode.fixedPointTurn,
          closedRoute: true,
          loopBehavior: MissionLoopBehavior.none,
        ),
      );
      final out = applyExecutionPolicyForUpload(
        m,
        vehicleType: VehicleType.copter,
      );
      final closedLeg = out.items[out.items.length - 2];
      expect(closedLeg.command, 16);
      expect(closedLeg.param1, 1.0);
    });

    test('非 Copter 协调转弯仍写 param2 接受半径', () {
      final base = [
        MissionItem.waypoint(
            seq: 0, latitude: 31.0, longitude: 120.0, altitude: 10),
      ];
      final m = _missionWithPolicy(
        base,
        MissionExecutionPolicy.defaults().copyWith(
          turnMode: MissionTurnMode.coordinated,
          loopBehavior: MissionLoopBehavior.none,
        ),
      );
      final out = applyExecutionPolicyForUpload(
        m,
        vehicleType: VehicleType.plane,
      );
      final wp = _firstNavWaypoint(out);
      expect(wp.param2, 3.0);
    });
  });

  group('inferTurnModeFromDownloadedItems (Copter)', () {
    test('全部 Delay=0 → 协调转弯', () {
      final items = [
        MissionItem.waypoint(
            seq: 1, latitude: 31.0, longitude: 120.0, altitude: 10),
        MissionItem.waypoint(
            seq: 2, latitude: 31.01, longitude: 120.01, altitude: 10),
      ];
      expect(
        inferTurnModeFromDownloadedItems(items,
            vehicleType: VehicleType.copter),
        MissionTurnMode.coordinated,
      );
    });

    test('全部 Delay=1 → 定点转弯', () {
      final items = [
        MissionItem.waypoint(
          seq: 1,
          latitude: 31.0,
          longitude: 120.0,
          altitude: 10,
          param1: 1,
        ),
        MissionItem.waypoint(
          seq: 2,
          latitude: 31.01,
          longitude: 120.01,
          altitude: 10,
          param1: 1,
        ),
      ];
      expect(
        inferTurnModeFromDownloadedItems(items,
            vehicleType: VehicleType.copter),
        MissionTurnMode.fixedPointTurn,
      );
    });

    test('全部 Spline → 自适应协调转弯', () {
      final items = [
        MissionItem.splineWaypoint(
            seq: 1, latitude: 31.0, longitude: 120.0, altitude: 10),
      ];
      expect(
        inferTurnModeFromDownloadedItems(items,
            vehicleType: VehicleType.copter),
        MissionTurnMode.adaptiveCoordinated,
      );
    });

    test('Delay 不一致 → null', () {
      final items = [
        MissionItem.waypoint(
            seq: 1, latitude: 31.0, longitude: 120.0, altitude: 10, param1: 0),
        MissionItem.waypoint(
            seq: 2,
            latitude: 31.01,
            longitude: 120.01,
            altitude: 10,
            param1: 1),
      ];
      expect(
        inferTurnModeFromDownloadedItems(items,
            vehicleType: VehicleType.copter),
        isNull,
      );
    });

    test('闭合段末点与首点同坐标时不参与 Delay 统计', () {
      final items = [
        MissionItem.waypoint(
            seq: 1, latitude: 31.0, longitude: 120.0, altitude: 10, param1: 0),
        MissionItem.waypoint(
            seq: 2, latitude: 31.01, longitude: 120.01, altitude: 10, param1: 0),
        MissionItem.waypoint(
            seq: 3, latitude: 31.0, longitude: 120.0, altitude: 10, param1: 1),
      ];
      expect(
        inferTurnModeFromDownloadedItems(items,
            vehicleType: VehicleType.copter),
        MissionTurnMode.coordinated,
      );
    });
  });

  group('applyDownloadedMissionMetadata', () {
    test('下载后合并 metadata 并反推转弯模式', () {
      final downloaded = Mission(
        items: [
          MissionItem.waypoint(
            seq: 1,
            latitude: 31.0,
            longitude: 120.0,
            altitude: 10,
            param1: 1,
          ),
          MissionItem.returnToLaunch(seq: 2),
        ],
      );
      final prev = MissionMetadata(
        executionPolicy: MissionExecutionPolicy.defaults().copyWith(
          turnMode: MissionTurnMode.coordinated,
        ),
        name: '测试任务',
      );
      final out = applyDownloadedMissionMetadata(
        downloaded,
        previousMetadata: prev,
        vehicleType: VehicleType.copter,
      );
      expect(out.metadata.name, '测试任务');
      expect(out.metadata.executionPolicy.turnMode,
          MissionTurnMode.fixedPointTurn);
      expect(out.metadata.executionPolicy.finishAction,
          MissionFinishAction.rtl);
    });

    test('下载后把 CONDITION_YAW 折回航点偏航角', () {
      final downloaded = Mission(
        items: [
          MissionItem.waypoint(
            seq: 1,
            latitude: 31.0,
            longitude: 120.0,
            altitude: 10,
            param1: 1,
          ),
          MissionItem.conditionYaw(seq: 2, yawDeg: 90),
          MissionItem.returnToLaunch(seq: 3),
        ],
      );
      final out = applyDownloadedMissionMetadata(
        downloaded,
        vehicleType: VehicleType.copter,
      );
      expect(out.items.length, 2);
      expect(out.items.first.command, 16);
      expect(out.items.first.param4, 90.0);
      expect(out.items.last.command, 20);
    });

    test('本地 closedRoute=true 时下载未闭合仍保留闭合 metadata', () {
      final downloaded = Mission(
        items: [
          MissionItem.waypoint(
            seq: 1,
            latitude: 31.0,
            longitude: 120.0,
            altitude: 10,
          ),
          MissionItem.waypoint(
            seq: 2,
            latitude: 31.001,
            longitude: 120.001,
            altitude: 10,
          ),
        ],
      );
      final prev = MissionMetadata(
        executionPolicy: MissionExecutionPolicy.defaults().copyWith(
          closedRoute: true,
        ),
      );
      final out = applyDownloadedMissionMetadata(
        downloaded,
        previousMetadata: prev,
        vehicleType: VehicleType.plane,
      );
      expect(out.metadata.executionPolicy.closedRoute, isTrue);
    });
  });

  group('Copter 航点偏航角', () {
    test('非零偏航角上传时插入 CONDITION_YAW，Delay 至少 1 秒', () {
      final m = _missionWithPolicy(
        [
          MissionItem.waypoint(
            seq: 0,
            latitude: 31.0,
            longitude: 120.0,
            altitude: 10,
            param4: 90,
          ),
        ],
        MissionExecutionPolicy.defaults().copyWith(
          loopBehavior: MissionLoopBehavior.none,
        ),
      );
      final out = applyExecutionPolicyForUpload(
        m,
        vehicleType: VehicleType.copter,
      );
      expect(out.items[0].command, 16);
      expect(out.items[0].param1, 1.0);
      expect(out.items[0].param4, 90.0);
      expect(out.items[1].command, 115);
      expect(out.items[1].param1, 90.0);
      expect(out.items[1].param4, 0.0);
      expect(out.items.last.command, 20);
    });

    test('已有相同 CONDITION_YAW 时不重复插入', () {
      final m = _missionWithPolicy(
        [
          MissionItem.waypoint(
            seq: 0,
            latitude: 31.0,
            longitude: 120.0,
            altitude: 10,
            param1: 1,
            param4: 45,
          ),
          MissionItem.conditionYaw(seq: 1, yawDeg: 45),
        ],
        MissionExecutionPolicy.defaults().copyWith(
          loopBehavior: MissionLoopBehavior.none,
          finishAction: MissionFinishAction.rtl,
        ),
      );
      final out = applyExecutionPolicyForUpload(
        m,
        vehicleType: VehicleType.copter,
      );
      expect(out.items.where((e) => e.command == 115).length, 1);
    });

    test('param4=0 不插入 CONDITION_YAW', () {
      final m = _missionWithPolicy(
        [
          MissionItem.waypoint(
            seq: 0,
            latitude: 31.0,
            longitude: 120.0,
            altitude: 10,
          ),
        ],
        MissionExecutionPolicy.defaults().copyWith(
          loopBehavior: MissionLoopBehavior.none,
        ),
      );
      final out = applyExecutionPolicyForUpload(
        m,
        vehicleType: VehicleType.copter,
      );
      expect(out.items.any((e) => e.command == 115), isFalse);
    });

    test('固定翼不插入 CONDITION_YAW', () {
      final m = _missionWithPolicy(
        [
          MissionItem.waypoint(
            seq: 0,
            latitude: 31.0,
            longitude: 120.0,
            altitude: 10,
            param4: 90,
          ),
        ],
        MissionExecutionPolicy.defaults().copyWith(
          loopBehavior: MissionLoopBehavior.none,
        ),
      );
      final out = applyExecutionPolicyForUpload(
        m,
        vehicleType: VehicleType.plane,
      );
      expect(out.items.any((e) => e.command == 115), isFalse);
    });

    test('PX4 关闭展开时不插入 CONDITION_YAW', () {
      final m = _missionWithPolicy(
        [
          MissionItem.waypoint(
            seq: 0,
            latitude: 31.0,
            longitude: 120.0,
            altitude: 10,
            param4: 90,
          ),
        ],
        MissionExecutionPolicy.defaults().copyWith(
          loopBehavior: MissionLoopBehavior.none,
        ),
      );
      final out = applyExecutionPolicyForUpload(
        m,
        vehicleType: VehicleType.copter,
        expandCopterWaypointYaw: false,
      );
      expect(out.items.any((e) => e.command == 115), isFalse);
    });

    test('不转弯策略保留用户偏航角', () {
      final m = _missionWithPolicy(
        [
          MissionItem.waypoint(
            seq: 0,
            latitude: 31.0,
            longitude: 120.0,
            altitude: 10,
            param4: 180,
          ),
        ],
        MissionExecutionPolicy.defaults().copyWith(
          turnMode: MissionTurnMode.noTurn,
          loopBehavior: MissionLoopBehavior.none,
        ),
      );
      final out = applyExecutionPolicyForUpload(
        m,
        vehicleType: VehicleType.copter,
      );
      final wp = out.items.firstWhere((e) => e.command == 16);
      expect(wp.param4, 180.0);
      expect(out.items.any((e) => e.command == 115), isTrue);
    });

    test('fold 把自动 CONDITION_YAW 折回 param4', () {
      final folded = foldCopterConditionYawIntoWaypoints([
        MissionItem.waypoint(
          seq: 0,
          latitude: 31.0,
          longitude: 120.0,
          altitude: 10,
          param1: 1,
        ),
        MissionItem.conditionYaw(seq: 1, yawDeg: 270),
      ]);
      expect(folded.length, 1);
      expect(folded.first.param4, 270.0);
    });
  });

  group('syncEditorMissionEndWithPolicy', () {
    test('重复跳转+返航中间夹航点时应整表剥离后只保留一组', () {
      final base = [
        MissionItem.waypoint(seq: 1, latitude: 31.0, longitude: 120.0, altitude: 10),
        MissionItem.waypoint(seq: 2, latitude: 31.01, longitude: 120.01, altitude: 20),
        MissionItem.waypoint(seq: 3, latitude: 31.02, longitude: 120.02, altitude: 20),
        MissionItem.jump(seq: 4, targetSeq: 1, repeat: 3),
        MissionItem.returnToLaunch(seq: 5),
        MissionItem.waypoint(seq: 6, latitude: 31.0, longitude: 120.0, altitude: 10),
        MissionItem.jump(seq: 7, targetSeq: 1, repeat: 3),
        MissionItem.returnToLaunch(seq: 8),
      ];
      final policy = MissionExecutionPolicy.defaults().copyWith(
        loopBehavior: MissionLoopBehavior.finite,
        loopRepeatCount: 4,
        finishAction: MissionFinishAction.rtl,
      );
      final mission = _missionWithPolicy(base, policy);
      final out = syncEditorMissionEndWithPolicy(
        mission: mission,
        previousPolicy: policy,
        updatedMetadata: mission.metadata,
      );
      expect(out.items.where((e) => e.command == 177).length, 1);
      expect(out.items.where((e) => e.command == 20).length, 1);
      expect(out.items.last.command, 20);
      expect(out.items[out.items.length - 2].command, 177);
      // 中间夹着的普通航点保留，仅去掉重复的跳转/返航
      expect(out.items.length, 6);
    });

    test('collapseDuplicateLoopAndFinish 去掉循环内重复返航', () {
      final base = [
        MissionItem.waypoint(seq: 1, latitude: 31.0, longitude: 120.0, altitude: 10),
        MissionItem.waypoint(seq: 2, latitude: 31.01, longitude: 120.01, altitude: 20),
        MissionItem.waypoint(seq: 3, latitude: 31.02, longitude: 120.02, altitude: 20),
        MissionItem.jump(seq: 4, targetSeq: 1, repeat: 1),
        MissionItem.returnToLaunch(seq: 5),
        MissionItem.jump(seq: 6, targetSeq: 1, repeat: 1),
        MissionItem.returnToLaunch(seq: 7),
      ];
      final policy = MissionExecutionPolicy.defaults().copyWith(
        loopBehavior: MissionLoopBehavior.finite,
        loopRepeatCount: 2,
        finishAction: MissionFinishAction.rtl,
      );
      final out = collapseDuplicateLoopAndFinish(_missionWithPolicy(base, policy));
      expect(out.items.where((e) => e.command == 177).length, 1);
      expect(out.items.where((e) => e.command == 20).length, 1);
      expect(out.items.last.command, 20);
      expect(out.items[out.items.length - 2].command, 177);
      expect(out.items.where((e) => e.command == 16).length, 3);
    });

    test('结束动作为 none 时不追加返航', () {
      final base = [
        MissionItem.waypoint(seq: 1, latitude: 31.0, longitude: 120.0, altitude: 10),
      ];
      final policy = MissionExecutionPolicy.defaults().copyWith(
        loopBehavior: MissionLoopBehavior.finite,
        loopRepeatCount: 3,
        finishAction: MissionFinishAction.none,
      );
      final mission = _missionWithPolicy(base, policy);
      final out = syncEditorMissionEndWithPolicy(
        mission: mission,
        previousPolicy: policy,
        updatedMetadata: mission.metadata,
      );
      expect(out.items.where((e) => e.command == 20).length, 0);
      expect(out.items.last.command, 177);
    });

    test('missionItemMatchesCustomReturnCoordinates 匹配自定义返航 NAV', () {
      const lat = 31.05;
      const lon = 120.05;
      final meta = MissionMetadata(
        executionPolicy: MissionExecutionPolicy.defaults(),
        customReturnLatitude: lat,
        customReturnLongitude: lon,
      );
      final item = MissionItem.waypoint(
          seq: 3, latitude: lat, longitude: lon, altitude: 30);
      expect(missionItemMatchesCustomReturnCoordinates(item, meta), isTrue);
      expect(
        missionItemMatchesCustomReturnCoordinates(
          MissionItem.waypoint(
              seq: 2, latitude: 31.0, longitude: 120.0, altitude: 30),
          meta,
        ),
        isFalse,
      );
    });

    test('清除自定义返航坐标后不再插入返航 NAV 航点', () {
      const customLat = 31.05;
      const customLon = 120.05;
      final base = [
        MissionItem.waypoint(
            seq: 1, latitude: 31.0, longitude: 120.0, altitude: 10),
      ];
      final policy = MissionExecutionPolicy.defaults().copyWith(
        loopBehavior: MissionLoopBehavior.none,
        finishAction: MissionFinishAction.rtl,
        returnPoint: MissionReferencePoint.custom,
      );
      final meta = MissionMetadata(
        executionPolicy: policy,
        customReturnLatitude: customLat,
        customReturnLongitude: customLon,
      ).copyWith(clearCustomReturnCoordinates: true);
      final mission = Mission(items: base, metadata: meta);
      final out = syncEditorMissionEndWithPolicy(
        mission: mission,
        previousPolicy: policy,
        updatedMetadata: meta,
      );
      expect(out.items.where((e) => e.command == 16).length, 1);
      expect(out.items.last.command, 20);
      expect(
        out.items.any(
          (e) =>
              e.command == 16 &&
              (e.latitude - customLat).abs() < 1e-4 &&
              (e.longitude - customLon).abs() < 1e-4,
        ),
        isFalse,
      );
    });
  });

  group('applyDownloadedMissionMetadata extra', () {
    test('下载到重复跳转+返航时收成一组且返航在最后', () {
      final downloaded = Mission(
        items: [
          MissionItem.waypoint(
              seq: 1, latitude: 31.0, longitude: 120.0, altitude: 10),
          MissionItem.waypoint(
              seq: 2, latitude: 31.01, longitude: 120.01, altitude: 20),
          MissionItem.jump(seq: 3, targetSeq: 1, repeat: 1),
          MissionItem.returnToLaunch(seq: 4),
          MissionItem.jump(seq: 5, targetSeq: 1, repeat: 1),
          MissionItem.returnToLaunch(seq: 6),
        ],
      );
      final out = applyDownloadedMissionMetadata(
        downloaded,
        previousMetadata: MissionMetadata(
          executionPolicy: MissionExecutionPolicy.defaults().copyWith(
            loopBehavior: MissionLoopBehavior.finite,
            loopRepeatCount: 2,
            finishAction: MissionFinishAction.rtl,
          ),
        ),
        vehicleType: VehicleType.copter,
      );
      expect(out.items.where((e) => e.command == 177).length, 1);
      expect(out.items.where((e) => e.command == 20).length, 1);
      expect(out.items.last.command, 20);
      expect(out.items[out.items.length - 2].command, 177);
    });

    test('末尾 DO_JUMP 反推无限循环', () {
      final downloaded = Mission(
        items: [
          MissionItem.waypoint(
              seq: 1, latitude: 31.0, longitude: 120.0, altitude: 10),
          MissionItem.jump(seq: 2, targetSeq: 1, repeat: -1),
        ],
      );
      final out = applyDownloadedMissionMetadata(
        downloaded,
        vehicleType: VehicleType.copter,
      );
      expect(out.metadata.executionPolicy.loopBehavior,
          MissionLoopBehavior.infinite);
    });
  });
}
