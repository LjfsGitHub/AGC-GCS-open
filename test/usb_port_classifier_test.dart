import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/utils/usb_port_classifier.dart';

/// USB 端口类型判定的回归测试。
///
/// 这些用例对应 2026-12-01 现场问题：COM8 @57600 的 900M 数传被当成
/// USB 直连，`REQUEST_DATA_STREAM(ALL, 50)` 把链路灌满，姿态延迟 9~10s、
/// MAVFTP 拉参回退逐条读取。
void main() {
  group('VID 优先于描述', () {
    test('CP210x 判为转串口桥', () {
      expect(
        UsbPortClassifier.classify(
          vendorId: 0x10C4,
          productId: 0xEA60,
          description: 'Silicon Labs CP210x USB to UART Bridge (COM8)',
        ),
        UsbPortKind.uartBridge,
      );
    });

    test('CH340 判为转串口桥', () {
      expect(
        UsbPortClassifier.classify(
          vendorId: 0x1A86,
          productId: 0x7523,
          description: 'USB-SERIAL CH340 (COM3)',
        ),
        UsbPortKind.uartBridge,
      );
    });

    test('FTDI 的“USB Serial Port”不能因为描述被误判成 CDC', () {
      expect(
        UsbPortClassifier.classify(
          vendorId: 0x0403,
          productId: 0x6001,
          description: 'USB Serial Port (COM4)',
        ),
        UsbPortKind.uartBridge,
        reason: 'VID_0403 是确定无疑的 FTDI 桥，描述里的 “Serial” 不代表 CDC',
      );
    });

    test('STM32 虚拟串口判为飞控直连', () {
      expect(
        UsbPortClassifier.classify(
          vendorId: 0x0483,
          productId: 0x5740,
          description: 'USB 串行设备 (COM5)',
        ),
        UsbPortKind.nativeCdc,
      );
    });

    test('pid.codes（ArduPilot/PX4）判为飞控直连', () {
      expect(
        UsbPortClassifier.classify(
          vendorId: 0x1209,
          productId: 0x5740,
          description: 'ArduPilot (COM6)',
        ),
        UsbPortKind.nativeCdc,
      );
    });
  });

  group('拿不到 VID 时用描述兜底', () {
    test('桥芯片关键字', () {
      for (final desc in [
        'Silicon Labs CP210x USB to UART Bridge (COM8)',
        'USB-SERIAL CH9102 (COM9)',
        'FT232R USB UART (COM10)',
        'Prolific USB-to-Serial Comm Port (COM11)',
      ]) {
        expect(
          UsbPortClassifier.classify(
            vendorId: 0,
            productId: 0,
            description: desc,
          ),
          UsbPortKind.uartBridge,
          reason: desc,
        );
      }
    });

    test('原生 CDC 关键字', () {
      for (final desc in [
        'USB 串行设备 (COM5)',
        'USB Serial Device (COM5)',
        'PX4 FMU (COM7)',
        'MAVLink (COM12)',
      ]) {
        expect(
          UsbPortClassifier.classify(
            vendorId: 0,
            productId: 0,
            description: desc,
          ),
          UsbPortKind.nativeCdc,
          reason: desc,
        );
      }
    });
  });

  group('判不出来就交给波特率', () {
    test('空元数据 → unknown', () {
      expect(
        UsbPortClassifier.classify(
          vendorId: 0,
          productId: 0,
          description: '',
        ),
        UsbPortKind.unknown,
      );
    });

    test('未知 VID + 无关描述 → unknown', () {
      expect(
        UsbPortClassifier.classify(
          vendorId: 0x9999,
          productId: 0x0001,
          description: 'COM13',
        ),
        UsbPortKind.unknown,
      );
    });

    test('虚拟串口（com0com）→ unknown', () {
      expect(
        UsbPortClassifier.classify(
          vendorId: 0,
          productId: 0,
          description: 'com0com - serial port emulator (COM20)',
        ),
        UsbPortKind.unknown,
      );
    });
  });

  group('Windows HardwareID 解析（开发机真实样本）', () {
    test('CH340 数传：USB\\VID_1A86&PID_7523&REV_8134', () {
      final (vid, pid) = UsbPortClassifier.vidPidFromHardwareIds([
        r'USB\VID_1A86&PID_7523&REV_8134',
        r'USB\VID_1A86&PID_7523',
      ]);
      expect(vid, 0x1A86);
      expect(pid, 0x7523);
      expect(
        UsbPortClassifier.classify(
          vendorId: vid,
          productId: pid,
          description: 'USB-SERIAL CH340 (COM3)',
        ),
        UsbPortKind.uartBridge,
      );
    });

    test('ArduPilot 直连：USB\\VID_1209&PID_5741&REV_0200', () {
      final (vid, pid) = UsbPortClassifier.vidPidFromHardwareIds([
        r'USB\VID_1209&PID_5741&REV_0200',
        r'USB\VID_1209&PID_5741',
      ]);
      expect(vid, 0x1209);
      expect(pid, 0x5741);
      expect(
        UsbPortClassifier.classify(
          vendorId: vid,
          productId: pid,
          description: 'ArduPilot (COM9)',
        ),
        UsbPortKind.nativeCdc,
      );
    });

    test('蓝牙串口（BTHENUM）解析不到 VID/PID', () {
      expect(
        UsbPortClassifier.vidPidFromHardwareIds([
          r'BTHENUM\{00001101-0000-1000-8000-00805f9b34fb}_LOCALMFG&0046',
        ]),
        (0, 0),
      );
      expect(
        UsbPortClassifier.classify(
          vendorId: 0,
          productId: 0,
          description: '蓝牙链接上的标准串行 (COM12)',
        ),
        UsbPortKind.unknown,
        reason: '蓝牙串口既不是飞控 CDC，也不该被当成数传桥',
      );
    });
  });
}
