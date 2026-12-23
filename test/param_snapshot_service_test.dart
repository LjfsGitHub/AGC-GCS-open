import 'package:agc_flutter/services/param_snapshot_service.dart';
import 'package:agc_flutter/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageService().init();
    await ParamSnapshotService.clear();
  });

  group('快照选取', () {
    test('只备份阻断级与条件级，跳过普通调参项', () {
      final all = <String, double>{
        'ATC_RAT_RLL_P': 0.1,
        'WPNAV_SPEED': 1000,
        'COMPASS_OFS_X': 5,
        'COMPASS_USE': 1,
        'BATT_VOLT_MULT': 11.2,
        'RC1_MIN': 1100,
        'GPS1_TYPE': 1,
        'SERIAL1_PROTOCOL': 23,
        'FRAME_CLASS': 1,
      };
      final picked = ParamSnapshotService.selectSnapshotParams(all);
      expect(picked.containsKey('ATC_RAT_RLL_P'), isFalse);
      expect(picked.containsKey('WPNAV_SPEED'), isFalse);
      expect(picked.containsKey('COMPASS_OFS_X'), isTrue);
      expect(picked.containsKey('RC1_MIN'), isTrue);
      expect(picked.containsKey('GPS1_TYPE'), isTrue);
      expect(picked.containsKey('SERIAL1_PROTOCOL'), isTrue);
      expect(picked.containsKey('FRAME_CLASS'), isTrue);
    });
  });

  group('快照存取', () {
    test('保存后能读回，且保留最近一份', () async {
      final params = <String, double>{
        'COMPASS_DEV_ID': 855305,
        'BATT_VOLT_MULT': 11.2,
        'RC1_MIN': 1100,
      };
      final ok = await ParamSnapshotService.save(
        sourceName: 'Y3垂起.param',
        currentParams: params,
      );
      expect(ok, isTrue);

      final list = ParamSnapshotService.loadAll();
      expect(list.length, 1);
      expect(list.first.sourceName, 'Y3垂起.param');
      expect(list.first.params['COMPASS_DEV_ID'], 855305);
      expect(list.first.params['BATT_VOLT_MULT'], 11.2);
    });

    test('最多保留 maxKeep 份，最新在前', () async {
      for (var i = 0; i < ParamSnapshotService.maxKeep + 2; i++) {
        await ParamSnapshotService.save(
          sourceName: 'cfg$i',
          currentParams: {'COMPASS_OFS_X': i.toDouble()},
        );
      }
      final list = ParamSnapshotService.loadAll();
      expect(list.length, ParamSnapshotService.maxKeep);
      expect(list.first.sourceName,
          'cfg${ParamSnapshotService.maxKeep + 1}');
    });

    test('空参数不保存', () async {
      final ok = await ParamSnapshotService.save(
        sourceName: 'empty',
        currentParams: const {},
      );
      expect(ok, isFalse);
      expect(ParamSnapshotService.loadAll(), isEmpty);
    });
  });

  group('导入后漂移检测', () {
    test('电池分压比变化超 5% 判为 critical', () {
      final drifts = ParamSnapshotService.detectDrift(
        before: {'BATT_VOLT_MULT': 11.2},
        after: {'BATT_VOLT_MULT': 21.0},
      );
      expect(drifts.length, 1);
      expect(drifts.first.name, 'BATT_VOLT_MULT');
      expect(drifts.first.severity, ParamDriftSeverity.critical);
      expect(drifts.first.category, '电池校准');
    });

    test('分压比变化小于 5% 不报', () {
      final drifts = ParamSnapshotService.detectDrift(
        before: {'BATT_VOLT_MULT': 11.2},
        after: {'BATT_VOLT_MULT': 11.3},
      );
      expect(drifts, isEmpty);
    });

    test('罗盘启用状态被改成 0 判为 critical', () {
      final drifts = ParamSnapshotService.detectDrift(
        before: {'COMPASS_USE': 1},
        after: {'COMPASS_USE': 0},
      );
      expect(drifts.single.severity, ParamDriftSeverity.critical);
      expect(drifts.single.description, 'COMPASS_USE: 1 → 0');
    });

    test('遥控器行程变化超 5% 判为 warning', () {
      final drifts = ParamSnapshotService.detectDrift(
        before: {'RC1_MIN': 1100},
        after: {'RC1_MIN': 988},
      );
      expect(drifts.single.severity, ParamDriftSeverity.warning);
      expect(drifts.single.category, '遥控器行程');
    });

    test('串口功能变化是 info，不进入显著漂移', () {
      final drifts = ParamSnapshotService.detectDrift(
        before: {'SERIAL1_PROTOCOL': 23},
        after: {'SERIAL1_PROTOCOL': 5},
      );
      expect(drifts.single.severity, ParamDriftSeverity.info);
      expect(ParamSnapshotService.significantDrifts(drifts), isEmpty);
    });

    test('机型参数变化判为 critical，且排序在前', () {
      final drifts = ParamSnapshotService.detectDrift(
        before: {'Q_ENABLE': 0, 'RC1_MIN': 1100, 'SERIAL1_PROTOCOL': 23},
        after: {'Q_ENABLE': 1, 'RC1_MIN': 988, 'SERIAL1_PROTOCOL': 5},
      );
      expect(drifts.length, 3);
      expect(drifts.first.name, 'Q_ENABLE');
      expect(drifts.first.severity, ParamDriftSeverity.critical);
      expect(drifts[1].severity, ParamDriftSeverity.warning);
      expect(drifts.last.severity, ParamDriftSeverity.info);
    });

    test('参数未变化时不产生漂移', () {
      final drifts = ParamSnapshotService.detectDrift(
        before: {'COMPASS_OFS_X': 12.5, 'RC1_MAX': 1900},
        after: {'COMPASS_OFS_X': 12.5, 'RC1_MAX': 1900},
      );
      expect(drifts, isEmpty);
    });
  });
}
