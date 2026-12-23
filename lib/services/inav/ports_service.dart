import 'dart:typed_data';

import '../../models/inav/inav_serial_port.dart';
import '../../protocol/msp/msp_frame.dart';
import '../msp/msp_client.dart';
import '../msp/msp_codes.dart';

class InavPortsService {
  final MspClient _client;

  InavPortsService(this._client);

  /// 参考 INAV Configurator:
  /// - bytesPerPort = 1 + 4 + 4
  /// - identifier: u8
  /// - functionMask: u32 little endian
  /// - baud indexes: 4 bytes（msp/sensors/telemetry/peripherals），每个是 BAUD_RATES 表的索引
  ///
  /// 这里我们直接用“实际 baud 值”存储；编码时再映射回 index。
  Future<List<InavSerialPort>> loadPorts() async {
    final resp = await _client.request(
      code: MspCodes.msp2CfSerialConfig,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 1500),
      retries: 2,
    );
    final data = resp.payload;
    const bytesPerPort = 9;
    final count = data.length ~/ bytesPerPort;
    final bd = ByteData.sublistView(data);
    final ports = <InavSerialPort>[];
    for (var i = 0; i < count; i++) {
      final base = i * bytesPerPort;
      final identifier = bd.getUint8(base);
      final functionMask = bd.getUint32(base + 1, Endian.little);
      final mspIdx = bd.getUint8(base + 5);
      final sensorsIdx = bd.getUint8(base + 6);
      final telemetryIdx = bd.getUint8(base + 7);
      final peripheralsIdx = bd.getUint8(base + 8);
      ports.add(
        InavSerialPort(
          identifier: identifier,
          functionMask: functionMask,
          mspBaud: baudRates[mspIdx.clamp(0, baudRates.length - 1)],
          sensorsBaud: baudRates[sensorsIdx.clamp(0, baudRates.length - 1)],
          telemetryBaud: baudRates[telemetryIdx.clamp(0, baudRates.length - 1)],
          peripheralsBaud:
              baudRates[peripheralsIdx.clamp(0, baudRates.length - 1)],
        ),
      );
    }
    return ports;
  }

  /// 官方 `tabs/ports.js:244-307` 的保存口径：先剔掉非 USB VCP 的端口，再按 DOM
  /// 重建 `SERIAL_CONFIG` —— functions 数组的收集顺序是「复选(Data/RX) →
  /// telemetry → peripherals → sensors」（`:259-276`），但 `MSPHelper.js:841-861`
  /// 会把它压成 u32 功能掩码再发，**收集顺序不影响落盘结果**；所以这里直接发
  /// 掩码，不做同名的数组中转。USB VCP（identifier 20）随整体原样回写，
  /// 与官方保留该条目的行为一致（`ports.js:247`）。
  Future<void> savePorts(List<InavSerialPort> ports) async {
    final b = BytesBuilder(copy: false);
    for (final p in ports) {
      b.addByte(p.identifier & 0xFF);
      final bd4 = ByteData(4)..setUint32(0, p.functionMask, Endian.little);
      b.add(bd4.buffer.asUint8List());
      b.addByte(_baudIndex(p.mspBaud));
      b.addByte(_baudIndex(p.sensorsBaud));
      b.addByte(_baudIndex(p.telemetryBaud));
      b.addByte(_baudIndex(p.peripheralsBaud));
    }
    await _client.request(
      code: MspCodes.msp2SetCfSerialConfig,
      payload: b.takeBytes(),
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 2000),
      retries: 2,
    );
  }

  Future<void> commit() => _client
      .request(
        code: MspCodes.mspEepromWrite,
        version: MspProtocolVersion.v2,
        timeout: const Duration(seconds: 5),
        retries: 1,
      )
      .then((_) {});

  Future<void> reboot() => _client
      .request(
        code: MspCodes.mspSetReboot,
        version: MspProtocolVersion.v2,
        timeout: const Duration(seconds: 5),
        retries: 1,
      )
      .then((_) {});

  int _baudIndex(int baud) {
    final idx = baudRates.indexOf(baud);
    return idx < 0 ? 0 : idx;
  }
}

/// INAV 波特率索引表 —— 必须与固件 `src/main/io/serial.c` 的 `baudRates[]`
/// 逐项对齐（索引就是 MSP 里传的枚举值）。
///
/// 旧表在 250000 与 460800 之间多塞了 400000 / 500000，导致从索引 11 起整体
/// 后移两位：选 921600 实际写入的是 BAUD_1500000 —— **保存后直接失联**。
const List<int> baudRates = <int>[
  0, // BAUD_AUTO
  1200,
  2400,
  4800,
  9600,
  19200,
  38400,
  57600,
  115200,
  230400,
  250000,
  460800,
  921600,
  1000000,
  1500000,
  2000000,
  2470000,
];
