import 'dart:io';
import 'package:flutter/foundation.dart';

/// 网络诊断工具
/// 用于检查网络接口、IP 地址和数据包接收情况
class NetworkDiagnostics {
  /// 获取所有网络接口信息
  static Future<List<NetworkInterfaceInfo>> getNetworkInterfaces() async {
    final interfaces = await NetworkInterface.list(
      includeLinkLocal: true,
      type: InternetAddressType.IPv4,
    );

    final results = <NetworkInterfaceInfo>[];

    for (final interface in interfaces) {
      // 检查是否是回环接口（127.0.0.1）
      final isLoopback = interface.addresses.any(
          (addr) => addr.address.startsWith('127.') || addr.address == '::1');

      // 检查是否是链路本地地址（169.254.x.x 或 fe80::）
      final isLinkLocal = interface.addresses.any((addr) =>
          addr.address.startsWith('169.254.') ||
          addr.address.startsWith('fe80:'));

      results.add(NetworkInterfaceInfo(
        name: interface.name,
        addresses: interface.addresses.map((addr) => addr.address).toList(),
        index: interface.index,
        isLoopback: isLoopback,
        isLinkLocal: isLinkLocal,
      ));
    }

    return results;
  }

  /// 打印所有网络接口信息
  static Future<void> printNetworkInterfaces() async {
    debugPrint('📡 [网络诊断] 开始检查网络接口...');

    final interfaces = await getNetworkInterfaces();

    debugPrint('📡 [网络诊断] 找到 ${interfaces.length} 个网络接口:');
    for (final interface in interfaces) {
      debugPrint('  - ${interface.name} (索引: ${interface.index})');
      debugPrint(
          '    类型: ${interface.isLoopback ? "回环" : interface.isLinkLocal ? "链路本地" : "普通"}');
      debugPrint('    IP 地址: ${interface.addresses.join(", ")}');
    }

    // 查找可能的 USB 网卡（排除 WiFi 接口）
    // USB 网卡常见的接口名称：
    // - eth0, eth1, eth2... (以太网接口，可能是 USB 转以太网)
    // - usb0, usb1... (USB 网络接口)
    // - rndis0, rndis1... (RNDIS USB 网络接口)
    // - cdc_ether (CDC Ethernet USB 接口)
    final usbInterfaces = interfaces.where((iface) {
      final name = iface.name.toLowerCase();
      return (name.startsWith('eth') ||
              name.startsWith('usb') ||
              name.contains('rndis') ||
              name.contains('cdc')) &&
          !name.startsWith('wlan') &&
          !name.startsWith('wifi');
    }).toList();

    // 单独列出 WiFi 接口
    final wifiInterfaces = interfaces.where((iface) {
      final name = iface.name.toLowerCase();
      return name.startsWith('wlan') || name.startsWith('wifi');
    }).toList();

    if (usbInterfaces.isNotEmpty) {
      debugPrint('📡 [网络诊断] 找到可能的 USB 网卡接口:');
      for (final interface in usbInterfaces) {
        debugPrint('  ✅ ${interface.name}: ${interface.addresses.join(", ")}');
      }
    } else {
      debugPrint('⚠️ [网络诊断] 未找到 USB 网卡接口（eth0, usb0, rndis0 等）');
    }

    if (wifiInterfaces.isNotEmpty) {
      debugPrint('📡 [网络诊断] 找到 WiFi 接口:');
      for (final interface in wifiInterfaces) {
        debugPrint('  📶 ${interface.name}: ${interface.addresses.join(", ")}');
      }
    }
  }

  /// 检查特定Port是否在监听
  static Future<bool> checkPortListening(int port) async {
    try {
      final socket =
          await RawDatagramSocket.bind(InternetAddress.anyIPv4, port);
      socket.close();
      return true;
    } catch (e) {
      debugPrint('❌ [网络诊断] Port $port 无法绑定: $e');
      return false;
    }
  }

  /// 测试 UDP 数据包接收（短暂测试）
  static Future<UdpTestResult> testUdpReception(int port,
      {Duration timeout = const Duration(seconds: 5)}) async {
    debugPrint('📡 [网络诊断] 开始测试 UDP Port $port 的数据接收...');

    RawDatagramSocket? socket;
    int packetCount = 0;
    DateTime? firstPacketTime;
    List<int>? firstPacketData;

    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, port);
      debugPrint('✅ [网络诊断] UDP Socket 已绑定到Port $port');

      final subscription = socket.listen(
        (RawSocketEvent event) {
          if (event == RawSocketEvent.read) {
            final datagram = socket!.receive();
            if (datagram != null && datagram.data.isNotEmpty) {
              packetCount++;
              if (firstPacketTime == null) {
                firstPacketTime = DateTime.now();
                firstPacketData = datagram.data.take(64).toList();
                debugPrint(
                    '✅ [网络诊断] 收到第一个数据包 (${datagram.data.length} bytes) from ${datagram.address.address}:${datagram.port}');
              }
            }
          }
        },
        onError: (error) {
          debugPrint('❌ [网络诊断] 接收错误: $error');
        },
      );

      // 等待指定时间
      await Future.delayed(timeout);

      subscription.cancel();
      socket.close();

      if (packetCount > 0) {
        debugPrint(
            '✅ [网络诊断] 测试完成: 在 ${timeout.inSeconds} 秒内收到 $packetCount 个数据包');
        if (firstPacketData != null) {
          final hexString = firstPacketData!
              .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
              .join(' ');
          debugPrint('📦 [网络诊断] 第一个数据包前 64 字节: $hexString');
        }
      } else {
        debugPrint('⚠️ [网络诊断] 测试完成: 在 ${timeout.inSeconds} 秒内未收到任何数据包');
        debugPrint('⚠️ [网络诊断] 可能的原因:');
        debugPrint('  1. 数据源未启动或未发送数据');
        debugPrint('  2. 数据包发送到错误的Port ($port)');
        debugPrint('  3. 数据包发送到错误的网络接口');
        debugPrint('  4. 防火墙阻止了 UDP 数据包');
      }

      return UdpTestResult(
        success: true,
        packetCount: packetCount,
        firstPacketTime: firstPacketTime,
        firstPacketData: firstPacketData,
      );
    } catch (e) {
      debugPrint('❌ [网络诊断] UDP Test failed: $e');
      socket?.close();
      return UdpTestResult(
        success: false,
        packetCount: 0,
        error: e.toString(),
      );
    }
  }
}

/// 网络接口信息
class NetworkInterfaceInfo {
  final String name;
  final List<String> addresses;
  final int index;
  final bool isLoopback;
  final bool isLinkLocal;

  NetworkInterfaceInfo({
    required this.name,
    required this.addresses,
    required this.index,
    required this.isLoopback,
    required this.isLinkLocal,
  });
}

/// UDP 测试结果
class UdpTestResult {
  final bool success;
  final int packetCount;
  final DateTime? firstPacketTime;
  final List<int>? firstPacketData;
  final String? error;

  UdpTestResult({
    required this.success,
    required this.packetCount,
    this.firstPacketTime,
    this.firstPacketData,
    this.error,
  });
}
