import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/utils/usb_port_priority.dart';

/// USB 端口排序 / 分档的回归测试。
///
/// 对应 2026-12-05 现场问题：用户点开「端口」下拉，最上面全是
/// `COM5 (蓝牙链接上的标准串行)`，真正的飞控 `COM22 (Betaflight STM32F405)`
/// 排在最后一行，容易选错口，也让人以为软件没识别出飞控。
void main() {
  Map<String, dynamic> dev({
    required String name,
    String description = '',
    int vid = 0,
    int pid = 0,
    String type = 'USB',
    String serial = '',
  }) =>
      {
        'name': name,
        'deviceName': name,
        'description': description,
        'vendorId': vid,
        'productId': pid,
        'type': type,
        if (serial.isNotEmpty) 'serialNumber': serial,
      };

  group('分档', () {
    test('蓝牙 SPP 串口排最后，即使名字里有“串行”', () {
      final d = dev(
        name: 'COM5',
        description: '蓝牙链接上的标准串行 (COM5)',
        type: '蓝牙',
      );
      expect(UsbPortPriority.tierOf(d), UsbPortTier.bluetooth);
    });

    test('描述带飞控型号 → flightController', () {
      for (final desc in [
        'Betaflight STM32F405 (COM22)',
        'ArduPilot (COM6)',
        'AET-H743-Basic (COM9)',
        'Pixhawk 4 (COM3)',
        'INAV (COM4)',
      ]) {
        expect(
          UsbPortPriority.tierOf(dev(name: 'COM22', description: desc)),
          UsbPortTier.flightController,
          reason: desc,
        );
      }
    });

    test('只报 STM32 驱动名 → nativeCdc（仍应排在数传前面）', () {
      final d = dev(
        name: 'COM5',
        description: 'STMicroelectronics Virtual COM Port (COM5)',
        vid: 0x0483,
        pid: 0x5740,
      );
      expect(UsbPortPriority.tierOf(d), UsbPortTier.nativeCdc);
    });

    test('CH340 / CP210x 数传 → bridge', () {
      expect(
        UsbPortPriority.tierOf(dev(
          name: 'COM3',
          description: 'USB-SERIAL CH340 (COM3)',
          vid: 0x1A86,
          pid: 0x7523,
        )),
        UsbPortTier.bridge,
      );
      expect(
        UsbPortPriority.tierOf(dev(
          name: 'COM8',
          description: 'Silicon Labs CP210x USB to UART Bridge (COM8)',
          vid: 0x10C4,
          pid: 0xEA60,
        )),
        UsbPortTier.bridge,
      );
    });

    test('com0com 虚拟串口 → virtualPort', () {
      expect(
        UsbPortPriority.tierOf(dev(
          name: 'COM10',
          description: 'com0com - bus for serial port pair emulator 0',
        )),
        UsbPortTier.virtualPort,
      );
    });

    test('有缓存板名 → 直接当飞控，不论驱动名多通用', () {
      final d = dev(
        name: 'COM5',
        description: 'STMicroelectronics Virtual COM Port (COM5)',
        vid: 0x0483,
        pid: 0x5740,
      );
      expect(
        UsbPortPriority.tierOf(d, cachedFcName: 'AET-H743-Basic'),
        UsbPortTier.flightController,
      );
    });

    test('关键词按词首匹配，不误伤含 aet 的普通单词', () {
      expect(
        UsbPortPriority.looksLikeFlightControllerText('Aerated water sensor'),
        isFalse,
      );
      expect(
        UsbPortPriority.looksLikeFlightControllerText('AET405MINI'),
        isTrue,
      );
    });
  });

  group('排序', () {
    test('飞控 > 原生 CDC > 转串口桥 > 未知 > 虚拟 > 蓝牙', () {
      final devices = [
        dev(name: 'COM5', description: '蓝牙链接上的标准串行 (COM5)', type: '蓝牙'),
        dev(
          name: 'COM3',
          description: 'USB-SERIAL CH340 (COM3)',
          vid: 0x1A86,
          pid: 0x7523,
        ),
        dev(name: 'COM10', description: 'com0com emulator (COM10)'),
        dev(
          name: 'COM22',
          description: 'Betaflight STM32F405 (COM22)',
        ),
        dev(
          name: 'COM6',
          description: 'STMicroelectronics Virtual COM Port (COM6)',
          vid: 0x0483,
          pid: 0x5740,
        ),
        dev(name: 'COM12', description: 'Some Unknown Port (COM12)'),
      ];
      final sorted = UsbPortPriority.sortDevices(devices);
      expect(
        sorted.map((e) => e['name']).toList(),
        ['COM22', 'COM6', 'COM3', 'COM12', 'COM10', 'COM5'],
      );
    });

    test('同档按 COM 号升序，不按字符串（COM10 不能排在 COM3 前）', () {
      final devices = [
        dev(name: 'COM10', description: 'Some Unknown Port (COM10)'),
        dev(name: 'COM3', description: 'Some Unknown Port (COM3)'),
        dev(name: 'COM2', description: 'Some Unknown Port (COM2)'),
      ];
      final sorted = UsbPortPriority.sortDevices(devices);
      expect(sorted.map((e) => e['name']).toList(), ['COM2', 'COM3', 'COM10']);
    });

    test('不修改传入列表', () {
      final devices = [
        dev(name: 'COM5', description: '蓝牙链接上的标准串行 (COM5)', type: '蓝牙'),
        dev(name: 'COM22', description: 'ArduPilot (COM22)'),
      ];
      final before = devices.map((e) => e['name']).toList();
      UsbPortPriority.sortDevices(devices);
      expect(devices.map((e) => e['name']).toList(), before);
    });

    test('缓存板名会影响排序（COM 号大的飞控仍排第一）', () {
      final devices = [
        dev(name: 'COM2', description: 'USB-SERIAL CH340 (COM2)', vid: 0x1A86),
        dev(
          name: 'COM20',
          description: 'STMicroelectronics Virtual COM Port (COM20)',
          vid: 0x0483,
          serial: 'ABCD1234',
        ),
      ];
      final sorted = UsbPortPriority.sortDevices(
        devices,
        cachedFcNameOf: (d) => d['name'] == 'COM20' ? 'AET-H743-Air' : null,
      );
      expect(sorted.first['name'], 'COM20');
    });
  });

  group('自动选口的分数', () {
    test('飞控 > 原生 CDC > 数传 > 未知 > 蓝牙', () {
      final fc = UsbPortPriority.autoSelectScore(
        dev(name: 'COM22', description: 'ArduPilot (COM22)'),
      );
      final cdc = UsbPortPriority.autoSelectScore(dev(
        name: 'COM6',
        description: 'STMicroelectronics Virtual COM Port (COM6)',
        vid: 0x0483,
      ));
      final bridge = UsbPortPriority.autoSelectScore(
        dev(name: 'COM3', description: 'USB-SERIAL CH340 (COM3)', vid: 0x1A86),
      );
      final unknown = UsbPortPriority.autoSelectScore(
        dev(name: 'COM12', description: 'Some Port (COM12)'),
      );
      final bt = UsbPortPriority.autoSelectScore(
        dev(name: 'COM5', description: '蓝牙链接上的标准串行 (COM5)', type: '蓝牙'),
      );
      expect(fc, greaterThan(cdc));
      expect(cdc, greaterThan(bridge));
      expect(bridge, greaterThan(unknown));
      expect(unknown, greaterThan(bt));
    });
  });

  group('硬件指纹（换 USB 口后仍能查到板名）', () {
    test('VID+PID+有效序列号', () {
      expect(
        UsbPortPriority.deviceFingerprint(dev(
          name: 'COM22',
          vid: 0x1209,
          pid: 0x5741,
          serial: '3A0045000A51393335363839',
        )),
        '4617_22337_3A0045000A51393335363839',
      );
    });

    test('ST 默认占位序列号 0X8000000 不可用', () {
      expect(
        UsbPortPriority.deviceFingerprint(dev(
          name: 'COM5',
          vid: 0x0483,
          pid: 0x5740,
          serial: '0X8000000',
        )),
        isNull,
      );
    });

    test('没有序列号 / 没有 VID 时返回 null（退回按 COM 号）', () {
      expect(
        UsbPortPriority.deviceFingerprint(dev(name: 'COM7', vid: 0x0483)),
        isNull,
      );
      expect(
        UsbPortPriority.deviceFingerprint(
            dev(name: 'COM7', vid: 0, serial: 'ABCD1234')),
        isNull,
      );
    });

    test('实例后缀 &0 会被去掉', () {
      expect(
        UsbPortPriority.deviceFingerprint(dev(
          name: 'COM7',
          vid: 0x1209,
          pid: 0x5741,
          serial: 'ABC123&0',
        )),
        '4617_22337_ABC123',
      );
    });
  });

  group('自动连接兜底（只放行几乎确定是飞控的 CDC）', () {
    test('STM32 / pid.codes 原生 CDC 放行', () {
      for (final vid in [0x0483, 0x1209, 0x26AC, 0x3162, 0x2DAE]) {
        expect(
          UsbPortPriority.isLikelyFlightControllerCdc(dev(
            name: 'COM7',
            description: 'USB 串行设备 (COM7)',
            vid: vid,
            pid: 0x5740,
          )),
          isTrue,
          reason: 'VID 0x${vid.toRadixString(16)}',
        );
      }
    });

    test('RP2040 / NXP 开发板不放行（会反复连一块不说 MAVLink 的板子）', () {
      for (final vid in [0x2E8A, 0x1FC9]) {
        expect(
          UsbPortPriority.isLikelyFlightControllerCdc(dev(
            name: 'COM8',
            description: 'USB 串行设备 (COM8)',
            vid: vid,
            pid: 0x0001,
          )),
          isFalse,
          reason: 'VID 0x${vid.toRadixString(16)}',
        );
      }
    });

    test('CH340 数传不放行', () {
      expect(
        UsbPortPriority.isLikelyFlightControllerCdc(dev(
          name: 'COM3',
          description: 'USB-SERIAL CH340 (COM3)',
          vid: 0x1A86,
          pid: 0x7523,
        )),
        isFalse,
      );
    });

    test('蓝牙串口不放行', () {
      expect(
        UsbPortPriority.isLikelyFlightControllerCdc(dev(
          name: 'COM5',
          description: '蓝牙链接上的标准串行 (COM5)',
          type: '蓝牙',
          vid: 0x0000,
        )),
        isFalse,
      );
    });

    test('描述里明确写了 ArduPilot 就连（与 VID 无关）', () {
      expect(
        UsbPortPriority.isLikelyFlightControllerCdc(dev(
          name: 'COM9',
          description: 'ArduPilot (COM9)',
          vid: 0x9999,
        )),
        isTrue,
      );
    });
  });

  group('开发机真实样本（2026-12-05 Get-CimInstance Win32_PnPEntity）', () {
    final realDevices = <Map<String, dynamic>>[
      dev(
        name: 'COM3',
        description: 'USB-SERIAL CH340 (COM3)',
        vid: 0x1A86,
        pid: 0x7523,
      ),
      dev(
        name: 'COM12',
        description: '蓝牙链接上的标准串行 (COM12)',
        type: '蓝牙',
      ),
      dev(
        name: 'COM6',
        description: '蓝牙链接上的标准串行 (COM6)',
        type: '蓝牙',
      ),
      dev(
        name: 'COM16',
        description: '蓝牙链接上的标准串行 (COM16)',
        type: '蓝牙',
      ),
      dev(
        name: 'COM13',
        description: '蓝牙链接上的标准串行 (COM13)',
        type: '蓝牙',
      ),
      dev(
        name: 'COM5',
        description: 'STMicroelectronics Virtual COM Port (COM5)',
        vid: 0x0483,
        pid: 0x5740,
        serial: '0X8000000',
      ),
      dev(
        name: 'COM10',
        description:
            'com0com - bus for serial port pair emulator 0 (COM10 <-> COM11)',
      ),
    ];

    test('飞控（STM32 驱动名）排第一，蓝牙残影全在后面', () {
      final sorted = UsbPortPriority.sortDevices(realDevices);
      expect(sorted.map((e) => e['name']).toList(), [
        'COM5', // STM32 CDC（飞控）
        'COM3', // CH340 数传
        'COM10', // com0com 虚拟
        'COM6', // 蓝牙
        'COM12',
        'COM13',
        'COM16',
      ]);
    });

    test('自动选口选中 COM5 而不是 COM3/COM12', () {
      Map<String, dynamic>? best;
      var bestScore = -1;
      for (final d in realDevices) {
        final s = UsbPortPriority.autoSelectScore(d);
        if (s > bestScore) {
          bestScore = s;
          best = d;
        }
      }
      expect(best?['name'], 'COM5');
    });

    test('COM5 的占位序列号不用于指纹，退回按 COM 号查缓存', () {
      expect(
        UsbPortPriority.deviceFingerprint(realDevices[5]),
        isNull,
      );
    });
  });

  group('ArduPilot SLCAN（CAN 接口，不是 MAVLink）', () {
    Map<String, dynamic> slcan({String name = 'COM14'}) => dev(
          name: name,
          description: 'ArduPilot SLCAN ($name)',
          vid: 0x1209,
          pid: 0x5741,
        );

    test('SLCAN 不能被关键词 ardupilot 抬成飞控档', () {
      expect(UsbPortPriority.tierOf(slcan()), UsbPortTier.slcan);
      expect(
        UsbPortPriority.looksLikeFlightControllerText('ArduPilot SLCAN'),
        isFalse,
      );
    });

    test('MAVLink 口排第一，SLCAN 降权到后面（即使 COM 号更小）', () {
      final devices = [
        slcan(name: 'COM13'),
        dev(name: 'COM14', description: 'ArduPilot MAVLink (COM14)'),
        dev(
          name: 'COM12',
          description: '蓝牙链接上的标准串行 (COM12)',
          type: '蓝牙',
        ),
      ];
      final sorted = UsbPortPriority.sortDevices(devices);
      expect(sorted.map((e) => e['name']).toList(), [
        'COM14',
        'COM13',
        'COM12',
      ]);
    });

    test('自动选口不会选中 SLCAN', () {
      final mavlink = dev(name: 'COM13', description: 'ArduPilot MAVLink (COM13)');
      expect(
        UsbPortPriority.autoSelectScore(mavlink),
        greaterThan(UsbPortPriority.autoSelectScore(slcan())),
      );
    });

    test('「可信飞控口」只认 flightController / nativeCdc', () {
      expect(
        UsbPortPriority.isTrustedFlightControllerPort(
            dev(name: 'COM13', description: 'ArduPilot MAVLink (COM13)')),
        isTrue,
      );
      expect(
        UsbPortPriority.isTrustedFlightControllerPort(dev(
          name: 'COM5',
          description: 'STMicroelectronics Virtual COM Port (COM5)',
          vid: 0x0483,
          pid: 0x5740,
        )),
        isTrue,
      );
      expect(
        UsbPortPriority.isTrustedFlightControllerPort(dev(
          name: 'COM3',
          description: '蓝牙链接上的标准串行 (COM3)',
          type: '蓝牙',
        )),
        isFalse,
      );
      expect(UsbPortPriority.isTrustedFlightControllerPort(slcan()), isFalse);
      expect(
        UsbPortPriority.isTrustedFlightControllerPort(dev(
          name: 'COM3',
          description: 'USB-SERIAL CH340 (COM3)',
          vid: 0x1A86,
          pid: 0x7523,
        )),
        isFalse,
      );
      expect(
        UsbPortPriority.isTrustedFlightControllerPort(
            dev(name: 'COM12', description: 'Some Port (COM12)')),
        isFalse,
      );
    });
  });

  group('脏缓存板名回归（CH340 被缓存成 USB-SERIAL CH340）', () {
    final ch340 = dev(
      name: 'COM3',
      description: 'USB-SERIAL CH340 (COM3)',
      vid: 0x1A86,
      pid: 0x7523,
    );
    final stmVcp = dev(
      name: 'COM25',
      description: 'STMicroelectronics Virtual COM Port (COM25)',
      vid: 0x0483,
      pid: 0x5740,
    );

    test('驱动名不算可用缓存板名', () {
      for (final bad in [
        null,
        '',
        ' ',
        'COM3',
        'USB-SERIAL CH340',
        'STMicroelectronics Virtual COM Port',
        'USB 串行设备',
        'USB Serial Port',
      ]) {
        expect(
          UsbPortPriority.isUsableCachedFcName(bad),
          isFalse,
          reason: '$bad',
        );
      }
      for (final ok in ['AET-H743-Basic', 'AET-AT405A', 'Pixhawk 4']) {
        expect(UsbPortPriority.isUsableCachedFcName(ok), isTrue, reason: ok);
      }
    });

    test('脏缓存不会把 CH340 抬成飞控档', () {
      expect(
        UsbPortPriority.tierOf(ch340, cachedFcName: 'USB-SERIAL CH340'),
        UsbPortTier.bridge,
      );
      expect(
        UsbPortPriority.isTrustedFlightControllerPort(ch340,
            cachedFcName: 'USB-SERIAL CH340'),
        isFalse,
      );
    });

    test('即使 CH340 缓存了真实板名（数传连过），也不压过原生 CDC', () {
      final scored = [
        (ch340, UsbPortPriority.autoSelectScore(ch340,
            cachedFcName: 'AET-H743-Basic')),
        (stmVcp, UsbPortPriority.autoSelectScore(stmVcp)),
      ];
      expect(scored[0].$2, lessThan(scored[1].$2));
      final sorted = UsbPortPriority.sortDevices(
        [ch340, stmVcp],
        cachedFcNameOf: (d) =>
            d['name'] == 'COM3' ? 'AET-H743-Basic' : null,
      );
      expect(sorted.map((e) => e['name']).toList(), ['COM25', 'COM3']);
    });

    test('COM3 脏缓存时 COM25（真实 CDC）排第一且被自动选中', () {
      final cachedOf = (Map<String, dynamic> d) =>
          d['name'] == 'COM3' ? 'USB-SERIAL CH340' : null;
      final sorted = UsbPortPriority.sortDevices(
        [ch340, stmVcp],
        cachedFcNameOf: cachedOf,
      );
      expect(sorted.map((e) => e['name']).toList(), ['COM25', 'COM3']);
      final best = sorted
          .map((d) => MapEntry(d,
              UsbPortPriority.autoSelectScore(d, cachedFcName: cachedOf(d))))
          .reduce((a, b) => a.value >= b.value ? a : b);
      expect(best.key['name'], 'COM25');
    });

    test('STM32 CDC 缓存了通用驱动名时仍保留 nativeCdc 档', () {
      expect(
        UsbPortPriority.tierOf(stmVcp,
            cachedFcName: 'STMicroelectronics Virtual COM Port'),
        UsbPortTier.nativeCdc,
      );
      expect(
        UsbPortPriority.isTrustedFlightControllerPort(stmVcp,
            cachedFcName: 'STMicroelectronics Virtual COM Port'),
        isTrue,
      );
    });
  });

  group('通用驱动名识别（不能当板名缓存）', () {
    test('常见驱动友好名全部算通用', () {
      for (final label in [
        'STMicroelectronics Virtual COM Port',
        'USB 串行设备',
        'USB Serial Device',
        'USB Serial Port',
        'ArduPilot ChibiOS',
        '蓝牙链接上的标准串行',
        'com0com - serial port emulator',
      ]) {
        expect(
          UsbPortPriority.isGenericDriverLabel(label),
          isTrue,
          reason: label,
        );
      }
    });

    test('真实板名不算通用', () {
      for (final label in [
        'AET-H743-Basic',
        'Betaflight STM32F405',
        'Pixhawk 4',
      ]) {
        expect(
          UsbPortPriority.isGenericDriverLabel(label),
          isFalse,
          reason: label,
        );
      }
    });
  });
}
