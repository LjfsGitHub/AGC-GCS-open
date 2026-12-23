import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:agc_flutter/services/mavlink_ftp_service.dart';
import 'package:agc_flutter/services/serial_port_name_service.dart';
import 'package:dart_mavlink/dialects/ardupilotmega.dart';
import 'package:dart_mavlink/mavlink_parser.dart';
import 'package:flutter_test/flutter_test.dart';

/// 对已连接的 ArduPilot 飞控读取 `@SYS/uarts.txt`。
///
/// 默认跳过，避免没有飞控时整组测试失败。实机：
/// `AGC_FC_PORT=COM108 flutter test test/uarts_txt_fc_live_test.dart`
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('FTP 传输闩打开时不再允许丢弃回包', () {
    expect(MavlinkFtpTransferGuard.isActive, isFalse);
    MavlinkFtpTransferGuard.begin();
    expect(MavlinkFtpTransferGuard.isActive, isTrue);
    MavlinkFtpTransferGuard.end();
    expect(MavlinkFtpTransferGuard.isActive, isFalse);
  });

  final portName = Platform.environment['AGC_FC_PORT']?.trim();
  test(
    '实机读取 @SYS/uarts.txt，SERIAL1 为 UART2',
    () async {
      final port = _WinCom(portName!);
      final parser = MavlinkParser(MavlinkDialectArdupilotmega());
      final heartbeat = Completer<(int, int)>();
      MavlinkFtpService? ftp;

      final frames = parser.stream.listen((frame) {
        final id = frame.message.mavlinkMessageId;
        if (!heartbeat.isCompleted &&
            id == 0 &&
            frame.systemId > 0 &&
            frame.systemId != 255 &&
            frame.componentId > 0) {
          heartbeat.complete((frame.systemId, frame.componentId));
        }
        if (id == 110 && ftp != null) {
          final payload = (frame.message as dynamic).payload as List<int>;
          ftp!.handleFtpResponse(_asBytes(payload));
        }
      });

      Timer? pump;
      try {
        port.open();
        pump = Timer.periodic(const Duration(milliseconds: 20), (_) {
          final chunk = port.read();
          if (chunk.isNotEmpty) parser.parse(chunk);
        });
        final target = await heartbeat.future.timeout(
          const Duration(seconds: 20),
          onTimeout: () => throw TimeoutException('20 秒内没有等到飞控心跳'),
        );
        ftp = MavlinkFtpService.raw(
          isConnected: () => port.isOpen,
          sendFrame: (data) async {
            port.write(data);
            return true;
          },
          targetSystemId: target.$1,
          targetComponentId: target.$2,
        );
        final bytes = await ftp.getFile(
          '@SYS/uarts.txt',
          requestTimeout: const Duration(seconds: 8),
        );
        expect(bytes, isNotNull, reason: 'FTP 没有读到 @SYS/uarts.txt');
        final text = utf8.decode(bytes!, allowMalformed: true);
        // ignore: avoid_print
        print('uarts.txt from ${target.$1}/${target.$2}:\n$text');

        final names = SerialPortNameService();
        names.applyUartsTxt(text);
        expect(names.getHardwarePortName(1, const {}), 'UART2');
        expect(names.getHardwarePortName(2, const {}), 'UART3');
        expect(names.getHardwarePortName(3, const {}), 'UART4');
        expect(names.getHardwarePortName(4, const {}), 'UART5');
        expect(names.getHardwarePortName(5, const {}), 'UART6');
      } finally {
        pump?.cancel();
        await frames.cancel();
        port.close();
      }
    },
    skip: (portName == null || portName.isEmpty)
        ? '设置 AGC_FC_PORT 后对真实飞控读取'
        : false,
    timeout: const Timeout(Duration(seconds: 60)),
  );
}

Uint8List _asBytes(List<int> payload) {
  if (payload is Uint8List) return payload;
  final out = Uint8List(payload.length);
  for (var i = 0; i < payload.length; i++) {
    out[i] = payload[i] & 0xff;
  }
  return out;
}

class _WinCom {
  _WinCom(String portName) : _path = _devicePath(portName);

  final String _path;
  int _handle = -1;
  bool get isOpen => _handle != -1;

  static final _kernel = DynamicLibrary.open('kernel32.dll');
  static final _heap = _kernel
      .lookupFunction<IntPtr Function(), int Function()>('GetProcessHeap');
  static final _alloc = _kernel
      .lookupFunction<
        Pointer<Uint8> Function(IntPtr, Uint32, IntPtr),
        Pointer<Uint8> Function(int, int, int)
      >('HeapAlloc');
  static final _free = _kernel
      .lookupFunction<
        Int32 Function(IntPtr, Uint32, Pointer<Uint8>),
        int Function(int, int, Pointer<Uint8>)
      >('HeapFree');
  static final _createFile = _kernel
      .lookupFunction<
        IntPtr Function(
          Pointer<Uint16>,
          Uint32,
          Uint32,
          Pointer<Void>,
          Uint32,
          Uint32,
          IntPtr,
        ),
        int Function(Pointer<Uint16>, int, int, Pointer<Void>, int, int, int)
      >('CreateFileW');
  static final _readFile = _kernel
      .lookupFunction<
        Int32 Function(
          IntPtr,
          Pointer<Uint8>,
          Uint32,
          Pointer<Uint32>,
          Pointer<Void>,
        ),
        int Function(int, Pointer<Uint8>, int, Pointer<Uint32>, Pointer<Void>)
      >('ReadFile');
  static final _writeFile = _kernel
      .lookupFunction<
        Int32 Function(
          IntPtr,
          Pointer<Uint8>,
          Uint32,
          Pointer<Uint32>,
          Pointer<Void>,
        ),
        int Function(int, Pointer<Uint8>, int, Pointer<Uint32>, Pointer<Void>)
      >('WriteFile');
  static final _close = _kernel
      .lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');
  static final _getState = _kernel
      .lookupFunction<
        Int32 Function(IntPtr, Pointer<Uint8>),
        int Function(int, Pointer<Uint8>)
      >('GetCommState');
  static final _setState = _kernel
      .lookupFunction<
        Int32 Function(IntPtr, Pointer<Uint8>),
        int Function(int, Pointer<Uint8>)
      >('SetCommState');
  static final _setTimeouts = _kernel
      .lookupFunction<
        Int32 Function(IntPtr, Pointer<Uint32>),
        int Function(int, Pointer<Uint32>)
      >('SetCommTimeouts');
  static final _purge = _kernel
      .lookupFunction<Int32 Function(IntPtr, Uint32), int Function(int, int)>(
        'PurgeComm',
      );
  static final _escape = _kernel
      .lookupFunction<Int32 Function(IntPtr, Uint32), int Function(int, int)>(
        'EscapeCommFunction',
      );
  static final _lastError = _kernel
      .lookupFunction<Uint32 Function(), int Function()>('GetLastError');

  static String _devicePath(String portName) {
    final name = portName.replaceAll(r'\\.\', '').toUpperCase();
    return '\\\\.\\$name';
  }

  void open() {
    final path = _utf16(_path);
    try {
      _handle = _createFile(path, 0xC0000000, 0, nullptr, 3, 0x80, 0);
    } finally {
      _free(_heap(), 0, path.cast<Uint8>());
    }
    if (_handle == -1) {
      throw StateError('无法打开 $_path，GetLastError=${_lastError()}');
    }
    final dcb = _bytes(28);
    try {
      if (_getState(_handle, dcb) == 0) {
        throw StateError('GetCommState 失败 ${_lastError()}');
      }
      final raw = Uint8List(28);
      for (var i = 0; i < raw.length; i++) {
        raw[i] = (dcb + i).value;
      }
      final view = ByteData.sublistView(raw);
      view.setUint32(0, 28, Endian.little);
      view.setUint32(4, 115200, Endian.little);
      raw[18] = 8;
      raw[19] = 0;
      raw[20] = 0;
      for (var i = 0; i < raw.length; i++) {
        (dcb + i).value = raw[i];
      }
      if (_setState(_handle, dcb) == 0) {
        throw StateError('SetCommState 失败 ${_lastError()}');
      }
    } finally {
      _free(_heap(), 0, dcb);
    }
    final timeouts = _alloc(_heap(), 0x0008, 20).cast<Uint32>();
    try {
      for (var i = 0; i < 5; i++) {
        (timeouts + i).value = 0;
      }
      timeouts.value = 0xFFFFFFFF;
      if (_setTimeouts(_handle, timeouts) == 0) {
        throw StateError('SetCommTimeouts 失败 ${_lastError()}');
      }
    } finally {
      _free(_heap(), 0, timeouts.cast<Uint8>());
    }
    _purge(_handle, 0x000C);
    _escape(_handle, 6);
    _escape(_handle, 4);
  }

  void write(List<int> data) {
    if (!isOpen || data.isEmpty) return;
    final buf = _bytes(data.length);
    final written = _alloc(_heap(), 0x0008, 4).cast<Uint32>();
    try {
      for (var i = 0; i < data.length; i++) {
        (buf + i).value = data[i] & 0xff;
      }
      final ok = _writeFile(_handle, buf, data.length, written, nullptr);
      if (ok == 0) {
        throw StateError('WriteFile 失败 ${_lastError()}');
      }
    } finally {
      _free(_heap(), 0, buf);
      _free(_heap(), 0, written.cast<Uint8>());
    }
  }

  Uint8List read() {
    if (!isOpen) return Uint8List(0);
    const cap = 4096;
    final buf = _bytes(cap);
    final got = _alloc(_heap(), 0x0008, 4).cast<Uint32>();
    try {
      final ok = _readFile(_handle, buf, cap, got, nullptr);
      if (ok == 0) return Uint8List(0);
      final n = got.value;
      final out = Uint8List(n);
      for (var i = 0; i < n; i++) {
        out[i] = (buf + i).value;
      }
      return out;
    } finally {
      _free(_heap(), 0, buf);
      _free(_heap(), 0, got.cast<Uint8>());
    }
  }

  void close() {
    if (!isOpen) return;
    _close(_handle);
    _handle = -1;
  }

  static Pointer<Uint8> _bytes(int n) {
    final p = _alloc(_heap(), 0x0008, n);
    for (var i = 0; i < n; i++) {
      (p + i).value = 0;
    }
    return p;
  }

  static Pointer<Uint16> _utf16(String text) {
    final p = _alloc(_heap(), 0x0008, (text.length + 1) * 2).cast<Uint16>();
    for (var i = 0; i < text.length; i++) {
      (p + i).value = text.codeUnitAt(i);
    }
    (p + text.length).value = 0;
    return p;
  }
}
