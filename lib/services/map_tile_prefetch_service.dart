import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../services/map_tile_cache_service.dart';
import '../utils/map_tile_payload_limits.dart';

class MapTileDownloadBounds {
  final double minLat;
  final double maxLat;
  final double minLon;
  final double maxLon;

  const MapTileDownloadBounds({
    required this.minLat,
    required this.maxLat,
    required this.minLon,
    required this.maxLon,
  });

  MapTileDownloadBounds normalized() {
    final minLatN = math.min(minLat, maxLat);
    final maxLatN = math.max(minLat, maxLat);
    final minLonN = math.min(minLon, maxLon);
    final maxLonN = math.max(minLon, maxLon);
    return MapTileDownloadBounds(
      minLat: minLatN,
      maxLat: maxLatN,
      minLon: minLonN,
      maxLon: maxLonN,
    );
  }
}

class MapTileLayerConfig {
  final String source;
  final String layerType;
  final String urlTemplate;
  final List<String> subdomains;

  const MapTileLayerConfig({
    required this.source,
    required this.layerType,
    required this.urlTemplate,
    this.subdomains = const [],
  });
}

class MapTilePrefetchEstimate {
  final int totalTiles;
  final int totalRequests;
  final int zoomMin;
  final int zoomMax;
  final int layers;

  const MapTilePrefetchEstimate({
    required this.totalTiles,
    required this.totalRequests,
    required this.zoomMin,
    required this.zoomMax,
    required this.layers,
  });
}

class MapTilePrefetchProgress {
  final int completed;
  final int total;
  final int skipped;
  final int failed;

  const MapTilePrefetchProgress({
    required this.completed,
    required this.total,
    required this.skipped,
    required this.failed,
  });

  double get ratio => total <= 0 ? 0 : completed / total;
}

class MapTilePrefetchResult {
  final int total;
  final int completed;
  final int skipped;
  final int failed;
  final bool cancelled;

  const MapTilePrefetchResult({
    required this.total,
    required this.completed,
    required this.skipped,
    required this.failed,
    required this.cancelled,
  });
}

typedef MapTilePrefetchProgressCallback = void Function(
    MapTilePrefetchProgress progress);

/// 离线地图瓦片预下载服务
class MapTilePrefetchService {
  static const int defaultConcurrency = 8;
  static const Duration defaultTimeout = Duration(seconds: 12);
  static const int maxZoomLimit = 19; // 安全上限（flutter_map 默认一般到18）
  static const double mercatorMaxLat = 85.05112878;

  final Dio _dio;
  final MapTileCacheService _cache;

  MapTilePrefetchService({
    Dio? dio,
    MapTileCacheService? cacheService,
  })  : _dio = dio ?? Dio(),
        _cache = cacheService ?? MapTileCacheService();

  MapTilePrefetchEstimate estimate({
    required MapTileDownloadBounds bounds,
    required int zoomMin,
    required int zoomMax,
    required int layers,
  }) {
    final normalized = bounds.normalized();
    final zMin = zoomMin.clamp(0, maxZoomLimit);
    final zMax = zoomMax.clamp(0, maxZoomLimit);
    final zStart = math.min(zMin, zMax);
    final zEnd = math.max(zMin, zMax);

    int totalTiles = 0;
    for (int z = zStart; z <= zEnd; z++) {
      final r = _tileRangeForBounds(normalized, z);
      final count = (r.xMax - r.xMin + 1) * (r.yMax - r.yMin + 1);
      totalTiles += count;
    }

    return MapTilePrefetchEstimate(
      totalTiles: totalTiles,
      totalRequests: totalTiles * math.max(1, layers),
      zoomMin: zStart,
      zoomMax: zEnd,
      layers: layers,
    );
  }

  Future<MapTilePrefetchResult> prefetchRegion({
    required MapTileDownloadBounds bounds,
    required int zoomMin,
    required int zoomMax,
    required List<MapTileLayerConfig> layers,
    MapTilePrefetchProgressCallback? onProgress,
    CancelToken? cancelToken,
    int concurrency = defaultConcurrency,
    bool skipExisting = true,
  }) async {
    final normalized = bounds.normalized();
    final zMin = zoomMin.clamp(0, maxZoomLimit);
    final zMax = zoomMax.clamp(0, maxZoomLimit);
    final zStart = math.min(zMin, zMax);
    final zEnd = math.max(zMin, zMax);

    await _cache.init();

    final estimateInfo = estimate(
      bounds: normalized,
      zoomMin: zStart,
      zoomMax: zEnd,
      layers: layers.length,
    );

    int processed = 0;
    int skipped = 0;
    int failed = 0;
    final total = estimateInfo.totalRequests;

    final token = cancelToken ?? CancelToken();
    final pool = _AsyncPool(concurrency.clamp(1, 32));
    bool schedulingCancelled = false;
    bool schedulingFinished = false;

    void report() {
      onProgress?.call(
        MapTilePrefetchProgress(
          completed: processed,
          total: total,
          skipped: skipped,
          failed: failed,
        ),
      );
    }

    final done = Completer<void>();
    int inFlight = 0;
    int scheduled = 0; // 实际已调度的请求数（用于 debug/统计）

    Future<void> scheduleTask(Future<void> Function() task) async {
      if (schedulingCancelled) return;
      if (token.isCancelled) {
        schedulingCancelled = true;
        return;
      }

      await pool.acquire();
      inFlight++;
      scheduled++;

      // ignore: unawaited_futures
      () async {
        try {
          if (!token.isCancelled) {
            await task();
          }
        } catch (_) {
          // 任务内部已计数，不再抛出
        } finally {
          inFlight--;
          pool.release();
          if (!done.isCompleted && schedulingFinished && inFlight <= 0) {
            done.complete();
          }
        }
      }();
    }

    for (final layer in layers) {
      for (int z = zStart; z <= zEnd; z++) {
        if (token.isCancelled) {
          schedulingCancelled = true;
          break;
        }

        final range = _tileRangeForBounds(normalized, z);
        for (int x = range.xMin; x <= range.xMax; x++) {
          if (token.isCancelled) {
            schedulingCancelled = true;
            break;
          }
          for (int y = range.yMin; y <= range.yMax; y++) {
            if (token.isCancelled) {
              schedulingCancelled = true;
              break;
            }

            await scheduleTask(() async {
              try {
                if (skipExisting) {
                  final exists = await _cache.hasCachedTile(
                      layer.source, layer.layerType, z, x, y);
                  if (exists) {
                    skipped++;
                    return;
                  }
                }

                final url =
                    _buildUrl(layer.urlTemplate, layer.subdomains, z, x, y);
                final data = await _download(url, token);
                if (data != null) {
                  await _cache.saveTileToCache(
                    layer.source,
                    layer.layerType,
                    z,
                    x,
                    y,
                    data,
                    offlinePrefetch: true,
                  );
                } else {
                  failed++;
                }
              } catch (e) {
                failed++;
                debugPrint(
                    '🗺️ [离线地图] 下载失败 $z/$x/$y (${layer.source}/${layer.layerType}): $e');
              } finally {
                processed++;
                if (processed % 20 == 0 || processed == total) report();
              }
            });
          }
        }
      }
    }

    schedulingFinished = true;
    if (!done.isCompleted && inFlight <= 0) {
      done.complete();
    }

    // 如果没调度任何任务
    if (scheduled == 0) {
      report();
      return MapTilePrefetchResult(
        total: total,
        completed: 0,
        skipped: 0,
        failed: 0,
        cancelled: token.isCancelled,
      );
    }

    // 等待全部完成（或取消）
    if (!done.isCompleted) {
      await done.future;
    }

    report();
    return MapTilePrefetchResult(
      total: total,
      completed: processed,
      skipped: skipped,
      failed: failed,
      cancelled: token.isCancelled,
    );
  }

  Future<Uint8List?> _download(String url, CancelToken token) async {
    try {
      final resp = await _dio.get<ResponseBody>(
        url,
        cancelToken: token,
        options: Options(
          responseType: ResponseType.stream,
          receiveTimeout: defaultTimeout,
          sendTimeout: defaultTimeout,
        ),
      );
      if (resp.statusCode != 200 || resp.data == null) return null;
      return MapTilePayloadLimits.collectStream(resp.data!.stream);
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) return null;
      return null;
    } catch (_) {
      return null;
    }
  }

  String _buildUrl(
      String template, List<String> subdomains, int z, int x, int y) {
    var url = template
        .replaceAll('{z}', z.toString())
        .replaceAll('{x}', x.toString())
        .replaceAll('{y}', y.toString());

    if (url.contains('{s}')) {
      if (subdomains.isNotEmpty) {
        final idx = (x + y) % subdomains.length;
        url = url.replaceAll('{s}', subdomains[idx]);
      } else {
        url = url.replaceAll('{s}', '');
      }
    }
    return url;
  }

  _TileRange _tileRangeForBounds(MapTileDownloadBounds b, int z) {
    final minLon = _clampLon(b.minLon);
    final maxLon = _clampLon(b.maxLon);
    final minLat = _clampLat(b.minLat);
    final maxLat = _clampLat(b.maxLat);

    final n = 1 << z;
    final xMin = _lonToTileX(minLon, z).clamp(0, n - 1);
    final xMax = _lonToTileX(maxLon, z).clamp(0, n - 1);

    // 注意：tileY 随纬度向南增大，所以用 maxLat 算 yMin，minLat 算 yMax
    final yMin = _latToTileY(maxLat, z).clamp(0, n - 1);
    final yMax = _latToTileY(minLat, z).clamp(0, n - 1);

    final x0 = math.min(xMin, xMax);
    final x1 = math.max(xMin, xMax);
    final y0 = math.min(yMin, yMax);
    final y1 = math.max(yMin, yMax);

    return _TileRange(xMin: x0, xMax: x1, yMin: y0, yMax: y1);
  }

  double _clampLat(double lat) => lat.clamp(-mercatorMaxLat, mercatorMaxLat);
  double _clampLon(double lon) => lon.clamp(-180.0, 180.0);

  int _lonToTileX(double lon, int z) {
    final n = 1 << z;
    return ((lon + 180.0) / 360.0 * n).floor();
  }

  int _latToTileY(double lat, int z) {
    final n = 1 << z;
    final latRad = lat * math.pi / 180.0;
    final a = math.log(math.tan(latRad) + 1 / math.cos(latRad));
    return ((1 - a / math.pi) / 2 * n).floor();
  }
}

class _TileRange {
  final int xMin;
  final int xMax;
  final int yMin;
  final int yMax;

  const _TileRange({
    required this.xMin,
    required this.xMax,
    required this.yMin,
    required this.yMax,
  });
}

class _AsyncPool {
  final int _max;
  int _active = 0;
  final Queue<Completer<void>> _waiters = Queue();

  _AsyncPool(this._max);

  Future<void> acquire() async {
    if (_active < _max) {
      _active++;
      return;
    }
    final c = Completer<void>();
    _waiters.add(c);
    await c.future;
  }

  void release() {
    _active = math.max(0, _active - 1);
    if (_waiters.isNotEmpty && _active < _max) {
      _active++;
      _waiters.removeFirst().complete();
    }
  }
}
