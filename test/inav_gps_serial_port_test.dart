import 'package:agc_flutter/models/inav/inav_serial_port.dart';
import 'package:agc_flutter/models/inav/inav_serial_port_helper.dart';
import 'package:flutter_test/flutter_test.dart';

/// GPS 页「端口 / 波特率」两个下拉的保存语义回归。
///
/// 官方事实来源：
/// * `tabs/gps.html:17-24`（端口 + 波特率两个 select）
/// * `tabs/gps.js:633`：`serialPortHelper.set($port.val(), 'GPS', $baud.val())`
/// * `js/serialPortHelper.js:348-367`：
///   `clearByFunction('GPS')` → `config.functions = ['GPS']` →
///   `config.sensors_baudrate = baudrate`
void main() {
  InavSerialPort port(int id, {int mask = 0, int sensors = 115200}) =>
      InavSerialPort(
        identifier: id,
        functionMask: mask,
        mspBaud: 115200,
        sensorsBaud: sensors,
        telemetryBaud: 0,
        peripheralsBaud: 19200,
      );

  group('inavPortsWithGps（serialPortHelper.set 的纯函数版）', () {
    test('目标端口功能整组替换成仅 GPS，并写入 sensors 波特率', () {
      final ports = [
        port(0, mask: inavMaskSet(0, 'GPS', true)), // UART1 原本是 GPS
        port(1, mask: inavMaskSet(0, 'TELEMETRY', true)),
      ];
      final out = inavPortsWithGps(ports, portId: 1, baud: 57600);
      expect(inavMaskHas(out[1].functionMask, 'GPS'), isTrue);
      expect(inavMaskHas(out[1].functionMask, 'TELEMETRY'), isFalse,
          reason: '官方 functions=[\'GPS\'] 会覆盖原功能');
      expect(out[1].sensorsBaud, 57600);
    });

    test('清掉其它端口的 GPS 位（clearByFunction）', () {
      final ports = [
        port(0, mask: inavMaskSet(0, 'GPS', true)),
        port(1, mask: inavMaskSet(0, 'GPS', true)),
      ];
      final out = inavPortsWithGps(ports, portId: 1, baud: 115200);
      expect(inavMaskHas(out[0].functionMask, 'GPS'), isFalse);
      expect(inavMaskHas(out[1].functionMask, 'GPS'), isTrue);
    });

    test('其它端口/其它功能不受影响', () {
      final ports = [
        port(0, mask: inavMaskSet(0, 'TELEMETRY', true)),
        port(2, mask: inavMaskSet(0, 'RX_SERIAL', true)),
      ];
      final out = inavPortsWithGps(ports, portId: 0, baud: 9600);
      expect(inavMaskHas(out[1].functionMask, 'RX_SERIAL'), isTrue);
      expect(out[1].sensorsBaud, 115200);
    });

    test('端口表为空时不抛异常', () {
      expect(inavPortsWithGps(const [], portId: 3, baud: 115200), isEmpty);
    });
  });

  group('GPS 波特率候选（serialPortHelper.bauds.sensors）', () {
    test('是 sensors 组，不含 AUTO(0)，最高 230400', () {
      expect(inavBaudsSensor, isNot(contains(0)));
      expect(inavBaudsSensor, contains(115200));
      expect(inavBaudsSensor.last, 230400);
      // 与官方 `serialPortHelper.js:181-188` 的 sensors 表一致。
      expect(inavBaudsSensor,
          <int>[9600, 19200, 38400, 57600, 115200, 230400]);
    });
  });
}
