import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/utils/bluetooth_device_filter.dart';

void main() {
  group('isAetFlightControllerBluetoothName', () {
    test('AET 家族的双模飞控广播名都算飞控', () {
      for (final name in <String>[
        'AET-F405-mini-ble',
        'AET-F405-mini-spp',
        'AET_F405_MINI_BLE',
        'AET-H743-AIR-ble',
        'AET-H743-SPP',
        'AET-405A-SPP',
        'AET-U7',
        'AET-405-MINI',
        '405MINI',
        'aet-405mini',
      ]) {
        expect(isAetFlightControllerBluetoothName(name), isTrue,
            reason: '$name 应视为 AET 飞控');
      }
    });

    test('配套模块与串口透传桥也算飞控链路', () {
      for (final name in <String>[
        'WYNH-MLRS-SPP',
        'HC-05',
        'hc06',
        'SPP-CA',
      ]) {
        expect(isAetFlightControllerBluetoothName(name), isTrue,
            reason: '$name 应视为飞控链路');
      }
    });

    test('常见消费设备不进飞控卡片', () {
      for (final name in <String>[
        'midea',
        'MI TV 4A',
        'JBL Flip 5',
        'Redmi Buds 4',
        'HUAWEI Band 8',
        'AETNA', // 以 aet 开头但不是独立词，不能误判
        'MY-SPPEAKER', // spp 后面还有字母，不是独立词
        '',
        '   ',
      ]) {
        expect(isAetFlightControllerBluetoothName(name), isFalse,
            reason: '$name 不应进飞控卡片');
      }
    });

    test('零宽字符与首尾空白不影响判定', () {
      expect(isAetFlightControllerBluetoothName('\u200BAET-F405-mini-ble\uFEFF '),
          isTrue);
      expect(isAetFlightControllerBluetoothName(' \u200Bmidea '), isFalse);
    });
  });

  group('isVisibleInBluetoothFlightControllerCards', () {
    test('经典蓝牙 SPP 不再套 AET 名称白名单：BluetoothV4.0 等也要显示', () {
      for (final name in <String>[
        'BluetoothV4.0',
        'Bluetooth SPP',
        'AET-H743-SPP',
        'Ratau5 S8U S1',
        'HC-05',
      ]) {
        expect(
          isVisibleInBluetoothFlightControllerCards(
            name: name,
            isClassic: true,
          ),
          isTrue,
          reason: '$name 是 SPP/经典蓝牙，搜索界面必须能看到',
        );
      }
    });

    test('BLE 扫描噪声设备仍被过滤，不进飞控卡片', () {
      for (final name in <String>[
        'HUAWEI MediaPad M5 lite',
        'Kia Motors',
        'Bluetooth Audio',
        'BBLPrinter',
        'DESKTOP-Q62G874',
        'JBL Flip 5',
        'midea',
      ]) {
        expect(
          isVisibleInBluetoothFlightControllerCards(
            name: name,
            isClassic: false,
          ),
          isFalse,
          reason: '$name 是普通 BLE 外设，不该出现在搜索卡片里',
        );
      }
    });

    test('BLE 的 AET 飞控仍显示', () {
      expect(
        isVisibleInBluetoothFlightControllerCards(
          name: 'AET-1H743-Basic-ble',
          isClassic: false,
        ),
        isTrue,
      );
    });

    test('已保存设备一律显示：即使广播名是通用名也算数', () {
      for (final name in <String>['BluetoothV4.0', '我的飞控', 'HC-05']) {
        expect(
          isVisibleInBluetoothFlightControllerCards(
            name: name,
            isClassic: false,
            alreadySaved: true,
          ),
          isTrue,
          reason: '$name 已经真正连接成功过，不应被名称白名单藏掉',
        );
      }
    });

    test('空名/纯零宽字符不显示', () {
      expect(
        isVisibleInBluetoothFlightControllerCards(
          name: ' \u200B\uFEFF ',
          isClassic: true,
          alreadySaved: true,
        ),
        isFalse,
      );
    });
  });
}
