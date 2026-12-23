import 'dart:typed_data';

import '../../protocol/msp/msp_frame.dart';
import '../msp/msp_client.dart';
import '../msp/msp_codes.dart';

/// MSP_STATUS (101): cycleTime, i2c, sensors, cpuLoad...
class InavSensorStatus {
  final int cycleTimeUs;
  final int i2cErrorCount;
  final int activeSensors; // bitmask
  final int cpuLoad;

  const InavSensorStatus({
    required this.cycleTimeUs,
    required this.i2cErrorCount,
    required this.activeSensors,
    required this.cpuLoad,
  });
}

/// MSP_RAW_IMU (102): acc[3], gyro[3], mag[3] int16
class InavRawImu {
  final int accX;
  final int accY;
  final int accZ;
  final int gyroX;
  final int gyroY;
  final int gyroZ;
  final int magX;
  final int magY;
  final int magZ;

  const InavRawImu({
    required this.accX,
    required this.accY,
    required this.accZ,
    required this.gyroX,
    required this.gyroY,
    required this.gyroZ,
    required this.magX,
    required this.magY,
    required this.magZ,
  });
}

class InavSensorsService {
  final MspClient _client;
  InavSensorsService(this._client);

  Future<InavSensorStatus> readStatus() async {
    // 用 MSPV2_INAV_STATUS(0x2000)：cycleTime / i2c / sensors / cpuload 都在前 8 字节。
    // 注意：MSP_STATUS(101) **没有** cpuload 字段，第 6 字节起是 box mode flags，
    // 按 cpuload 读会读出随机数（旧实现在传感器页显示成乱码般的 CPU 负载）。
    try {
      final resp = await _client.request(
        code: MspCodes.mspv2InavStatus,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 600),
        retries: 1,
      );
      final d = resp.payload;
      if (!resp.isUnsupported && d.length >= 8) {
        final bd = ByteData.sublistView(d);
        return InavSensorStatus(
          cycleTimeUs: bd.getUint16(0, Endian.little),
          i2cErrorCount: bd.getUint16(2, Endian.little),
          activeSensors: bd.getUint16(4, Endian.little),
          cpuLoad: bd.getUint16(6, Endian.little),
        );
      }
    } catch (_) {
      // 落到下面的兼容路径
    }

    final resp = await _client.request(
      code: MspCodes.mspStatus,
      version: MspProtocolVersion.v2,
      timeout: const Duration(milliseconds: 600),
      retries: 1,
    );
    final d = resp.payload;
    if (d.length < 6) {
      throw StateError('MSP_STATUS invalid payload length=${d.length}');
    }
    final bd = ByteData.sublistView(d);
    return InavSensorStatus(
      cycleTimeUs: bd.getUint16(0, Endian.little),
      i2cErrorCount: bd.getUint16(2, Endian.little),
      activeSensors: bd.getUint16(4, Endian.little),
      cpuLoad: -1, // 该命令不提供，UI 显示为 '-'
    );
  }

  Future<InavRawImu> readRawImu({
    bool realtime = false,
    Duration timeout = const Duration(milliseconds: 500),
    int retries = 1,
  }) async {
    final resp = await _client.request(
      code: MspCodes.mspRawImu,
      version: MspProtocolVersion.v2,
      timeout: timeout,
      retries: retries,
      highPriority: realtime,
      usbMinTimeout: !realtime,
    );
    final d = resp.payload;
    if (d.length < 18) {
      throw StateError('MSP_RAW_IMU invalid payload length=${d.length}');
    }
    final bd = ByteData.sublistView(d);
    return InavRawImu(
      accX: bd.getInt16(0, Endian.little),
      accY: bd.getInt16(2, Endian.little),
      accZ: bd.getInt16(4, Endian.little),
      gyroX: bd.getInt16(6, Endian.little),
      gyroY: bd.getInt16(8, Endian.little),
      gyroZ: bd.getInt16(10, Endian.little),
      magX: bd.getInt16(12, Endian.little),
      magY: bd.getInt16(14, Endian.little),
      magZ: bd.getInt16(16, Endian.little),
    );
  }

  // ── 以下四个读取器对应官方 sensors 页的四条独立轮询流 ──
  // 官方 tabs/sensors.js:437-471 分别轮询 MSP_RAW_IMU / MSP_ALTITUDE /
  // MSP_SONAR / MSPV2_INAV_AIR_SPEED / MSP2_INAV_TEMPERATURES / MSP2_INAV_DEBUG。

  /// MSP_ALTITUDE (109)。载荷（inav/src/main/fc/fc_msp.c:744-752）：
  /// [0..3] int32 估算高度(cm)、[4..5] int16 垂直速度、[6..9] int32 气压高度(cm)。
  /// 官方 js/msp/MSPHelper.js:278-281 把两处都 /100 换算成米。
  Future<InavAltitudeReading> readAltitude({
    bool realtime = false,
    Duration timeout = const Duration(milliseconds: 500),
    int retries = 1,
  }) async {
    final resp = await _client.request(
      code: MspCodes.mspAltitude,
      version: MspProtocolVersion.v2,
      timeout: timeout,
      retries: retries,
      highPriority: realtime,
      usbMinTimeout: !realtime,
    );
    final d = resp.payload;
    if (d.length < 10) {
      throw StateError('MSP_ALTITUDE invalid payload length=${d.length}');
    }
    final bd = ByteData.sublistView(d);
    return InavAltitudeReading(
      altitudeM: bd.getInt32(0, Endian.little) / 100.0,
      barometerM: bd.getInt32(6, Endian.little) / 100.0,
    );
  }

  /// MSP_SONAR (58)。固件写 uint32 最新测距（fc_msp.c:773-779），
  /// 官方 MSPHelper.js:282-284 按 int32 读、不做缩放。
  Future<double> readSonar({
    bool realtime = false,
    Duration timeout = const Duration(milliseconds: 500),
    int retries = 1,
  }) async {
    final resp = await _client.request(
      code: MspCodes.mspSonar,
      version: MspProtocolVersion.v2,
      timeout: timeout,
      retries: retries,
      highPriority: realtime,
      usbMinTimeout: !realtime,
    );
    final d = resp.payload;
    if (d.length < 4) {
      throw StateError('MSP_SONAR invalid payload length=${d.length}');
    }
    return ByteData.sublistView(d).getInt32(0, Endian.little).toDouble();
  }

  /// MSPV2_INAV_AIR_SPEED (0x2009)。固件写 int32 空速估计（fc_msp.c:1708-1714），
  /// 官方 MSPHelper.js:285-287 原样显示（不缩放）。
  Future<double> readAirSpeed({
    bool realtime = false,
    Duration timeout = const Duration(milliseconds: 500),
    int retries = 1,
  }) async {
    final resp = await _client.request(
      code: MspCodes.mspv2InavAirSpeed,
      version: MspProtocolVersion.v2,
      timeout: timeout,
      retries: retries,
      highPriority: realtime,
      usbMinTimeout: !realtime,
    );
    final d = resp.payload;
    if (d.length < 4) {
      throw StateError('MSPV2_INAV_AIR_SPEED invalid payload length=${d.length}');
    }
    return ByteData.sublistView(d).getInt32(0, Endian.little).toDouble();
  }

  /// MSP2_INAV_TEMPERATURES (0x201E)。固件 8 × uint16 0.1℃，
  /// 无效传感器写 -1000（fc_msp.c:1951-1957）；官方 MSPHelper.js:1568-1573
  /// 统一 /10，无效值显示为 -100℃（官方不做过滤，这里保持一致）。
  Future<List<double>> readTemperatures({
    Duration timeout = const Duration(milliseconds: 700),
    int retries = 1,
  }) async {
    final resp = await _client.request(
      code: MspCodes.msp2InavTemperatures,
      version: MspProtocolVersion.v2,
      timeout: timeout,
      retries: retries,
    );
    final d = resp.payload;
    if (d.length < 16) {
      throw StateError(
          'MSP2_INAV_TEMPERATURES invalid payload length=${d.length}');
    }
    final bd = ByteData.sublistView(d);
    return [for (var i = 0; i < 8; i++) bd.getInt16(i * 2, Endian.little) / 10.0];
  }

  /// MSP2_INAV_DEBUG (0x2019)。固件 8 × uint32 调试通道（fc_msp.c:1185-1189），
  /// 官方 MSPHelper.js:718-721 按 int32 小端读取。
  Future<List<double>> readDebug({
    bool realtime = false,
    Duration timeout = const Duration(milliseconds: 500),
    int retries = 1,
  }) async {
    final resp = await _client.request(
      code: MspCodes.msp2InavDebug,
      version: MspProtocolVersion.v2,
      timeout: timeout,
      retries: retries,
      highPriority: realtime,
      usbMinTimeout: !realtime,
    );
    final d = resp.payload;
    if (d.length < 32) {
      throw StateError('MSP2_INAV_DEBUG invalid payload length=${d.length}');
    }
    final bd = ByteData.sublistView(d);
    return [for (var i = 0; i < 8; i++) bd.getInt32(i * 4, Endian.little).toDouble()];
  }
}

/// MSP_ALTITUDE 解析结果（单位米）。
class InavAltitudeReading {
  final double altitudeM;
  final double barometerM;

  const InavAltitudeReading({
    required this.altitudeM,
    required this.barometerM,
  });
}
