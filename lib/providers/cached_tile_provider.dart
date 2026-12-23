import 'dart:async';
import 'dart:collection';
import 'dart:ui' as ui;
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';
import '../models/map_offline_mode.dart';
import '../config/app_performance_hints.dart';
import '../services/map_tile_cache_service.dart';
import '../services/storage_service.dart';
import '../services/network_status_service.dart';
import '../utils/map_tile_image_codec.dart';
import '../utils/map_tile_interaction_policy.dart';
import '../utils/map_tile_payload_limits.dart';

/// 带缓存功能的地图瓦片提供者。
///
/// 加载策略由“离线工作模式 + 公网可达性”共同决定（见 [MapOfflineMode]）：
/// - 仅离线 / 智能模式且检测到无公网：直接读缓存（含父瓦片降级兜底），不发起网络请求，避免逐张超时卡顿。
/// - 在线优先 / 智能模式且公网可达：网络优先（短超时），失败回退缓存。
/// 瓦片加载健康度（诊断用）。
///
/// 地图「一片空白」时最缺的就是原因：是没网、被防盗链拒绝、还是图源 URL
/// 变了。这里把最近一次失败原因与连续失败次数暴露给 UI，页面可以直接
/// 把「底图加载失败（HTTP 418）」画在地图上，而不是让用户对着灰块猜。
class MapTileHealth {
  const MapTileHealth(this.failCount, this.reason);
  final int failCount;
  final String? reason;
}

class CachedTileProvider extends TileProvider {
  /// 连续失败次数（成功一次即清零）。UI 用 `ValueListenableBuilder` 监听。
  static final ValueNotifier<MapTileHealth> health =
      ValueNotifier<MapTileHealth>(const MapTileHealth(0, null));

  static void _noteSuccess() {
    if (health.value.failCount != 0) {
      health.value = const MapTileHealth(0, null);
    }
  }

  static void _noteFailure(String reason) {
    health.value = MapTileHealth(health.value.failCount + 1, reason);
  }

  final MapTileCacheService _cacheService = MapTileCacheService();
  final Dio _dio = Dio();
  final NetworkStatusService _networkStatus = NetworkStatusService();

  // 地图源和图层类型信息（用于缓存路径）
  final String source;
  final String layerType;
  final Map<String, String> _requestHeaders;

  // 并发下载控制
  static final Map<String, Completer<Uint8List?>> _downloadCompleters = {};
  static int _activeDownloads = 0;
  static int get maxConcurrentDownloads =>
      AppPerformanceHints.tileMaxConcurrentDownloads;

  static int get effectiveMaxConcurrentDownloads {
    if (MapTileInteractionPolicy.deferDiskTileIo) {
      return (maxConcurrentDownloads / 2).ceil().clamp(1, 3);
    }
    return maxConcurrentDownloads;
  }
  static final Queue<Completer<void>> _downloadQueue = Queue();

  // 网络瓦片下载超时（缩短，避免“在线却无公网”时长时间卡住）
  static const Duration downloadTimeout = Duration(seconds: 10);
  static const int maxTileResponseBytes =
      MapTilePayloadLimits.maxTileResponseBytes;
  static const int maxTileDimension = MapTilePayloadLimits.maxTileDimension;

  CachedTileProvider({
    required this.source,
    required this.layerType,
    Map<String, String>? requestHeaders,
  })  : _requestHeaders = requestHeaders == null || requestHeaders.isEmpty
            ? <String, String>{}
            : Map<String, String>.from(requestHeaders),
        super(
            headers: requestHeaders == null || requestHeaders.isEmpty
                ? <String, String>{}
                : Map<String, String>.from(requestHeaders)) {
    // 初始化缓存服务
    _cacheService.init();
    // 初始化网络状态监听（用于“有网优先走网络”）
    _networkStatus.init();
  }

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    return CachedNetworkImageProvider(
      coordinates: coordinates,
      options: options,
      source: source,
      layerType: layerType,
      cacheService: _cacheService,
      dio: _dio,
      requestHeaders: _requestHeaders,
    );
  }
}

/// 自定义的图片提供者，实现缓存逻辑
class CachedNetworkImageProvider
    extends ImageProvider<CachedNetworkImageProvider> {
  final TileCoordinates coordinates;
  final TileLayer options;
  final String source;
  final String layerType;
  final MapTileCacheService cacheService;
  final Dio dio;
  final Map<String, String> requestHeaders;
  final NetworkStatusService _networkStatus = NetworkStatusService();

  CachedNetworkImageProvider({
    required this.coordinates,
    required this.options,
    required this.source,
    required this.layerType,
    required this.cacheService,
    required this.dio,
    Map<String, String>? requestHeaders,
  }) : requestHeaders = requestHeaders == null || requestHeaders.isEmpty
            ? <String, String>{}
            : Map<String, String>.from(requestHeaders);

  @override
  Future<CachedNetworkImageProvider> obtainKey(
      ImageConfiguration configuration) {
    return SynchronousFuture(this);
  }

  @override
  ImageStreamCompleter loadImage(
    CachedNetworkImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(_loadFrame(key));
  }

  Future<ImageInfo> _loadFrame(CachedNetworkImageProvider key) async {
    final payload = await _loadAsync(key);
    if (payload is ui.Image) {
      return ImageInfo(image: payload, scale: 1);
    }
    final codec = await _decodeBytes(payload as Uint8List);
    try {
      final frame = await codec.getNextFrame();
      final image = frame.image.clone();
      frame.image.dispose();
      return ImageInfo(image: image, scale: 1);
    } finally {
      codec.dispose();
    }
  }

  Future<Object> _loadAsync(
    CachedNetworkImageProvider key,
  ) async {
    final z = key.coordinates.z.round();
    final x = key.coordinates.x.round();
    final y = key.coordinates.y.round();

    final storageService = StorageService();
    if (!storageService.isInitialized) {
      await storageService.init();
    }
    final isCacheEnabled = storageService.isMapCacheEnabled();
    final memoryOnlyDisk = isCacheEnabled &&
        MapTileInteractionPolicy.deferDiskTileIo;

    if (!isCacheEnabled) {
      // 未启用缓存：纯网络
      final data = await _downloadTile(key, z, x, y);
      if (data == null) {
        throw Exception('无法加载地图瓦片: $z/$x/$y');
      }
      return data;
    }

    final mode = storageService.getMapOfflineMode();
    await _networkStatus.init();
    final reachable = _networkStatus.effectiveOnline;

    // 根据模式决定是否允许联网、是否网络优先
    bool allowNetwork;
    bool networkFirst;
    switch (mode) {
      case MapOfflineMode.offlineOnly:
        allowNetwork = false;
        networkFirst = false;
        break;
      case MapOfflineMode.onlineFirst:
        allowNetwork = true;
        networkFirst = true;
        break;
      case MapOfflineMode.auto:
        allowNetwork = reachable;
        networkFirst = reachable;
        break;
    }

    Uint8List? tileData;

    if (networkFirst) {
      // 已缓存则直接读盘，避免在线重复下载同一瓦片
      final cachedExact = await cacheService.getCachedTile(
        key.source,
        key.layerType,
        z,
        x,
        y,
        memoryOnly: memoryOnlyDisk,
      );
      if (cachedExact != null) {
        return cachedExact;
      }
      tileData = await _downloadTile(key, z, x, y);
      if (tileData != null) {
        await cacheService.saveTileToCache(
            key.source, key.layerType, z, x, y, tileData);
        return tileData;
      }
      final lookup = await cacheService.getCachedTileWithFallback(
        key.source,
        key.layerType,
        z,
        x,
        y,
        memoryOnly: memoryOnlyDisk,
      );
      if (lookup != null) {
        return _decodeLookup(lookup);
      }
      throw Exception('无法加载地图瓦片: $z/$x/$y');
    }

    // 缓存优先（仅离线 / 智能模式无公网）
    final lookup = await cacheService.getCachedTileWithFallback(
      key.source,
      key.layerType,
      z,
      x,
      y,
      memoryOnly: memoryOnlyDisk,
    );
    if (lookup != null && lookup.isExact) {
      return lookup.bytes;
    }

    // 精确瓦片缺失：若允许联网（理论上此分支 allowNetwork 通常为 false），再尝试网络
    if (allowNetwork) {
      tileData = await _downloadTile(key, z, x, y);
      if (tileData != null) {
        await cacheService.saveTileToCache(
            key.source, key.layerType, z, x, y, tileData);
        return tileData;
      }
    }

    // 用父瓦片降级显示，避免白块
    if (lookup != null) {
      return _decodeLookup(lookup);
    }

    throw Exception('无法加载地图瓦片(无缓存): $z/$x/$y');
  }

  Future<ui.Codec> _decodeBytes(Uint8List data) async {
    return decodeMapTileCodec(data);
  }

  /// 父瓦片裁剪后直接返回 [ui.Image]。
  /// 不要再编码成 PNG 再解码：拖地图时几十张瓦片同时做这件事会堵死 UI 线程。
  Future<Object> _decodeLookup(CachedTileLookup lookup) async {
    if (lookup.isExact) return lookup.bytes;

    ui.Codec? codec;
    ui.Picture? picture;
    ui.Image? parent;
    try {
      codec = await decodeMapTileCodec(lookup.bytes);
      final frame = await codec.getNextFrame();
      parent = frame.image;

      final tileSize = parent.width;
      if (tileSize <= 0 || lookup.factor <= 0) return lookup.bytes;
      final srcSize = tileSize / lookup.factor;
      final srcRect = Rect.fromLTWH(
        lookup.subX * srcSize,
        lookup.subY * srcSize,
        srcSize,
        srcSize,
      );
      final dstRect = Rect.fromLTWH(0, 0, tileSize.toDouble(), tileSize.toDouble());

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final paint = Paint()
        ..filterQuality = FilterQuality.low
        ..isAntiAlias = false;
      canvas.drawImageRect(parent, srcRect, dstRect, paint);
      picture = recorder.endRecording();
      final cropped = await picture.toImage(tileSize, tileSize);
      return cropped;
    } catch (_) {
      return lookup.bytes;
    } finally {
      picture?.dispose();
      parent?.dispose();
      codec?.dispose();
    }
  }

  /// 从网络下载瓦片
  Future<Uint8List?> _downloadTile(
    CachedNetworkImageProvider key,
    int z,
    int x,
    int y,
  ) async {
    // 构建下载键，避免重复下载
    final downloadKey = '${key.source}/${key.layerType}/$z/$x/$y';

    // 检查是否正在下载
    final existingCompleter =
        CachedTileProvider._downloadCompleters[downloadKey];
    if (existingCompleter != null) {
      return existingCompleter.future;
    }

    // 等待下载槽位（使用队列而不是忙等待）
    await _waitForDownloadSlot();
    final queuedCompleter = CachedTileProvider._downloadCompleters[downloadKey];
    if (queuedCompleter != null) {
      _releaseDownloadSlot();
      return queuedCompleter.future;
    }

    // 创建新的下载任务
    final completer = Completer<Uint8List?>();
    CachedTileProvider._downloadCompleters[downloadKey] = completer;

    try {
      // 构建URL
      final url = _buildTileUrl(key, z, x, y);

      // 下载瓦片
      final response = await dio.get<ResponseBody>(
        url,
        options: Options(
          responseType: ResponseType.stream,
          receiveTimeout: CachedTileProvider.downloadTimeout,
          headers: key.requestHeaders.isEmpty ? null : key.requestHeaders,
        ),
      );

      final statusCode = response.statusCode;
      final declaredLength = int.tryParse(
        response.headers.value('content-length') ?? '',
      );
      if (declaredLength != null &&
          !MapTilePayloadLimits.isValidByteLength(declaredLength)) {
        throw Exception('tile response exceeds byte limit');
      }
      final data = statusCode == 200 && response.data != null
          ? await MapTilePayloadLimits.collectStream(response.data!.stream)
          : null;
      if (data != null &&
          MapTilePayloadLimits.isValidByteLength(data.length) &&
          statusCode != null &&
          statusCode == 200) {
        CachedTileProvider._noteSuccess();
        completer.complete(data);
        return data;
      } else {
        CachedTileProvider._noteFailure('HTTP $statusCode');
        throw Exception('下载失败: HTTP $statusCode');
      }
    } catch (e) {
      debugPrint('🗺️ [地图下载] 下载瓦片失败 $z/$x/$y: $e');
      // 只记原因，不让 UI 因单张瓦片失败就报警（阈值在页面侧判）。
      if (CachedTileProvider.health.value.failCount == 0) {
        CachedTileProvider._noteFailure(
            e.toString().replaceFirst('Exception: ', ''));
      }
      // 使用 complete(null)，避免并发等待同一 Completer 时 completeError 导致无法回退缓存
      if (!completer.isCompleted) {
        completer.complete(null);
      }
      return null;
    } finally {
      CachedTileProvider._downloadCompleters.remove(downloadKey);
      _releaseDownloadSlot();
    }
  }

  /// 等待下载槽位（使用队列机制）
  static Future<void> _waitForDownloadSlot() async {
    if (CachedTileProvider._activeDownloads <
        CachedTileProvider.effectiveMaxConcurrentDownloads) {
      CachedTileProvider._activeDownloads++;
      return;
    }

    // 如果已满，加入队列等待
    final completer = Completer<void>();
    CachedTileProvider._downloadQueue.add(completer);
    await completer.future;
  }

  /// 释放下载槽位并唤醒队列中的下一个
  static void _releaseDownloadSlot() {
    CachedTileProvider._activeDownloads--;

    // 如果有等待的任务，唤醒下一个
    if (CachedTileProvider._downloadQueue.isNotEmpty) {
      final nextCompleter = CachedTileProvider._downloadQueue.removeFirst();
      CachedTileProvider._activeDownloads++;
      nextCompleter.complete();
    }
  }

  /// 构建瓦片URL
  String _buildTileUrl(
    CachedNetworkImageProvider key,
    int z,
    int x,
    int y,
  ) {
    // 从options的urlTemplate构建URL
    final urlTemplateNullable = key.options.urlTemplate;
    if (urlTemplateNullable == null) {
      throw Exception('urlTemplate is null');
    }
    String urlTemplate = urlTemplateNullable;

    // 替换占位符
    urlTemplate = urlTemplate.replaceAll('{z}', z.toString());
    urlTemplate = urlTemplate.replaceAll('{x}', x.toString());
    urlTemplate = urlTemplate.replaceAll('{y}', y.toString());

    // 处理子域名
    final subdomains = key.options.subdomains;
    if (subdomains.isNotEmpty) {
      // 使用简单的轮询策略选择子域名
      final subdomainIndex = (x + y) % subdomains.length;
      final subdomain = subdomains[subdomainIndex];
      urlTemplate = urlTemplate.replaceAll('{s}', subdomain);
    } else {
      // 如果没有子域名配置，移除{s}占位符
      urlTemplate = urlTemplate.replaceAll('{s}', '');
    }

    return urlTemplate;
  }
}
