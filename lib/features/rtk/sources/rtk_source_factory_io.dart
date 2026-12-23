import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_libserialport/flutter_libserialport.dart';

import '../ntrip_client.dart';
import '../rtk_models.dart';
import 'rtk_correction_source.dart';

/// 在独立 isolate 中枚举串口，避免 libserialport 同步扫描阻塞 UI。
List<String> _listRtkSerialPortsInIsolate() => SerialPort.availablePorts;

RtkCorrectionSource createRtkSource(RtkDataSourceType type) {
  switch (type) {
    case RtkDataSourceType.serial:
      return _SerialRtkSource();
    case RtkDataSourceType.udpHost:
      return _UdpHostRtkSource();
    case RtkDataSourceType.udpClient:
      return _UdpClientRtkSource();
    case RtkDataSourceType.tcpClient:
      return _TcpClientRtkSource();
    case RtkDataSourceType.ntrip:
      return _NtripRtkSource();
  }
}

List<String> listRtkSerialPorts() {
  try {
    return SerialPort.availablePorts;
  } catch (_) {
    return <String>[];
  }
}

/// 异步枚举串口（后台 isolate），失败回退同步实现。
Future<List<String>> listRtkSerialPortsAsync() async {
  try {
    return await Isolate.run(_listRtkSerialPortsInIsolate);
  } catch (_) {
    return listRtkSerialPorts();
  }
}

class _SerialRtkSource extends RtkCorrectionSource {
  final StreamController<Uint8List> _stream = StreamController.broadcast();
  SerialPort? _port;
  SerialPortReader? _reader;
  StreamSubscription<Uint8List>? _sub;

  @override
  Stream<Uint8List> get stream => _stream.stream;

  @override
  bool get isRunning => _sub != null;

  @override
  Future<void> start(RtkSourceConfig config) async {
    await stop();
    if (config.serialPort.isEmpty) {
      throw ArgumentError('Serial port is required');
    }
    final port = SerialPort(config.serialPort);
    final opened = port.open(mode: SerialPortMode.readWrite);
    if (!opened || !port.isOpen) {
      throw StateError('Failed to open serial port: ${config.serialPort}');
    }
    final conf = SerialPortConfig()
      ..baudRate = config.serialBaud
      ..bits = 8
      ..stopBits = 1
      ..parity = SerialPortParity.none;
    conf.setFlowControl(SerialPortFlowControl.none);
    conf.xonXoff = SerialPortXonXoff.disabled;
    conf.rts = SerialPortRts.off;
    conf.dtr = SerialPortDtr.off;
    port.config = conf;
    _port = port;
    _reader = SerialPortReader(port);
    _sub = _reader!.stream.listen(
      (data) => _stream.add(data),
      onError: (Object e, StackTrace st) => _stream.addError(e, st),
    );
  }

  @override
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
  }

  @override
  Future<void> write(Uint8List data) async {
    final p = _port;
    if (p == null || !p.isOpen) return;
    p.write(data);
  }
}

class _UdpHostRtkSource extends RtkCorrectionSource {
  final StreamController<Uint8List> _stream = StreamController.broadcast();
  RawDatagramSocket? _socket;
  StreamSubscription<RawSocketEvent>? _sub;

  @override
  Stream<Uint8List> get stream => _stream.stream;

  @override
  bool get isRunning => _sub != null;

  @override
  Future<void> start(RtkSourceConfig config) async {
    await stop();
    final port = config.port <= 0 ? 14550 : config.port;
    _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, port);
    _sub = _socket!.listen((event) {
      if (event == RawSocketEvent.read) {
        final dg = _socket!.receive();
        if (dg != null && dg.data.isNotEmpty) {
          _stream.add(dg.data);
        }
      }
    }, onError: (Object e, StackTrace st) {
      _stream.addError(e, st);
    });
  }

  @override
  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    _socket?.close();
    _socket = null;
  }
}

class _UdpClientRtkSource extends RtkCorrectionSource {
  final StreamController<Uint8List> _stream = StreamController.broadcast();
  RawDatagramSocket? _socket;
  StreamSubscription<RawSocketEvent>? _sub;
  String _host = '';
  int _port = 0;

  @override
  Stream<Uint8List> get stream => _stream.stream;

  @override
  bool get isRunning => _sub != null;

  @override
  Future<void> start(RtkSourceConfig config) async {
    await stop();
    if (config.host.isEmpty || config.port <= 0) {
      throw ArgumentError('UDP client requires host and port');
    }
    _host = config.host;
    _port = config.port;
    _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    _sub = _socket!.listen((event) {
      if (event == RawSocketEvent.read) {
        final dg = _socket!.receive();
        if (dg != null && dg.data.isNotEmpty) {
          _stream.add(dg.data);
        }
      }
    }, onError: (Object e, StackTrace st) {
      _stream.addError(e, st);
    });
    // 与多数基站兼容：启动时发送一个空探测报文触发上游开始回传。
    _socket!.send(Uint8List(1), InternetAddress(_host), _port);
  }

  @override
  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    _socket?.close();
    _socket = null;
  }

  @override
  Future<void> write(Uint8List data) async {
    final socket = _socket;
    if (socket == null || _host.isEmpty || _port <= 0) return;
    socket.send(data, InternetAddress(_host), _port);
  }
}

class _TcpClientRtkSource extends RtkCorrectionSource {
  final StreamController<Uint8List> _stream = StreamController.broadcast();
  Socket? _socket;
  StreamSubscription<Uint8List>? _sub;

  @override
  Stream<Uint8List> get stream => _stream.stream;

  @override
  bool get isRunning => _sub != null;

  @override
  Future<void> start(RtkSourceConfig config) async {
    await stop();
    if (config.host.isEmpty || config.port <= 0) {
      throw ArgumentError('TCP client requires host and port');
    }
    _socket = await Socket.connect(config.host, config.port);
    _sub = _socket!.listen(
      (data) => _stream.add(data),
      onError: (Object e, StackTrace st) => _stream.addError(e, st),
      onDone: () {
        _socket?.destroy();
        _socket = null;
      },
      cancelOnError: false,
    );
  }

  @override
  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    try {
      await _socket?.flush();
    } catch (_) {}
    try {
      await _socket?.close();
    } catch (_) {}
    _socket = null;
  }

  @override
  Future<void> write(Uint8List data) async {
    _socket?.add(data);
    await _socket?.flush();
  }
}

class _NtripRtkSource extends RtkCorrectionSource {
  final StreamController<Uint8List> _stream = StreamController.broadcast();
  NtripCasterTransport? _transport;
  StreamSubscription<List<int>>? _sub;

  @override
  Stream<Uint8List> get stream => _stream.stream;

  @override
  bool get isRunning => _sub != null;

  @override
  Future<void> start(RtkSourceConfig config) async {
    await stop();
    if (config.ntripUrl.isEmpty) {
      throw ArgumentError('NTRIP URL is required');
    }
    final uri = NtripCasterTransport.prepareUri(config.ntripUrl);
    _transport =
        await NtripCasterTransport.connect(uri: uri, ntripV1: config.ntripV1);
    _sub = _transport!.body.listen(
      (chunk) => _stream.add(
        chunk is Uint8List ? chunk : Uint8List.fromList(chunk),
      ),
      onError: (Object e, StackTrace st) => _stream.addError(e, st),
      cancelOnError: false,
    );
  }

  @override
  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    await _transport?.close();
    _transport = null;
  }

  @override
  void updateGgaPosition(double lat, double lon, double alt) {
    _transport?.updateGgaPosition(lat, lon, alt);
    _transport?.startPeriodicGga();
  }
}
