import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter_libserialport/flutter_libserialport.dart'
    if (dart.library.html) 'serial_port_stub.dart';

import '../protocol/dronecan/slcan_line_codec.dart';

/// 在独立 isolate 中枚举串口，避免 Windows/Linux 上 libserialport 同步扫描阻塞 UI。
List<String> _agcListSlcanPortsInIsolate() => SerialPort.availablePorts;

typedef DroneCanFrameCallback = void Function(
  int bus,
  int canId,
  bool isCanFd,
  List<int> data,
);

/// 通过 USB‑CAN（Lawicel SLCAN 文本）接收 DroneCAN 帧；桌面端（Win/Linux/macOS）。
class DronecanSlcanSerialService {
  SerialPort? _port;
  SerialPortReader? _reader;
  StreamSubscription<Uint8List>? _sub;
  final StringBuffer _rxText = StringBuffer();

  static bool get supported =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  static List<String> listPorts() {
    if (!supported) return [];
    try {
      return SerialPort.availablePorts;
    } catch (e) {
      debugPrint('⚠️ [SLCAN] 枚举串口失败: $e');
      return [];
    }
  }

  /// 异步枚举串口：在后台 isolate 执行，避免 libserialport 同步扫描阻塞 UI（与 ConnectionService 一致）。
  static Future<List<String>> listPortsAsync() async {
    if (!supported) return [];
    try {
      return await Isolate.run(_agcListSlcanPortsInIsolate);
    } catch (e) {
      debugPrint('⚠️ [SLCAN] 后台 isolate 枚举串口失败，回退主线程: $e');
      return listPorts();
    }
  }

  bool get isRunning => _sub != null;

  Future<bool> start({
    required String portName,
    required int baudRate,
    required DroneCanFrameCallback onFrame,
  }) async {
    if (!supported) return false;
    await stop();
    try {
      _port = SerialPort(portName);
      _port!.open(mode: SerialPortMode.readWrite);
      if (!_port!.isOpen) {
        await stop();
        return false;
      }
      final config = SerialPortConfig()
        ..baudRate = baudRate
        ..bits = 8
        ..stopBits = 1
        ..parity = SerialPortParity.none;
      config.setFlowControl(SerialPortFlowControl.none);
      config.xonXoff = SerialPortXonXoff.disabled;
      config.rts = SerialPortRts.off;
      config.dtr = SerialPortDtr.off;
      _port!.config = config;
      try {
        _port!.flush(SerialPortBuffer.both);
      } catch (_) {}

      _reader = SerialPortReader(_port!);
      _sub = _reader!.stream.listen(
        (chunk) {
          _rxText.write(String.fromCharCodes(chunk));
          _drainLines(onFrame);
        },
        onError: (e) => debugPrint('⚠️ [SLCAN] 读流错误: $e'),
      );
      debugPrint('✅ [SLCAN] 已打开 $portName @ $baudRate');
      return true;
    } catch (e) {
      debugPrint('❌ [SLCAN] 打开失败: $e');
      await stop();
      return false;
    }
  }

  void _drainLines(DroneCanFrameCallback onFrame) {
    var s = _rxText.toString();
    int cut;
    while ((cut = s.indexOf('\r')) >= 0 || (cut = s.indexOf('\n')) >= 0) {
      final line = s.substring(0, cut).trim();
      s = s.substring(cut + 1);
      if (line.isNotEmpty) {
        final dec = slcanDecodeRxLine(line);
        if (dec != null) {
          onFrame(1, dec.id29, false, dec.data8);
        }
      }
    }
    _rxText
      ..clear()
      ..write(s);
  }

  /// 发送扩展帧（Lawicel `T` 行）。
  Future<bool> sendExtendedFrame(int id29, List<int> data) async {
    final p = _port;
    if (p == null || !p.isOpen) return false;
    try {
      final line = slcanBuildTxExtendedLine(id29, data);
      final n = p.write(Uint8List.fromList(utf8.encode(line)));
      return n == utf8.encode(line).length;
    } catch (e) {
      debugPrint('⚠️ [SLCAN] 发送失败: $e');
      return false;
    }
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    try {
      _reader?.close();
    } catch (_) {}
    _reader = null;
    try {
      if (_port?.isOpen == true) {
        _port!.close();
      }
    } catch (_) {}
    _port = null;
    _rxText.clear();
    debugPrint('✅ [SLCAN] 已停止');
  }
}
