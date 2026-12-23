import 'package:flutter/foundation.dart';

import '../connection_service.dart';
import '../storage_service.dart';

/// 视频 RTSP 与 UDP 数传联动（聚合 V4 / QGC 式 AutoConnect）。
class VideoTelemetryLinkService {
  VideoTelemetryLinkService._();

  static const int aggregateMavlinkPort = 8888;
  static const int qgcUdpListenPort = 14550;

  /// 聚合 V4 等场景：RTSP 端口 8554/8555 + 私网主机 → 自动 UDP 客户端连 8888。
  static bool shouldAutoTelemetryForRtsp(String rtspUrl) {
    final trimmed = rtspUrl.trim();
    if (trimmed.isEmpty) return false;
    Uri? uri;
    try {
      uri = Uri.parse(trimmed);
    } catch (_) {
      return false;
    }
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'rtsp' && scheme != 'rtsps') return false;

    final host = uri.host.toLowerCase();
    if (host.isEmpty || host == 'localhost' || host == '127.0.0.1') {
      return false;
    }
    if (!_isPrivateHost(host)) return false;

    final port = uri.hasPort ? uri.port : 554;
    return port == 8554 || port == 8555;
  }

  static String? telemetryHostFromRtsp(String rtspUrl) {
    if (!shouldAutoTelemetryForRtsp(rtspUrl)) return null;
    try {
      return Uri.parse(rtspUrl.trim()).host;
    } catch (_) {
      return null;
    }
  }

  /// 按 RTSP 主机连接 UDP 数传（默认端口 8888）。
  static Future<bool> connectTelemetryForRtsp(String rtspUrl) async {
    final storage = StorageService();
    await storage.init();
    if (!storage.getVideoRtspAutoTelemetryEnabled()) return false;

    final host = telemetryHostFromRtsp(rtspUrl);
    if (host == null || host.isEmpty) return false;

    return connectTelemetryClient(host, aggregateMavlinkPort);
  }

  static Future<bool> connectTelemetryClient(String host, int port) async {
    final cs = ConnectionService();
    if (cs.status == ConnectionStatus.connected &&
        cs.currentType == ConnectionType.udp) {
      final s = StorageService().loadUdpSettings();
      final sameHost = (s['host'] as String?)?.trim() == host.trim();
      final samePort = (s['port'] as int?) == port;
      final clientMode = (s['isServerMode'] as bool?) == false;
      if (sameHost && samePort && clientMode) {
        return true;
      }
    }
    return cs.connectUdpClient(host, port);
  }

  /// 冷启动：优先恢复已保存链路，其次 OpenIPC / QGC 式 UDP 监听。
  static Future<void> autoConnectOnStartup() async {
    final storage = StorageService();
    await storage.init();
    final cs = ConnectionService();

    if (cs.status == ConnectionStatus.connected ||
        cs.status == ConnectionStatus.connecting) {
      debugPrint('💡 [数传联动] 已有连接，跳过启动自动连接');
      return;
    }

    final typeIndex = storage.loadConnectionType();
    if (typeIndex >= 0 && typeIndex < ConnectionType.values.length) {
      final type = ConnectionType.values[typeIndex];
      if (type == ConnectionType.dtuCloud || type == ConnectionType.dtuLocator) {
        debugPrint('💡 [数传联动] 4G 须手动连接，跳过启动自动恢复');
        return;
      }
      debugPrint('💡 [数传联动] 尝试恢复已保存连接类型: $typeIndex');
      final ok = await cs.reconnectFromSavedSettings(
        initialDelay: Duration.zero,
        maxAttempts: 1,
        retryDelay: Duration.zero,
      );
      if (ok) {
        debugPrint('✅ [数传联动] 已恢复保存的连接');
      } else {
        debugPrint('⚠️ [数传联动] 恢复保存的连接失败（设备可能离线）');
      }
      return;
    }

    if (storage.getOpenIpcMavlinkEnabled()) {
      final success = await cs.connectUdpServer(qgcUdpListenPort);
      if (success) {
        debugPrint('✅ [数传联动] OpenIPC UDP 监听已启动: $qgcUdpListenPort');
      } else {
        debugPrint('⚠️ [数传联动] OpenIPC UDP 监听启动失败');
      }
      return;
    }

    if (storage.getAutoConnectUdpListenEnabled()) {
      final success = await cs.connectUdpServer(qgcUdpListenPort);
      if (success) {
        debugPrint('✅ [数传联动] QGC 式 UDP AutoConnect 已启动: $qgcUdpListenPort');
      } else {
        debugPrint('⚠️ [数传联动] QGC 式 UDP AutoConnect 启动失败');
      }
    }
  }

  static bool _isPrivateHost(String host) {
    if (host.startsWith('192.168.')) return true;
    if (host.startsWith('10.')) return true;
    if (host.startsWith('172.')) {
      final parts = host.split('.');
      if (parts.length >= 2) {
        final second = int.tryParse(parts[1]);
        if (second != null && second >= 16 && second <= 31) return true;
      }
    }
    return false;
  }
}
