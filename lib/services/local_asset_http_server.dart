import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import '../config/app_config.dart';
import '../models/map_offline_mode.dart';
import 'map_tile_cache_service.dart';
import 'network_status_service.dart';
import 'storage_service.dart';
import '../utils/map_tile_image_codec.dart';
import '../utils/map_tile_payload_limits.dart';

/// Serves Flutter assets over localhost HTTP.
///
/// This is mainly used for Windows WebView2 (via `webview_windows`) because
/// loading Flutter assets directly (flutter-asset://) isn't supported there.
class LocalAssetHttpServer {
  static HttpServer? _server;
  static Completer<Uri>? _starting;
  static final Map<String, Future<Uint8List?>> _tileInflight = {};
  static const String _tileSource = 'tianditu';

  /// 3D 地形贴图瓦片代理 URL（同源，避免 WebView 缺 Referer 被天地图 418 拒绝）。
  /// [layer] 与 2D 地图 `img`/`vec` 一致，共用 [MapTileCacheService] 目录。
  static String tiandituImageryProxyTemplate(
    Uri base, {
    String layer = 'img',
  }) =>
      '${base.origin}/tiles/tianditu/$layer/{z}/{x}/{y}';

  static Future<Uri> ensureStarted() async {
    final existing = _server;
    if (existing != null) {
      return Uri.parse('http://127.0.0.1:${existing.port}/');
    }
    final inflight = _starting;
    if (inflight != null) return inflight.future;

    final c = Completer<Uri>();
    _starting = c;
    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      _server = server;
      server.listen(_handle);
      c.complete(Uri.parse('http://127.0.0.1:${server.port}/'));
    } catch (e, st) {
      c.completeError(e, st);
    } finally {
      _starting = null;
    }
    return c.future;
  }

  static Future<void> _handle(HttpRequest req) async {
    // 现场排查用：WebView2 导航报 `ERR_CONNECTION_ABORTED` 时，先看请求有没有
    // 真的到达这里。日志里完全没有 → 请求在 Chromium 网络层就被掐断（代理/
    // 安全软件/网络服务进程）；有请求但仍失败 → 看对应资源的返回。
    if (kDebugMode) {
      debugPrint('🌐 [LocalAsset] ${req.method} ${req.uri.path}'
          '${req.uri.query.isEmpty ? '' : '?${req.uri.query}'}'
          ' ua=${req.headers.value('user-agent') ?? '-'}');
    }
    try {
      final rawPath = req.uri.path; // begins with '/'
      var path = rawPath.startsWith('/') ? rawPath.substring(1) : rawPath;
      if (path.isEmpty) path = 'index.html';

      if (path.startsWith('tiles/tianditu/')) {
        await _proxyTiandituTile(req, path);
        return;
      }

      // Basic traversal protection.
      if (path.contains('..')) {
        req.response.statusCode = HttpStatus.forbidden;
        await req.response.close();
        return;
      }

      // Only serve registered assets.
      final key = path;
      ByteData data;
      try {
        data = await rootBundle.load(key);
      } catch (_) {
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
        return;
      }

      final bytes = data.buffer.asUint8List();
      req.response.headers.contentType = _contentTypeForPath(key);
      req.response.headers.set('Cache-Control', 'no-cache');
      req.response.add(bytes);
      await req.response.close();
    } catch (_) {
      try {
        req.response.statusCode = HttpStatus.internalServerError;
        await req.response.close();
      } catch (_) {}
    }
  }

  static Future<void> _proxyTiandituTile(HttpRequest req, String path) async {
    // tiles/tianditu/{layer}/{z}/{x}/{y} 或末尾带 .png
    final parts = path.split('/');
    if (parts.length < 6) {
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
      return;
    }
    final layer = parts[2];
    final z = int.tryParse(parts[3]);
    final x = int.tryParse(parts[4]);
    var yRaw = parts[5];
    if (yRaw.endsWith('.png')) yRaw = yRaw.substring(0, yRaw.length - 4);
    final y = int.tryParse(yRaw);
    if (z == null || x == null || y == null || (layer != 'img' && layer != 'vec')) {
      req.response.statusCode = HttpStatus.badRequest;
      await req.response.close();
      return;
    }

    final bytes = await _loadTiandituTile(layer, z, x, y);
    if (bytes == null || bytes.isEmpty) {
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
      return;
    }
    _writeTileResponse(req, bytes);
  }

  static void _writeTileResponse(HttpRequest req, Uint8List bytes) {
    req.response.statusCode = HttpStatus.ok;
    req.response.headers.contentType = ContentType('image', 'png');
    req.response.headers.set('Cache-Control', 'public, max-age=86400');
    req.response.headers.set('Access-Control-Allow-Origin', '*');
    req.response.add(bytes);
    req.response.close();
  }

  /// 与主地图 [MapTileCacheService] 共用 `map_tiles/tianditu/{layer}/z/x/y.png` 目录。
  /// 加载策略与 [CachedTileProvider] 对齐：尊重离线工作模式，并支持父瓦片降级兜底。
  static Future<Uint8List?> _loadTiandituTile(
    String layer,
    int z,
    int x,
    int y,
  ) async {
    final cache = MapTileCacheService();
    await cache.init();

    final storage = StorageService();
    await storage.init();
    final cacheEnabled = storage.isMapCacheEnabled();

    Future<Uint8List?> resolveLookup(CachedTileLookup lookup) async {
      if (lookup.isExact) return lookup.bytes;
      return _cropParentTile(lookup);
    }

    // 3D/2D 共用目录：精确命中或父瓦片降级（浏览缓存多为较低 zoom，3D 贴图常用 z18）
    final lookup =
        await cache.getCachedTileWithFallback(_tileSource, layer, z, x, y);
    if (lookup != null) {
      final resolved = await resolveLookup(lookup);
      if (resolved != null && resolved.isNotEmpty) return resolved;
    }

    if (!cacheEnabled) {
      return _fetchTiandituTileFromNetwork(layer, z, x, y);
    }

    final mode = storage.getMapOfflineMode();
    final networkStatus = NetworkStatusService();
    await networkStatus.init();
    final reachable = networkStatus.effectiveOnline;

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

    if (!networkFirst) {
      // 仅离线 / 智能模式无公网：不再发起网络请求，避免逐张超时导致 3D 贴图空白
      return null;
    }

    if (!allowNetwork) {
      return null;
    }

    final inflightKey = '$_tileSource/$layer/$z/$x/$y';
    final existing = _tileInflight[inflightKey];
    if (existing != null) {
      return existing;
    }

    final future = _fetchTiandituTileFromNetwork(layer, z, x, y).then(
      (bytes) async {
        if (bytes != null && bytes.isNotEmpty && cacheEnabled) {
          await cache.saveTileToCache(_tileSource, layer, z, x, y, bytes);
        }
        return bytes;
      },
    ).whenComplete(() {
      _tileInflight.remove(inflightKey);
    });
    _tileInflight[inflightKey] = future;
    final fromNetwork = await future;
    if (fromNetwork != null && fromNetwork.isNotEmpty) {
      return fromNetwork;
    }

    // 网络失败：再试一次缓存兜底（在线优先模式）
    final fallback =
        await cache.getCachedTileWithFallback(_tileSource, layer, z, x, y);
    if (fallback != null) {
      return resolveLookup(fallback);
    }
    return null;
  }

  /// 将父瓦片裁剪放大为 256×256，与 2D 地图降级显示一致。
  static Future<Uint8List?> _cropParentTile(CachedTileLookup lookup) async {
    ui.Codec? codec;
    ui.Picture? picture;
    ui.Image? parent;
    ui.Image? cropped;
    try {
      if (!MapTilePayloadLimits.isValidByteLength(lookup.bytes.length)) {
        return null;
      }
      codec = await decodeMapTileCodec(
        lookup.bytes,
        targetWidth: 512,
        targetHeight: 512,
      );
      final frame = await codec.getNextFrame();
      parent = frame.image;

      const tileSize = 256;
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
      cropped = await picture.toImage(tileSize, tileSize);
      final pngData = await cropped.toByteData(format: ui.ImageByteFormat.png);
      if (pngData != null) {
        return pngData.buffer.asUint8List();
      }
      return lookup.bytes;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ [LocalAssetHttpServer] 父瓦片裁剪失败: $e');
      }
      return lookup.bytes;
    } finally {
      cropped?.dispose();
      picture?.dispose();
      parent?.dispose();
      codec?.dispose();
    }
  }

  static Future<Uint8List?> _fetchTiandituTileFromNetwork(
    String layer,
    int z,
    int x,
    int y,
  ) async {
    final subdomain = (x + y) % 8;
    final key = AppConfig.tiandituKey;
    final upstream =
        'https://t$subdomain.tianditu.gov.cn/${layer}_w/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0&LAYER=$layer&STYLE=default&TILEMATRIXSET=w&FORMAT=tiles&TILEMATRIX=$z&TILEROW=$y&TILECOL=$x&tk=$key';

    final client = HttpClient();
    try {
      final request = await client.getUrl(Uri.parse(upstream));
      request.headers.set('Referer', 'https://www.tianditu.gov.cn/');
      request.headers.set(
        'User-Agent',
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
      );
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        if (kDebugMode) {
          debugPrint(
            '⚠️ [LocalAssetHttpServer] 天地图瓦片上游 ${response.statusCode}: z=$z x=$x y=$y',
          );
        }
        return null;
      }
      return MapTilePayloadLimits.collectStream(response);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ [LocalAssetHttpServer] 天地图瓦片代理失败: $e');
      }
      return null;
    } finally {
      client.close();
    }
  }

  static ContentType _contentTypeForPath(String p) {
    final lower = p.toLowerCase();
    if (lower.endsWith('.html')) return ContentType.html;
    if (lower.endsWith('.js'))
      return ContentType('application', 'javascript', charset: 'utf-8');
    if (lower.endsWith('.css'))
      return ContentType('text', 'css', charset: 'utf-8');
    if (lower.endsWith('.json')) return ContentType.json;
    if (lower.endsWith('.svg'))
      return ContentType('image', 'svg+xml', charset: 'utf-8');
    if (lower.endsWith('.png')) return ContentType('image', 'png');
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg'))
      return ContentType('image', 'jpeg');
    if (lower.endsWith('.gltf'))
      return ContentType('model', 'gltf+json', charset: 'utf-8');
    if (lower.endsWith('.glb')) return ContentType('model', 'gltf-binary');
    return ContentType.binary;
  }
}
