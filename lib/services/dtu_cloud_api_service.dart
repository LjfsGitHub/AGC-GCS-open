import 'package:dio/dio.dart';

import '../utils/dtu_track_merge.dart';
import '../utils/dtu_link_health.dart';
import 'package:flutter/foundation.dart';
import '../config/app_config.dart';
import '../models/dtu_speed_session.dart';
import '../utils/dtu_pilot_label.dart';
import '../utils/map_geometry_limits.dart';
import 'storage_service.dart';

class DtuSpeedRankEntry {
  final int rank;
  final String displayName;
  final String imei;
  final double maxSpeedKmh;
  final bool isMe;
  final String? nickname;
  final String? avatarUrl;

  const DtuSpeedRankEntry({
    required this.rank,
    required this.displayName,
    required this.imei,
    required this.maxSpeedKmh,
    this.isMe = false,
    this.nickname,
    this.avatarUrl,
  });

  factory DtuSpeedRankEntry.fromJson(Map<String, dynamic> json) {
    double speed = 0;
    final s = json['max_speed_kmh'] ?? json['maxSpeedKmh'];
    if (s is num) speed = s.toDouble();
    final nickname = dtuSanitizePilotLabel(
      json['nickname']?.toString() ?? '',
    );
    final display = dtuSanitizePilotLabel(
      json['display_name']?.toString() ?? '',
    );
    final alias = dtuSanitizePilotLabel(json['alias']?.toString() ?? '');
    final label = dtuResolvePilotLabel(
      nickname: nickname.isNotEmpty ? nickname : null,
      alias: alias.isNotEmpty ? alias : null,
      displayName: display.isNotEmpty ? display : null,
    );
    return DtuSpeedRankEntry(
      rank: json['rank'] is num ? (json['rank'] as num).toInt() : 0,
      displayName: label,
      imei: json['imei']?.toString() ?? '',
      maxSpeedKmh: speed,
      isMe: json['is_me'] == true || json['isMe'] == true,
      nickname: nickname.isNotEmpty ? nickname : null,
      avatarUrl: json['avatar_url']?.toString(),
    );
  }
}

class DtuSpeedRankMe {
  final int rank;
  final double maxSpeedKmh;
  final int totalParticipants;

  const DtuSpeedRankMe({
    this.rank = 0,
    this.maxSpeedKmh = 0,
    this.totalParticipants = 0,
  });

  factory DtuSpeedRankMe.fromJson(Map<String, dynamic> json) {
    double speed = 0;
    final s = json['max_speed_kmh'] ?? json['maxSpeedKmh'];
    if (s is num) speed = s.toDouble();
    return DtuSpeedRankMe(
      rank: json['rank'] is num ? (json['rank'] as num).toInt() : 0,
      maxSpeedKmh: speed,
      totalParticipants: json['total'] is num
          ? (json['total'] as num).toInt()
          : (json['total_participants'] is num
              ? (json['total_participants'] as num).toInt()
              : 0),
    );
  }
}

class DtuTrackPoint {
  final double lon;
  final double lat;
  final DateTime recordedAt;
  final String source;

  const DtuTrackPoint({
    required this.lon,
    required this.lat,
    required this.recordedAt,
    this.source = '',
  });

  factory DtuTrackPoint.fromJson(Map<String, dynamic> json) {
    DateTime? recordedAt;
    final raw = json['recorded_at'];
    if (raw is String && raw.isNotEmpty) {
      recordedAt = DateTime.tryParse(raw);
    }
    double? lon;
    double? lat;
    final gLon = json['lon'];
    final gLat = json['lat'];
    if (gLon is num) lon = gLon.toDouble();
    if (gLat is num) lat = gLat.toDouble();
    return DtuTrackPoint(
      lon: lon ?? 0,
      lat: lat ?? 0,
      recordedAt: recordedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
      source: json['source']?.toString() ?? '',
    );
  }
}

class DtuImeiBinding {
  final String imei;
  final String alias;
  final DateTime? boundAt;
  final bool dtuOnline;
  final bool dtuStale;
  final DateTime? lastSeenAt;
  final bool agcOnline;
  final bool mgmtOnline;

  /// 云服 ResyncMgmtForDTU：管理通道已与数传同 IP 配对且可下发命令；null=旧版 API 无此字段。
  final bool? mgmtReady;

  const DtuImeiBinding({
    required this.imei,
    this.alias = '',
    this.boundAt,
    this.dtuOnline = false,
    this.dtuStale = false,
    this.lastSeenAt,
    this.agcOnline = false,
    this.mgmtOnline = false,
    this.mgmtReady,
  });

  factory DtuImeiBinding.fromJson(Map<String, dynamic> json) {
    DateTime? boundAt;
    final raw = json['bound_at'];
    if (raw is String && raw.isNotEmpty) {
      boundAt = DateTime.tryParse(raw);
    }
    return DtuImeiBinding(
      imei: json['imei']?.toString() ?? '',
      alias: json['alias']?.toString() ?? '',
      boundAt: boundAt,
      dtuOnline: json['dtu_online'] == true,
      dtuStale: json['dtu_stale'] == true,
      lastSeenAt: _parseLastSeen(json['last_seen_at']),
      agcOnline: json['agc_online'] == true,
      mgmtOnline: json['mgmt_online'] == true,
      mgmtReady: DtuLinkHealth.parseMgmtReady(json),
    );
  }

  String get displayName => alias.isNotEmpty ? '$alias ($imei)' : imei;
}

DateTime? _parseLastSeen(Object? raw) {
  if (raw is String && raw.isNotEmpty) {
    return DateTime.tryParse(raw);
  }
  return null;
}

class DtuImeiStatus {
  final String imei;
  final bool dtuOnline;
  final bool dtuStale;
  final DateTime? lastSeenAt;
  final bool agcOnline;
  final bool mgmtOnline;
  final bool? mgmtReady;
  final double? lon;
  final double? lat;
  final bool? gpsStale;
  final DateTime? gpsUpdatedAt;

  const DtuImeiStatus({
    required this.imei,
    this.dtuOnline = false,
    this.dtuStale = false,
    this.lastSeenAt,
    this.agcOnline = false,
    this.mgmtOnline = false,
    this.mgmtReady,
    this.lon,
    this.lat,
    this.gpsStale,
    this.gpsUpdatedAt,
  });

  factory DtuImeiStatus.fromJson(Map<String, dynamic> json) {
    double? lon;
    double? lat;
    bool? gpsStale;
    DateTime? gpsUpdatedAt;
    final gps = json['gps'];
    if (gps is Map) {
      final gLon = gps['lon'];
      final gLat = gps['lat'];
      if (gLon is num) lon = gLon.toDouble();
      if (gLat is num) lat = gLat.toDouble();
      gpsStale = gps['stale'] == true ? true : false;
      final rawUpdated = gps['updated_at'];
      if (rawUpdated is String && rawUpdated.isNotEmpty) {
        gpsUpdatedAt = DateTime.tryParse(rawUpdated);
      }
    }
    return DtuImeiStatus(
      imei: json['imei']?.toString() ?? '',
      dtuOnline: json['dtu_online'] == true,
      dtuStale: json['dtu_stale'] == true,
      lastSeenAt: _parseLastSeen(json['last_seen_at']),
      agcOnline: json['agc_online'] == true,
      mgmtOnline: json['mgmt_online'] == true,
      mgmtReady: DtuLinkHealth.parseMgmtReady(json),
      lon: lon,
      lat: lat,
      gpsStale: gpsStale,
      gpsUpdatedAt: gpsUpdatedAt,
    );
  }
}

class DtuCommandResult {
  final bool ok;
  final String raw;
  final Map<String, dynamic> parsed;

  const DtuCommandResult({
    required this.ok,
    this.raw = '',
    this.parsed = const {},
  });

  factory DtuCommandResult.fromJson(Map<String, dynamic> json) {
    final parsed = json['parsed'];
    return DtuCommandResult(
      ok: json['ok'] == true,
      raw: json['raw']?.toString() ?? '',
      parsed: parsed is Map ? Map<String, dynamic>.from(parsed) : const {},
    );
  }
}

class DtuModuleTelemetry {
  final String imei;
  final bool mgmtOnline;
  final bool? mgmtReady;
  final int? csq;
  final int? vbatMv;
  final String iccid;
  final String firmwareVer;
  final DateTime? updatedAt;
  final String? refreshError;

  const DtuModuleTelemetry({
    required this.imei,
    this.mgmtOnline = false,
    this.mgmtReady,
    this.csq,
    this.vbatMv,
    this.iccid = '',
    this.firmwareVer = '',
    this.updatedAt,
    this.refreshError,
  });

  factory DtuModuleTelemetry.fromJson(Map<String, dynamic> json) {
    DateTime? updatedAt;
    final raw = json['updated_at'];
    if (raw is String && raw.isNotEmpty) {
      updatedAt = DateTime.tryParse(raw);
    }
    int? csq;
    final c = json['csq'];
    if (c is num) csq = c.toInt();
    int? vbat;
    final v = json['vbat_mv'];
    if (v is num) vbat = v.toInt();
    return DtuModuleTelemetry(
      imei: json['imei']?.toString() ?? '',
      mgmtOnline: json['mgmt_online'] == true,
      mgmtReady: DtuLinkHealth.parseMgmtReady(json) ??
          DtuLinkHealth.mgmtReadyFromRefreshError(
              json['refresh_error']?.toString()),
      csq: csq,
      vbatMv: vbat,
      iccid: json['iccid']?.toString() ?? '',
      firmwareVer: json['firmware_ver']?.toString() ?? '',
      updatedAt: updatedAt,
      refreshError: json['refresh_error']?.toString(),
    );
  }
}

class DtuCloudApiException implements Exception {
  final String message;
  final int? statusCode;
  final String? code;
  const DtuCloudApiException(
    this.message, {
    this.statusCode,
    this.code,
  });

  @override
  String toString() => message;
}

class DtuCloudApiService {
  static const mavlinkRemoteSessionIdLength = 9;

  /// Sunflower-style 9-digit numeric session ID.
  static bool isValidMavlinkRemoteSessionId(String id) {
    final s = id.trim();
    if (s.length != mavlinkRemoteSessionIdLength) return false;
    return RegExp(r'^\d{9}$').hasMatch(s);
  }

  static final DtuCloudApiService _instance = DtuCloudApiService._internal();
  factory DtuCloudApiService() => _instance;
  DtuCloudApiService._internal();

  late Dio _dio;
  bool _initialized = false;

  void init() {
    if (_initialized) return;
    _initialized = true;
    _dio = Dio(
      BaseOptions(
        baseUrl: AppConfig.dtuCloudBaseUrl,
        connectTimeout: AppConfig.connectTimeout,
        receiveTimeout: AppConfig.receiveTimeout,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) {
        final token = StorageService().getToken();
        if ((token ?? '').isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
      onError: (error, handler) async {
        if (error.response?.statusCode != 401) {
          handler.next(error);
          return;
        }
        final refreshed = await _refreshAccessToken();
        if (!refreshed) {
          handler.next(error);
          return;
        }
        final opts = error.requestOptions;
        final token = StorageService().getToken();
        if ((token ?? '').isNotEmpty) {
          opts.headers['Authorization'] = 'Bearer $token';
        }
        try {
          final res = await _dio.fetch(opts);
          handler.resolve(res);
        } catch (e) {
          handler.next(e is DioException ? e : error);
        }
      },
    ));
  }

  /// 401 时用主站 refresh_token 换新 access_token（与 ApiService 一致）。
  Future<bool> _refreshAccessToken() async {
    final storage = StorageService();
    final ref = storage.getRefreshToken();
    if (ref == null || ref.isEmpty) return false;
    try {
      final res = await Dio(BaseOptions(
        baseUrl: AppConfig.baseUrl,
        connectTimeout: AppConfig.connectTimeout,
        receiveTimeout: AppConfig.receiveTimeout,
      )).post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refresh_token': ref},
        options: Options(headers: {'Content-Type': 'application/json'}),
      );
      final data = res.data;
      final access = data?['access_token'] as String?;
      if (access == null || access.isEmpty) return false;
      await storage.setToken(access);
      if (data?['refresh_token'] != null) {
        await storage.setRefreshToken(data!['refresh_token'] as String);
      }
      final expiresIn =
          data?['expires_in'] is int ? data!['expires_in'] as int : 7200;
      await storage.setTokenExpiry(
        DateTime.now().millisecondsSinceEpoch + expiresIn * 1000,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Dio get dio {
    if (!_initialized) init();
    return _dio;
  }

  Future<List<DtuImeiBinding>> listBindings() async {
    try {
      final res = await dio.get<Map<String, dynamic>>('/dtu/imei/list');
      final items = res.data?['items'];
      if (items is! List) return [];
      return items
          .whereType<Map>()
          .map((e) => DtuImeiBinding.fromJson(Map<String, dynamic>.from(e)))
          .where((b) => b.imei.length == 15)
          .toList();
    } on DioException catch (e) {
      throw _wrapDio(e);
    }
  }

  Future<void> bindImei(
    String imei, {
    String alias = '',
    String nickname = '',
    String avatarUrl = '',
  }) async {
    final trimmed = imei.trim();
    if (trimmed.length != 15) {
      throw const DtuCloudApiException(
        'imei must be 15 digits',
        code: 'BAD_REQUEST',
      );
    }
    try {
      await dio.post('/dtu/imei/bind', data: {
        'imei': trimmed,
        'alias': alias.trim(),
        'nickname': nickname.trim(),
        'avatar_url': avatarUrl.trim(),
      });
    } on DioException catch (e) {
      throw _wrapDio(e);
    }
  }

  /// 同步 AGC 账号昵称/头像到云服（极速榜按 IMEI→user_id 展示）。
  Future<void> syncUserProfile({
    String nickname = '',
    String avatarUrl = '',
  }) async {
    final nick = nickname.trim();
    final avatar = avatarUrl.trim();
    if (nick.isEmpty && avatar.isEmpty) return;
    try {
      await dio.put('/dtu/profile', data: {
        'nickname': nick,
        'avatar_url': avatar,
      });
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return;
      throw _wrapDio(e);
    }
  }

  Future<void> unbindImei(String imei) async {
    try {
      await dio.delete('/dtu/imei/$imei');
    } on DioException catch (e) {
      throw _wrapDio(e);
    }
  }

  Future<DtuImeiStatus> getStatus(String imei) async {
    try {
      final res = await dio.get<Map<String, dynamic>>('/dtu/imei/$imei/status');
      final data = res.data;
      if (data == null) {
        throw const DtuCloudApiException('status response error');
      }
      return DtuImeiStatus.fromJson(data);
    } on DioException catch (e) {
      throw _wrapDio(e);
    }
  }

  Future<DtuCommandResult> sendCommand(
    String imei,
    String cmd, {
    int timeoutMs = 12000,
  }) async {
    final trimmed = cmd.trim();
    if (trimmed.isEmpty) {
      throw const DtuCloudApiException('cmd required', code: 'BAD_REQUEST');
    }
    try {
      final res = await dio.post<Map<String, dynamic>>(
        '/dtu/imei/$imei/command',
        data: {'cmd': trimmed, 'timeout_ms': timeoutMs},
        options:
            Options(receiveTimeout: Duration(milliseconds: timeoutMs + 5000)),
      );
      final data = res.data;
      if (data == null) {
        throw const DtuCloudApiException('command response error');
      }
      return DtuCommandResult.fromJson(data);
    } on DioException catch (e) {
      throw _wrapDio(e);
    }
  }

  Future<DtuModuleTelemetry> getTelemetry(
    String imei, {
    bool refresh = false,
  }) async {
    try {
      final path = refresh
          ? '/dtu/imei/$imei/telemetry?refresh=1'
          : '/dtu/imei/$imei/telemetry';
      final res = await dio.get<Map<String, dynamic>>(
        path,
        options: refresh
            ? Options(receiveTimeout: const Duration(seconds: 90))
            : null,
      );
      final data = res.data;
      if (data == null) {
        throw const DtuCloudApiException('telemetry response error');
      }
      return DtuModuleTelemetry.fromJson(data);
    } on DioException catch (e) {
      throw _wrapDio(e);
    }
  }

  Future<int?> getCsq(String imei) async {
    final t = await getTelemetry(imei, refresh: true);
    return t.csq;
  }

  Future<int?> getVbat(String imei) async {
    final t = await getTelemetry(imei, refresh: true);
    return t.vbatMv;
  }

  Future<List<DtuTrackPoint>> getTrack(
    String imei, {
    DateTime? from,
    DateTime? to,
    int limit = 2000,
    bool orderAsc = true,
  }) async {
    final trimmed = imei.trim();
    if (trimmed.length != 15) {
      throw const DtuCloudApiException(
        'imei must be 15 digits',
        code: 'BAD_REQUEST',
      );
    }
    try {
      final safeLimit = limit.clamp(1, MapGeometryLimits.maxTrackPoints);
      final query = <String, String>{
        'limit': safeLimit.toString(),
        'order': orderAsc ? 'asc' : 'desc',
      };
      if (from != null) {
        query['from'] = from.toUtc().toIso8601String();
      }
      if (to != null) {
        query['to'] = to.toUtc().toIso8601String();
      }
      final res = await dio.get<Map<String, dynamic>>(
        '/dtu/imei/$trimmed/track',
        queryParameters: query,
      );
      final points = res.data?['points'];
      if (points is! List) return [];
      final parsed = points
          .whereType<Map>()
          .map((e) => DtuTrackPoint.fromJson(Map<String, dynamic>.from(e)))
          .where((p) => p.lat.abs() > 1e-6 || p.lon.abs() > 1e-6)
          .toList();
      final merged = mergeTrackPreferFc(parsed);
      return MapGeometryLimits.sample(
        merged,
        maxPoints: MapGeometryLimits.maxTrackPoints,
      );
    } on DioException catch (e) {
      throw _wrapDio(e);
    }
  }

  /// 上报测速会话极速（写入云服排行，全用户可见）。
  Future<DtuSpeedReport> reportSpeedSession({
    required String imei,
    required double maxSpeedKmh,
    String nickname = '',
    String avatarUrl = '',
  }) async {
    final trimmed = imei.trim();
    if (trimmed.length != 15 || maxSpeedKmh <= 0) {
      throw StateError('invalid speed report');
    }
    try {
      final res =
          await dio.post<Map<String, dynamic>>('/rankings/report', data: {
        'imei': trimmed,
        'max_speed_kmh': maxSpeedKmh,
        'nickname': nickname.trim(),
        'avatar_url': avatarUrl.trim(),
      });
      final data = res.data ?? {};
      return DtuSpeedReport.fromJson(data);
    } on DioException catch (e) {
      throw _wrapDio(e);
    }
  }

  /// 我的已上传测速记录。
  Future<({List<DtuSpeedReport> items, int total})> listMySpeedReports({
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final res = await dio.get<Map<String, dynamic>>(
        '/rankings/my-reports',
        queryParameters: {'limit': limit, 'offset': offset},
      );
      final data = res.data ?? {};
      final itemsRaw = data['items'];
      final items = itemsRaw is List
          ? itemsRaw
              .whereType<Map>()
              .map((e) => DtuSpeedReport.fromJson(Map<String, dynamic>.from(e)))
              .where((r) => r.id > 0)
              .toList()
          : <DtuSpeedReport>[];
      final total =
          data['total'] is num ? (data['total'] as num).toInt() : items.length;
      return (items: items, total: total);
    } on DioException catch (e) {
      throw _wrapDio(e);
    }
  }

  Future<void> deleteSpeedReport(int id) async {
    if (id <= 0) return;
    try {
      await dio.delete<dynamic>('/rankings/reports/$id');
    } on DioException catch (e) {
      throw _wrapDio(e);
    }
  }

  /// 极速排行榜（云服 `GET /rankings/speed`）。
  Future<List<DtuSpeedRankEntry>> getSpeedRankings({
    String period = 'today',
    int limit = 100,
  }) async {
    try {
      final res = await dio.get<Map<String, dynamic>>(
        '/rankings/speed',
        queryParameters: {'period': period, 'limit': limit},
      );
      final items = res.data?['items'];
      if (items is! List) return [];
      return items
          .whereType<Map>()
          .map((e) => DtuSpeedRankEntry.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        return _localSpeedRankingsFallback(period: period, limit: limit);
      }
      throw _wrapDio(e);
    }
  }

  /// 我的排名与当日极速（云服 `GET /rankings/me`）。
  Future<DtuSpeedRankMe?> getMySpeedRanking({String period = 'today'}) async {
    try {
      final res = await dio.get<Map<String, dynamic>>(
        '/rankings/me',
        queryParameters: {'period': period},
      );
      final data = res.data;
      if (data == null) return null;
      return DtuSpeedRankMe.fromJson(data);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      throw _wrapDio(e);
    }
  }

  /// 云服未部署排行 API 时，用本地缓存极速作为占位榜。
  Future<List<DtuSpeedRankEntry>> _localSpeedRankingsFallback({
    required String period,
    required int limit,
  }) async {
    if (period != 'today' && period != 'all') return [];
    final bindings = await listBindings();
    final entries = <DtuSpeedRankEntry>[];
    final storage = StorageService();
    await storage.init();
    final userInfo = storage.getUserInfo();
    final userNick = userInfo?['nickname']?.toString().trim() ?? '';
    final userAvatar = userInfo?['avatar_url']?.toString();
    for (final b in bindings) {
      final prefix = 'dtu_stats_${b.imei}_';
      final max = period == 'all'
          ? storage.getDouble('${prefix}all_time_max_kmh',
              storage.getDouble('${prefix}today_max_kmh', 0))
          : storage.getDouble('${prefix}today_max_kmh', 0);
      if (max <= 0) continue;
      final label = dtuResolvePilotLabel(
        nickname: userNick.isNotEmpty ? userNick : null,
        alias: b.alias.isNotEmpty ? b.alias : null,
      );
      entries.add(DtuSpeedRankEntry(
        rank: 0,
        displayName: label,
        imei: b.imei,
        maxSpeedKmh: max,
        isMe: true,
        nickname: userNick.isNotEmpty ? userNick : null,
        avatarUrl: userAvatar,
      ));
    }
    entries.sort((a, b) => b.maxSpeedKmh.compareTo(a.maxSpeedKmh));
    for (var i = 0; i < entries.length; i++) {
      entries[i] = DtuSpeedRankEntry(
        rank: i + 1,
        displayName: entries[i].displayName,
        imei: entries[i].imei,
        maxSpeedKmh: entries[i].maxSpeedKmh,
        isMe: entries[i].isMe,
        nickname: entries[i].nickname,
        avatarUrl: entries[i].avatarUrl,
      );
    }
    return entries.take(limit).toList();
  }

  bool _isLegacyDtuApi404(String path) {
    if (!path.startsWith('/dtu/')) return false;
    return path.contains('/telemetry') ||
        path.contains('/command') ||
        path.contains('/track') ||
        path.contains('/assist');
  }

  DtuCloudApiException _wrapDio(DioException e) {
    final status = e.response?.statusCode;
    final data = e.response?.data;
    String msg = 'request failed';
    String? errCode;
    if (status == 504) {
      if (data is Map && data['code'] == 'REBOOT_UNVERIFIED') {
        msg = 'reboot unverified';
        errCode = 'REBOOT_UNVERIFIED';
      } else {
        msg = 'module command timeout';
        errCode = 'TIMEOUT';
      }
    } else if (status == 404 && _isLegacyDtuApi404(e.requestOptions.path)) {
      msg = 'dtu api outdated';
      errCode = 'API_OUTDATED';
    } else if (status == 503 &&
        (e.requestOptions.path.contains('/command') ||
            e.requestOptions.path.contains('/telemetry'))) {
      final dataCode = data is Map ? data['code']?.toString() : null;
      if (dataCode == 'MGMT_BUSY') {
        msg = 'mgmt channel busy';
        errCode = 'MGMT_BUSY';
      } else {
        msg = 'mgmt channel offline';
        errCode = 'MGMT_OFFLINE';
      }
    } else if (status == 502 || status == 503) {
      msg = 'service unavailable';
      errCode = 'UNAVAILABLE';
    } else if (data is Map) {
      errCode = data['code']?.toString();
      msg = data['message']?.toString() ?? msg;
    } else if (e.message != null && e.message!.isNotEmpty) {
      msg = e.message!;
    }
    if (kDebugMode) {
      debugPrint('[DtuCloudApi] $status ${errCode ?? ''} $msg');
    }
    return DtuCloudApiException(msg, statusCode: status, code: errCode);
  }

  Future<void> createAssist({
    required String imei,
    required String verifyCode,
    required String verifyPolicy,
  }) async {
    final trimmed = imei.trim();
    if (trimmed.length != 15) {
      throw const DtuCloudApiException(
        'imei must be 15 digits',
        code: 'BAD_REQUEST',
      );
    }
    try {
      await dio.post('/dtu/assist/create', data: {
        'imei': trimmed,
        'verify_code': verifyCode.trim(),
        'verify_policy': verifyPolicy.trim(),
      });
    } on DioException catch (e) {
      throw _wrapDio(e);
    }
  }

  Future<DtuAssistStatus> getAssistStatus(String imei) async {
    try {
      final res = await dio.get<Map<String, dynamic>>(
        '/dtu/assist/status',
        queryParameters: {'imei': imei.trim()},
      );
      final data = res.data;
      if (data == null) {
        throw const DtuCloudApiException('assist status response error');
      }
      return DtuAssistStatus.fromJson(data);
    } on DioException catch (e) {
      throw _wrapDio(e);
    }
  }

  Future<void> revokeAssist(String imei) async {
    try {
      await dio.delete(
        '/dtu/assist/revoke',
        queryParameters: {'imei': imei.trim()},
      );
    } on DioException catch (e) {
      throw _wrapDio(e);
    }
  }

  Future<DtuAssistRedeemResult> redeemAssist({
    required String imei,
    required String verifyCode,
  }) async {
    try {
      final res = await dio.post<Map<String, dynamic>>(
        '/dtu/assist/redeem',
        data: {
          'imei': imei.trim(),
          'verify_code': verifyCode.trim(),
        },
      );
      final data = res.data;
      if (data == null) {
        throw const DtuCloudApiException('assist redeem response error');
      }
      return DtuAssistRedeemResult.fromJson(data);
    } on DioException catch (e) {
      throw _wrapDio(e);
    }
  }

  Future<void> revokeAssistSession(String imei) async {
    try {
      await dio.post('/dtu/assist/sessions/revoke', data: {
        'imei': imei.trim(),
      });
    } on DioException catch (e) {
      throw _wrapDio(e);
    }
  }

  Future<String> createMavlinkRemoteSession({String alias = ''}) async {
    try {
      final res = await dio.post<Map<String, dynamic>>(
        '/mavlink/remote/sessions',
        data: {'alias': alias.trim()},
      );
      final id = res.data?['session_id']?.toString() ?? '';
      if (!isValidMavlinkRemoteSessionId(id)) {
        throw const DtuCloudApiException('invalid session_id in response');
      }
      return id;
    } on DioException catch (e) {
      throw _wrapDio(e);
    }
  }

  Future<void> createMavlinkRemoteAssist({
    required String sessionId,
    required String verifyCode,
    required String verifyPolicy,
  }) async {
    final sid = sessionId.trim();
    if (!isValidMavlinkRemoteSessionId(sid)) {
      throw const DtuCloudApiException(
        'invalid session_id',
        code: 'BAD_REQUEST',
      );
    }
    try {
      await dio.post('/mavlink/remote/assist/create', data: {
        'session_id': sid,
        'verify_code': verifyCode.trim(),
        'verify_policy': verifyPolicy.trim(),
      });
    } on DioException catch (e) {
      throw _wrapDio(e);
    }
  }

  Future<MavlinkRemoteAssistStatus> getMavlinkRemoteAssistStatus(
    String sessionId,
  ) async {
    try {
      final res = await dio.get<Map<String, dynamic>>(
        '/mavlink/remote/assist/status',
        queryParameters: {'session_id': sessionId.trim()},
      );
      final data = res.data;
      if (data == null) {
        throw const DtuCloudApiException('assist status response error');
      }
      return MavlinkRemoteAssistStatus.fromJson(data);
    } on DioException catch (e) {
      throw _wrapDio(e);
    }
  }

  Future<void> revokeMavlinkRemoteAssist(String sessionId) async {
    try {
      await dio.delete(
        '/mavlink/remote/assist/revoke',
        queryParameters: {'session_id': sessionId.trim()},
      );
    } on DioException catch (e) {
      throw _wrapDio(e);
    }
  }

  Future<MavlinkRemoteRedeemResult> redeemMavlinkRemoteAssist({
    required String sessionId,
    required String verifyCode,
  }) async {
    try {
      final res = await dio.post<Map<String, dynamic>>(
        '/mavlink/remote/assist/redeem',
        data: {
          'session_id': sessionId.trim(),
          'verify_code': verifyCode.trim(),
        },
      );
      final data = res.data;
      if (data == null) {
        throw const DtuCloudApiException('assist redeem response error');
      }
      return MavlinkRemoteRedeemResult.fromJson(data);
    } on DioException catch (e) {
      throw _wrapDio(e);
    }
  }

  Future<void> revokeMavlinkRemoteAssistSession(String sessionId) async {
    try {
      await dio.post('/mavlink/remote/assist/sessions/revoke', data: {
        'session_id': sessionId.trim(),
      });
    } on DioException catch (e) {
      throw _wrapDio(e);
    }
  }
}

class DtuAssistStatus {
  final String imei;
  final bool active;
  final String verifyPolicy;
  final bool agcOnline;
  final bool remoteConnected;
  final int lastGuestId;
  final DateTime? expiresAt;
  final DateTime? usedAt;

  const DtuAssistStatus({
    required this.imei,
    this.active = false,
    this.verifyPolicy = 'once',
    this.agcOnline = false,
    this.remoteConnected = false,
    this.lastGuestId = 0,
    this.expiresAt,
    this.usedAt,
  });

  factory DtuAssistStatus.fromJson(Map<String, dynamic> json) {
    DateTime? parse(String key) {
      final raw = json[key];
      if (raw is String && raw.isNotEmpty) return DateTime.tryParse(raw);
      return null;
    }

    return DtuAssistStatus(
      imei: json['imei']?.toString() ?? '',
      active: json['active'] == true,
      verifyPolicy: json['verify_policy']?.toString() ?? 'once',
      agcOnline: json['agc_online'] == true,
      remoteConnected: json['remote_connected'] == true,
      lastGuestId: json['last_guest_id'] is num
          ? (json['last_guest_id'] as num).toInt()
          : 0,
      expiresAt: parse('expires_at'),
      usedAt: parse('used_at'),
    );
  }
}

class DtuAssistRedeemResult {
  final String assistToken;
  final String imei;
  final bool ownerSessionActive;

  const DtuAssistRedeemResult({
    required this.assistToken,
    required this.imei,
    this.ownerSessionActive = false,
  });

  factory DtuAssistRedeemResult.fromJson(Map<String, dynamic> json) {
    return DtuAssistRedeemResult(
      assistToken: json['assist_token']?.toString() ?? '',
      imei: json['imei']?.toString() ?? '',
      ownerSessionActive: json['owner_session_active'] == true,
    );
  }
}

class MavlinkRemoteAssistStatus {
  final String sessionId;
  final bool active;
  final String verifyPolicy;
  final bool hostOnline;
  final bool remoteConnected;
  final int lastGuestId;
  final DateTime? expiresAt;
  final DateTime? usedAt;

  const MavlinkRemoteAssistStatus({
    required this.sessionId,
    this.active = false,
    this.verifyPolicy = 'once',
    this.hostOnline = false,
    this.remoteConnected = false,
    this.lastGuestId = 0,
    this.expiresAt,
    this.usedAt,
  });

  factory MavlinkRemoteAssistStatus.fromJson(Map<String, dynamic> json) {
    DateTime? parse(String key) {
      final raw = json[key];
      if (raw is String && raw.isNotEmpty) return DateTime.tryParse(raw);
      return null;
    }

    return MavlinkRemoteAssistStatus(
      sessionId: json['session_id']?.toString() ?? '',
      active: json['active'] == true,
      verifyPolicy: json['verify_policy']?.toString() ?? 'once',
      hostOnline: json['host_online'] == true,
      remoteConnected:
          json['remote_connected'] == true || json['guest_online'] == true,
      lastGuestId: json['last_guest_id'] is num
          ? (json['last_guest_id'] as num).toInt()
          : 0,
      expiresAt: parse('expires_at'),
      usedAt: parse('used_at'),
    );
  }
}

class MavlinkRemoteRedeemResult {
  final String assistToken;
  final String sessionId;
  final bool ownerSessionActive;

  const MavlinkRemoteRedeemResult({
    required this.assistToken,
    required this.sessionId,
    this.ownerSessionActive = false,
  });

  factory MavlinkRemoteRedeemResult.fromJson(Map<String, dynamic> json) {
    return MavlinkRemoteRedeemResult(
      assistToken: json['assist_token']?.toString() ?? '',
      sessionId: json['session_id']?.toString() ?? '',
      ownerSessionActive: json['owner_session_active'] == true,
    );
  }
}
