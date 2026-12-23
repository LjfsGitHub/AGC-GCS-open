import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:agc_flutter/services/ap_enum_catalog_service.dart';

/// 锁住三件事：
/// 1. 同一 code 在 Plane / Copter 下不能被当成同一个意思
/// 2. 机型映射与固件版本解析
/// 3. A 级安全参数的枚举中文覆盖率
void main() {
  // _bundleTest 走 rootBundle 读 assets/，没有 binding 时 Future 永远不完成，
  // 表现为「did not complete」并把后面的用例一起拖死。
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, dynamic> params;

  setUpAll(() {
    final raw = File('assets/ap_enum_catalog.json').readAsStringSync();
    final decoded = json.decode(raw) as Map<String, dynamic>;
    params = decoded['params'] as Map<String, dynamic>;
  });

  group('固件版本解析', () {
    test('标准三段', () {
      expect(ApEnumCatalogService.parseFirmwareVersion('4.7.2'), (4, 7, 2));
    });

    test('带后缀', () {
      expect(ApEnumCatalogService.parseFirmwareVersion('ArduPlane V4.5.7 (abc)'),
          (4, 5, 7));
    });

    test('两段', () {
      expect(ApEnumCatalogService.parseFirmwareVersion('4.6'), (4, 6, 0));
    });

    test('非法输入返回 null', () {
      expect(ApEnumCatalogService.parseFirmwareVersion(''), isNull);
      expect(ApEnumCatalogService.parseFirmwareVersion(null), isNull);
      expect(ApEnumCatalogService.parseFirmwareVersion('unknown'), isNull);
    });
  });

  group('机型映射', () {
    test('固定翼/多旋翼/车', () {
      expect(ApEnumCatalogService.vehicleOf(1), 'Plane');
      expect(ApEnumCatalogService.vehicleOf(2), 'Copter');
      expect(ApEnumCatalogService.vehicleOf(5), 'Rover');
      expect(ApEnumCatalogService.vehicleOf(10), 'Rover');
    });

    test('未知机型返回 null，不猜', () {
      expect(ApEnumCatalogService.vehicleOf(99), isNull);
      expect(ApEnumCatalogService.vehicleOf(null), isNull);
    });
  });

  group('电池失效动作不串机型', () {
    Map plane() => params['BATT_FS_LOW_ACT']['Plane'] as Map;
    Map copter() => params['BATT_FS_LOW_ACT']['Copter'] as Map;
    Map rover() => params['BATT_FS_LOW_ACT']['Rover'] as Map;

    test('Plane: 1=RTL 2=Land', () {
      expect(plane()['1'][0], 'RTL');
      expect(plane()['1'][1], '返航');
      expect(plane()['2'][0], 'Land');
      expect(plane()['2'][1], '降落');
    });

    test('Copter: 1=Land 2=RTL（与固定翼相反）', () {
      expect(copter()['1'][0], 'Land');
      expect(copter()['2'][0], 'RTL');
    });

    test('Rover: 2=Hold', () {
      expect(rover()['2'][0], 'Hold');
    });

    test('三种机型都有中文', () {
      for (final m in [plane(), copter(), rover()]) {
        for (final v in m.values) {
          expect(v, isA<List>());
          expect((v as List).length, 2, reason: '每个枚举项都应带中文');
          expect(v[1], isNotEmpty);
        }
      }
    });
  });

  group('飞行模式不串机型', () {
    test('FLTMODE1 code0 在 Plane 是 Manual、Copter 是 Stabilize', () {
      final plane = params['FLTMODE1']['Plane'] as Map;
      final copter = params['FLTMODE1']['Copter'] as Map;
      expect(plane['0'][0], 'Manual');
      expect(plane['0'][1], '手动');
      expect(copter['0'][0], 'Stabilize');
      expect(copter['0'][1], '自稳');
    });
  });

  group('A 级安全参数中文覆盖', () {
    const required = [
      'BATT_FS_LOW_ACT',
      'BATT_FS_CRT_ACT',
      'FENCE_ACTION',
      'INITIAL_MODE',
      'FLTMODE1',
    ];

    test('三机型枚举项均带中文', () {
      for (final name in required) {
        final entry = params[name] as Map<String, dynamic>;
        for (final veh in ['Plane', 'Copter', 'Rover']) {
          final values = entry[veh];
          if (values is! Map) continue;
          values.forEach((code, v) {
            expect((v as List).length, 2,
                reason: '$name/$veh/$code 缺少中文，en=${v[0]}');
          });
        }
      }
    });
  });

  _bundleTest();

  test('catalog 规模合理', () {
    expect(params.length, greaterThan(1000));
    expect(params.containsKey('BATT_FS_LOW_ACT'), isTrue);
    expect(params.containsKey('FLTMODE6'), isTrue);
  });
}

// 端到端：确认 pubspec 声明生效、运行时真能从 bundle 加载
void _bundleTest() {
  test('catalog 可从 bundle 加载并按机型取值', () async {
    await ApEnumCatalogService.instance.ensureLoaded();
    expect(ApEnumCatalogService.instance.isLoaded, isTrue,
        reason: 'assets/ap_enum_catalog.json 未被 pubspec 打包');

    final plane =
        ApEnumCatalogService.instance.options('BATT_FS_LOW_ACT', mavType: 1);
    final copter =
        ApEnumCatalogService.instance.options('BATT_FS_LOW_ACT', mavType: 2);
    expect(plane, isNotNull);
    expect(copter, isNotNull);
    expect(plane!.firstWhere((e) => e.code == 1).en, 'RTL');
    expect(copter!.firstWhere((e) => e.code == 1).en, 'Land');
    expect(plane.firstWhere((e) => e.code == 1).zh, '返航');
    expect(ApEnumCatalogService.instance.zhOf('RTL'), '返航');
  });
}
