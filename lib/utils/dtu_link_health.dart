import '../utils/app_text.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

/// DTU 链路展示用健康状态（结合 TCP 在线、活动过期、GPS 过期、管理通道可写）。
class DtuLinkHealth {
  final bool dtuOnline;
  final bool dtuStale;
  final bool? gpsStale;

  const DtuLinkHealth({
    required this.dtuOnline,
    this.dtuStale = false,
    this.gpsStale,
  });

  factory DtuLinkHealth.fromBinding({
    required bool dtuOnline,
    bool dtuStale = false,
  }) {
    return DtuLinkHealth(dtuOnline: dtuOnline, dtuStale: dtuStale);
  }

  factory DtuLinkHealth.fromStatus({
    required bool dtuOnline,
    bool dtuStale = false,
    bool? gpsStale,
  }) {
    return DtuLinkHealth(
      dtuOnline: dtuOnline,
      dtuStale: dtuStale,
      gpsStale: gpsStale,
    );
  }

  bool get isResponsive => dtuOnline && !dtuStale;

  String label(AppLocalizations l10n) {
    if (!dtuOnline || dtuStale) {
      if (dtuOnline && dtuStale) return AppText.ui('数传无响应');
      return AppText.ui('数传离线');
    }
    if (gpsStale == true) return AppText.ui('GPS 位置过期');
    return AppText.ui('数传在线');
  }

  /// 从云服 JSON 解析 [mgmt_ready]（新字段）；旧版云服无此字段时返回 null。
  static bool? parseMgmtReady(Map<String, dynamic>? json) {
    if (json == null || !json.containsKey('mgmt_ready')) return null;
    return json['mgmt_ready'] == true;
  }

  /// 管理通道展示。
  /// [mgmtReady] 来自云服 ResyncMgmtForDTU（:5002 与 :5001 同 IP 且可下发命令）。
  static String mgmtChannelLabel({
    required AppLocalizations l10n,
    required bool mgmtOnline,
    bool? mgmtReady,
    required bool dtuOnline,
    bool dtuStale = false,
  }) {
    if (!mgmtOnline) return l10n.dtuModuleMgmtOffline;
    if (!dtuOnline) return AppText.ui('管理通道已连接（数传离线）');
    if (dtuStale) return AppText.ui('管理通道已连接（数传无响应）');
    if (mgmtReady == false) {
      return AppText.ui('管理通道未配对（无法下发命令）');
    }
    if (mgmtReady == true) return l10n.dtuModuleMgmtOnline;
    if (mgmtOnline) return AppText.ui('管理通道占用中或状态待确认');
    return l10n.dtuModuleMgmtOffline;
  }

  /// 客户端可下发管理命令：必须云服明确返回 [mgmtReady]==true（不再用 mgmt_online 乐观推断）。
  static bool mgmtCommandsLikelyReady({
    bool? mgmtReady,
    required bool mgmtOnline,
    required bool dtuOnline,
    bool dtuStale = false,
  }) {
    if (!mgmtOnline || !dtuOnline || dtuStale) return false;
    return mgmtReady == true;
  }

  /// 遥测 refresh=1 失败时可推断管理通道不可用。
  static bool? mgmtReadyFromRefreshError(String? refreshError) {
    if (refreshError == null || refreshError.isEmpty) return null;
    final e = refreshError.toLowerCase();
    if (e.contains('mgmt channel offline') ||
        e.contains('mgmt channel busy') ||
        e.contains('mgmt command timeout') ||
        e.contains('管理通道')) {
      return false;
    }
    return null;
  }
}

DateTime? parseDtuLastSeenAt(Object? raw) {
  if (raw is String && raw.isNotEmpty) {
    return DateTime.tryParse(raw);
  }
  return null;
}

bool parseDtuStale(Object? raw) => raw == true;

bool? parseGpsStale(Map? gps) {
  if (gps == null) return null;
  return gps['stale'] == true ? true : false;
}
