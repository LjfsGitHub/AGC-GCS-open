import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:io'
    show Platform, RawDatagramSocket, RawSocketEvent, InternetAddress;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../protocol/dronecan/slcan_line_codec.dart';

typedef DroneCanFrameCallback = void Function(
  int bus,
  int canId,
  bool isCanFd,
  List<int> data,
);

/// DroneCAN 组播：接收 UDP 数据报，解析为 SLCAN 文本行或简易二进制 CAN 帧。
class DronecanUdpMulticastService {
  static const MethodChannel _wifiMulticastChannel =
      MethodChannel('com.agc.groundcontrol/wifi_multicast');

  RawDatagramSocket? _socket;
  StreamSubscription<RawSocketEvent>? _sub;

  static bool get supported =>
      !kIsWeb &&
      (Platform.isAndroid ||
          Platform.isIOS ||
          Platform.isWindows ||
          Platform.isLinux ||
          Platform.isMacOS);

  bool get isRunning => _sub != null;

  Future<void> _acquireAndroidWifiMulticastLockIfNeeded() async {
    if (!Platform.isAndroid) return;
    try {
      await _wifiMulticastChannel.invokeMethod<void>('acquire');
    } catch (e) {
      debugPrint('⚠️ [DroneCAN组播] 获取 MulticastLock 失败: $e');
    }
  }

  Future<void> _releaseAndroidWifiMulticastLockIfNeeded() async {
    if (!Platform.isAndroid) return;
    try {
      await _wifiMulticastChannel.invokeMethod<void>('release');
    } catch (e) {
      debugPrint('⚠️ [DroneCAN组播] 释放 MulticastLock 失败: $e');
    }
  }

  /// [listenPort] 为本地绑定Port，通常与组播发送方目标Port一致。
  Future<bool> start({
    required String multicastHost,
    required int listenPort,
    required DroneCanFrameCallback onFrame,
  }) async {
    if (!supported) return false;
    await stop();
    InternetAddress group;
    try {
      group = InternetAddress(multicastHost);
    } catch (e) {
      debugPrint('❌ [DroneCAN组播] 无效地址 $multicastHost: $e');
      return false;
    }
    if (!group.isMulticast) {
      debugPrint('⚠️ [DroneCAN组播] $multicastHost 不是组播地址，仍尝试 join');
    }
    try {
      await _acquireAndroidWifiMulticastLockIfNeeded();
      _socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        listenPort,
        reuseAddress: true,
      );
      _socket!.broadcastEnabled = true;
      try {
        _socket!.joinMulticast(group);
      } catch (e) {
        debugPrint('⚠️ [DroneCAN组播] joinMulticast 失败: $e');
        await stop();
        return false;
      }
      _sub = _socket!.listen(
        (RawSocketEvent event) {
          if (event != RawSocketEvent.read) return;
          final dg = _socket!.receive();
          if (dg == null) return;
          _handlePayload(dg.data, onFrame);
        },
        onError: (e) => debugPrint('⚠️ [DroneCAN组播] socket 错误: $e'),
      );
      debugPrint('✅ [DroneCAN组播] 已监听 $multicastHost:$listenPort');
      return true;
    } catch (e) {
      debugPrint('❌ [DroneCAN组播] 绑定失败: $e');
      await stop();
      return false;
    }
  }

  void _handlePayload(List<int> bytes, DroneCanFrameCallback onFrame) {
    if (bytes.isEmpty) return;
    final bin = slcanTryDecodeBinaryCan(bytes);
    if (bin != null) {
      onFrame(1, bin.id29, false, bin.data8);
      return;
    }
    final text = utf8.decode(bytes, allowMalformed: true);
    for (final raw
        in text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n')) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final dec = slcanDecodeRxLine(line);
      if (dec != null) {
        onFrame(1, dec.id29, false, dec.data8);
      }
    }
  }

  /// 向组播地址发送二进制 CAN 帧（小端 29 位 ID + DLC + 数据）。
  Future<bool> sendBinaryExtendedFrame(
    String multicastHost,
    int port,
    int id29,
    List<int> data,
  ) async {
    final s = _socket;
    if (s == null) return false;
    try {
      final addr = InternetAddress(multicastHost);
      final id = id29 & 0x1FFFFFFF;
      final dlc = data.length.clamp(0, 8);
      final out = <int>[
        id & 0xff,
        (id >> 8) & 0xff,
        (id >> 16) & 0xff,
        (id >> 24) & 0xff,
        dlc,
      ];
      for (var i = 0; i < dlc; i++) {
        out.add(data[i] & 0xff);
      }
      s.send(out, addr, port);
      return true;
    } catch (e) {
      debugPrint('⚠️ [DroneCAN组播] 发送失败: $e');
      return false;
    }
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    try {
      _socket?.close();
    } catch (_) {}
    _socket = null;
    await _releaseAndroidWifiMulticastLockIfNeeded();
    debugPrint('✅ [DroneCAN组播] 已停止');
  }
}
