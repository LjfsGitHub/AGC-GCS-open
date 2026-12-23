import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/utils/bluetooth_link_type.dart';

void main() {
  group('parseBluetoothLinkKind', () {
    test('识别扫描结果与持久化里的类型字符串', () {
      expect(parseBluetoothLinkKind('BLE'), BluetoothLinkKind.ble);
      expect(parseBluetoothLinkKind('ble'), BluetoothLinkKind.ble);
      expect(parseBluetoothLinkKind(' LE '), BluetoothLinkKind.ble);
      expect(parseBluetoothLinkKind('Classic'), BluetoothLinkKind.classic);
      expect(parseBluetoothLinkKind('spp'), BluetoothLinkKind.classic);
    });

    test('未知/缺省值不猜类型', () {
      expect(parseBluetoothLinkKind(null), BluetoothLinkKind.unknown);
      expect(parseBluetoothLinkKind(''), BluetoothLinkKind.unknown);
      expect(parseBluetoothLinkKind('Unknown'), BluetoothLinkKind.unknown);
    });
  });

  group('resolveBluetoothLinkKind', () {
    const mac = '98:40:12:0E:B3:08';

    // 真机证据（AET-405A 双模，同一 MAC）：
    // 上次用 -spp 连过之后，历史记录里 linkType=Classic，于是点 -ble 卡片
    // 也被送去走 SPP —— 实测白等 10 秒连接失败才回退 BLE。
    // 所以「设备名后缀」必须排在任何持久化类型之前。
    test('名字带 -ble 时，历史记录里的 Classic 不能把它拉去走 SPP', () {
      expect(
        resolveBluetoothLinkKind(
          persistedLinkType: 'Classic',
          name: 'AET-F405-mini-ble',
          id: mac,
        ),
        BluetoothLinkKind.ble,
      );
    });

    test('名字带 -spp 时按名字走经典蓝牙', () {
      expect(
        resolveBluetoothLinkKind(
          persistedLinkType: 'BLE',
          lastLinkIsClassic: false,
          lastLinkDeviceId: mac,
          name: 'AET-F405-mini-spp',
          id: mac,
        ),
        BluetoothLinkKind.classic,
      );
    });

    test('名字没有后缀时，持久化类型才生效', () {
      expect(
        resolveBluetoothLinkKind(
          persistedLinkType: 'BLE',
          lastLinkIsClassic: true,
          lastLinkDeviceId: mac,
          name: 'AET-F405-mini',
          id: mac,
        ),
        BluetoothLinkKind.ble,
      );
      expect(
        resolveBluetoothLinkKind(
          persistedLinkType: 'Classic',
          name: 'AET-F405-mini',
          id: mac,
        ),
        BluetoothLinkKind.classic,
      );
    });

    test('重启后：AET-F405-mini-ble 靠名字后缀判定为 BLE', () {
      // 这是用户实测出错的场景：已保存卡片只有 name + MAC，
      // 旧逻辑会把 MAC 一律当成经典蓝牙并弹出 SPP 配对框。
      expect(
        resolveBluetoothLinkKind(name: 'AET-F405-mini-ble', id: mac),
        BluetoothLinkKind.ble,
      );
      expect(
        resolveBluetoothLinkKind(name: 'AET_F405_MINI_BLE ', id: mac),
        BluetoothLinkKind.ble,
      );
    });

    test('AET-F405-mini-spp 判定为经典蓝牙', () {
      expect(
        resolveBluetoothLinkKind(name: 'AET-F405-mini-spp', id: mac),
        BluetoothLinkKind.classic,
      );
      expect(
        resolveBluetoothLinkKind(name: 'AET-H743-AIR-spp', id: mac),
        BluetoothLinkKind.classic,
      );
    });

    test('最近一次链路快照只在 deviceId 匹配时生效', () {
      expect(
        resolveBluetoothLinkKind(
          lastLinkDeviceId: mac,
          lastLinkIsClassic: false,
          name: '我的飞控',
          id: mac,
        ),
        BluetoothLinkKind.ble,
      );
      expect(
        resolveBluetoothLinkKind(
          lastLinkDeviceId: '11:22:33:44:55:66',
          lastLinkIsClassic: true,
          name: '我的飞控',
          id: mac,
        ),
        BluetoothLinkKind.unknown,
      );
    });

    test('设备名 -ble 优先于「上次连过 SPP」的链路快照', () {
      // 真机回归：上一次失败的 SPP 尝试把 lastBluetoothLink 写成 classic，
      // 旧优先级会让已保存的 -ble 卡片再次走 createBond() 配对。
      expect(
        resolveBluetoothLinkKind(
          lastLinkDeviceId: mac,
          lastLinkIsClassic: true,
          name: 'AET-F405-mini-ble',
          id: mac,
        ),
        BluetoothLinkKind.ble,
      );
      expect(
        resolveBluetoothLinkKind(
          lastLinkDeviceId: mac,
          lastLinkIsClassic: false,
          name: 'AET-F405-mini-spp',
          id: mac,
        ),
        BluetoothLinkKind.classic,
      );
    });

    test('同 MAC 的 BLE 与 SPP 可以靠持久化类型分别区分', () {
      expect(
        resolveBluetoothLinkKind(
          persistedLinkType: 'BLE',
          name: 'AET-F405-mini-ble',
          id: mac,
        ),
        BluetoothLinkKind.ble,
      );
      expect(
        resolveBluetoothLinkKind(
          persistedLinkType: 'Classic',
          name: 'AET-F405-mini-spp',
          id: mac,
        ),
        BluetoothLinkKind.classic,
      );
    });

    test('Android 的 MAC 且无任何类型信息时返回 unknown，不再误判 SPP', () {
      expect(
        resolveBluetoothLinkKind(name: 'Renamed FC', id: mac),
        BluetoothLinkKind.unknown,
      );
      expect(
        resolveBluetoothLinkKind(name: '', id: '98-40-12-0E-B3-08'),
        BluetoothLinkKind.unknown,
      );
    });

    test('Darwin / Windows 的 UUID remoteId 仍判定为 BLE', () {
      expect(
        resolveBluetoothLinkKind(
          name: 'Some FC',
          id: '12345678-1234-5678-9abc-1234567890ab',
        ),
        BluetoothLinkKind.ble,
      );
    });
  });
}
