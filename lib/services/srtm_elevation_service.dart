import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'geotiff_parser.dart';
import 'dem_cache_service.dart';
import 'dem_download_service.dart';

/// SRTM3 (.hgt) 高程服务，供 MAVLink Terrain Protocol 使用。
/// 瓦片 1°×1°，1201×1201，3 角秒分辨率；按需下载并本地缓存。
class SrtmElevationService {
  static final SrtmElevationService _instance = SrtmElevationService._();
  factory SrtmElevationService() => _instance;
  SrtmElevationService._();

  static const int _srtm3Samples = 1201;
  static const String _skadiBaseUrl =
      'https://s3.amazonaws.com/elevation-tiles-prod/skadi';

  Directory? _cacheDir;
  bool _initialized = false;
  final Dio _dio = Dio();
  final Map<String, _HgtTile> _memoryCache = {};
  final Map<String, GeoTIFFParser> _geotiffCache = {};

  /// 下载进度回调 (0..1, status)
  void Function(double progress, String status)? onDownloadProgress;

  Future<void> init() async {
    if (_initialized) return;
    final docDir = await getApplicationDocumentsDirectory();
    _cacheDir = Directory(path.join(docDir.path, 'srtm'));
    if (!await _cacheDir!.exists()) {
      await _cacheDir!.create(recursive: true);
    }
    _initialized = true;
    debugPrint('🗻 [SRTM] 缓存目录: ${_cacheDir!.path}');
  }

  Directory? get cacheDir => _cacheDir;

  /// 瓦片 SW 角坐标与文件名（SRTM 命名：N47E011.hgt）。
  static ({int swLat, int swLon, String name}) tileIndex(double lat, double lon) {
    final swLat = lat.floor();
    final swLon = lon.floor();
    final latHem = swLat >= 0 ? 'N' : 'S';
    final lonHem = swLon >= 0 ? 'E' : 'W';
    final name =
        '$latHem${swLat.abs().toString().padLeft(2, '0')}${lonHem}${swLon.abs().toString().padLeft(3, '0')}.hgt';
    return (swLat: swLat, swLon: swLon, name: name);
  }

  /// 单点 MSL 高程（米）；失败返回 null。
  Future<double?> getAltitudeMsl(double lat, double lon) async {
    await init();

    final demAlt = await _tryGeotiffElevation(lat, lon);
    if (demAlt != null) return demAlt;

    final tile = await _loadTileForCoordinate(lat, lon);
    if (tile == null) return null;
    return tile.sample(lat, lon);
  }

  /// 4×4 块 16 个 int16 高程（MSL 米），供 TERRAIN_DATA 使用。
  Future<List<int>> getBlockElevationsInt16(
    List<({double lat, double lon})> samplePoints,
  ) async {
    final result = <int>[];
    for (final p in samplePoints) {
      final alt = await getAltitudeMsl(p.lat, p.lon);
      if (alt == null) {
        result.add(0);
      } else {
        result.add(alt.round().clamp(-32768, 32767));
      }
    }
    return result;
  }

  /// 预下载区域所需 SRTM 瓦片。
  Future<void> prefetchRegion({
    required double minLat,
    required double maxLat,
    required double minLon,
    required double maxLon,
    void Function(double progress, String status)? onProgress,
  }) async {
    await init();
    final tiles = <String>{};
    final latStart = minLat.floor();
    final latEnd = maxLat.floor();
    final lonStart = minLon.floor();
    final lonEnd = maxLon.floor();
    for (var lat = latStart; lat <= latEnd; lat++) {
      for (var lon = lonStart; lon <= lonEnd; lon++) {
        tiles.add(tileIndex(lat + 0.5, lon + 0.5).name);
      }
    }
    final list = tiles.toList()..sort();
    for (var i = 0; i < list.length; i++) {
      final name = list[i];
      final progress = list.isEmpty ? 1.0 : (i + 1) / list.length;
      onProgress?.call(progress, name);
      onDownloadProgress?.call(progress, name);
      final parts = _parseTileName(name);
      if (parts != null) {
        await _ensureTileLoaded(parts.$1, parts.$2, name);
      }
    }
  }

  /// 已缓存瓦片列表。
  Future<List<SrtmCachedTileInfo>> listCachedTiles() async {
    await init();
    if (_cacheDir == null || !await _cacheDir!.exists()) return [];
    final files = await _cacheDir!
        .list()
        .where((e) => e is File && e.path.endsWith('.hgt'))
        .cast<File>()
        .toList();
    final result = <SrtmCachedTileInfo>[];
    for (final f in files) {
      final size = await f.length();
      final name = path.basename(f.path);
      final parsed = _parseTileName(name);
      result.add(SrtmCachedTileInfo(
        fileName: name,
        swLat: parsed?.$1 ?? 0,
        swLon: parsed?.$2 ?? 0,
        sizeBytes: size,
        filePath: f.path,
      ));
    }
    result.sort((a, b) => a.fileName.compareTo(b.fileName));
    return result;
  }

  Future<int> getCacheSizeBytes() async {
    final tiles = await listCachedTiles();
    return tiles.fold<int>(0, (sum, t) => sum + t.sizeBytes);
  }

  Future<void> clearCache() async {
    await init();
    _memoryCache.clear();
    if (_cacheDir != null && await _cacheDir!.exists()) {
      await for (final entity in _cacheDir!.list()) {
        if (entity is File) {
          await entity.delete();
        }
      }
    }
  }

  (int swLat, int swLon)? _parseTileName(String name) {
    final base = name.replaceAll('.hgt', '');
    if (base.length < 7) return null;
    final latHem = base[0];
    final lonHem = base[3];
    final latVal = int.tryParse(base.substring(1, 3));
    final lonVal = int.tryParse(base.substring(4, 7));
    if (latVal == null || lonVal == null) return null;
    final swLat = latHem == 'S' ? -latVal : latVal;
    final swLon = lonHem == 'W' ? -lonVal : lonVal;
    return (swLat, swLon);
  }

  Future<_HgtTile?> _loadTileForCoordinate(double lat, double lon) async {
    final idx = tileIndex(lat, lon);
    return _ensureTileLoaded(idx.swLat, idx.swLon, idx.name);
  }

  Future<_HgtTile?> _ensureTileLoaded(
      int swLat, int swLon, String fileName) async {
    if (_memoryCache.containsKey(fileName)) {
      return _memoryCache[fileName];
    }
    await init();
    final localFile = File(path.join(_cacheDir!.path, fileName));
    if (!await localFile.exists()) {
      final ok = await _downloadTile(swLat, swLon, fileName, localFile);
      if (!ok) return null;
    }
    try {
      final bytes = await localFile.readAsBytes();
      final tile = _HgtTile.fromBytes(swLat, swLon, bytes);
      _memoryCache[fileName] = tile;
      return tile;
    } catch (e) {
      debugPrint('🗻 [SRTM] 解析 $fileName 失败: $e');
      return null;
    }
  }

  Future<bool> _downloadTile(
      int swLat, int swLon, String fileName, File dest) async {
    final latHem = swLat >= 0 ? 'N' : 'S';
    final lonHem = swLon >= 0 ? 'E' : 'W';
    final base =
        '$latHem${swLat.abs().toString().padLeft(2, '0')}${lonHem}${swLon.abs().toString().padLeft(3, '0')}';
    final latBand = '$latHem${swLat.abs().toString().padLeft(2, '0')}';
    final url = '$_skadiBaseUrl/$latBand/$base.hgt.gz';
    try {
      debugPrint('🗻 [SRTM] 下载: $url');
      final response = await _dio.get<List<int>>(
        url,
        options: Options(responseType: ResponseType.bytes),
      );
      if (response.data == null) return false;
      final raw = Uint8List.fromList(response.data!);
      final decoded = gzip.decode(raw);
      await dest.writeAsBytes(decoded);
      debugPrint('🗻 [SRTM] 已缓存: ${dest.path}');
      return true;
    } catch (e) {
      debugPrint('🗻 [SRTM] 下载失败 $fileName: $e');
      return false;
    }
  }

  /// 中国等区域：优先使用已缓存 GeoTIFF DEM。
  Future<double?> _tryGeotiffElevation(double lat, double lon) async {
    try {
      final cacheService = DemCacheService();
      await cacheService.init();
      final bounds = DemBounds(
        minLat: lat - 0.01,
        maxLat: lat + 0.01,
        minLon: lon - 0.01,
        maxLon: lon + 0.01,
      );
      final paths = await cacheService.getCachedDemPaths(bounds);
      if (paths.isEmpty) return null;

      for (final filePath in paths) {
        final parser = await _getGeotiffParser(filePath);
        if (parser == null) continue;
        final elev = parser.getElevation(lat, lon);
        if (elev.isFinite && elev > -500 && elev < 9000) {
          return elev;
        }
      }
    } catch (e) {
      debugPrint('🗻 [SRTM] GeoTIFF 回退失败: $e');
    }
    return null;
  }

  Future<GeoTIFFParser?> _getGeotiffParser(String filePath) async {
    if (_geotiffCache.containsKey(filePath)) {
      return _geotiffCache[filePath];
    }
    final file = File(filePath);
    if (!await file.exists()) return null;
    try {
      final parser = GeoTIFFParser(file);
      await parser.load();
      _geotiffCache[filePath] = parser;
      return parser;
    } catch (_) {
      return null;
    }
  }
}

class SrtmCachedTileInfo {
  final String fileName;
  final int swLat;
  final int swLon;
  final int sizeBytes;
  final String filePath;

  const SrtmCachedTileInfo({
    required this.fileName,
    required this.swLat,
    required this.swLon,
    required this.sizeBytes,
    required this.filePath,
  });
}

class _HgtTile {
  final int swLat;
  final int swLon;
  final Int16List _data;
  final int _samples;

  _HgtTile({
    required this.swLat,
    required this.swLon,
    required Int16List data,
    required int samples,
  })  : _data = data,
        _samples = samples;

  factory _HgtTile.fromBytes(int swLat, int swLon, Uint8List bytes) {
    final side = math.sqrt(bytes.length / 2).round();
    final samples = side >= _srtm3Samples ? _srtm3Samples : side;
    final bd = ByteData.sublistView(bytes);
    final data = Int16List(samples * samples);
    for (var i = 0; i < data.length; i++) {
      data[i] = bd.getInt16(i * 2, Endian.big);
    }
    return _HgtTile(swLat: swLat, swLon: swLon, data: data, samples: samples);
  }

  static const int _srtm3Samples = 1201;

  double sample(double lat, double lon) {
    final northLat = swLat + 1.0;
    final relLat = (northLat - lat).clamp(0.0, 1.0);
    final relLon = (lon - swLon).clamp(0.0, 1.0);
    final maxIdx = (_samples - 1).toDouble();
    final row = (relLat * maxIdx).clamp(0.0, maxIdx);
    final col = (relLon * maxIdx).clamp(0.0, maxIdx);

    final r0 = row.floor().clamp(0, _samples - 2);
    final c0 = col.floor().clamp(0, _samples - 2);
    final fr = row - r0;
    final fc = col - c0;

    final z11 = _read(r0, c0);
    final z12 = _read(r0, c0 + 1);
    final z21 = _read(r0 + 1, c0);
    final z22 = _read(r0 + 1, c0 + 1);

    if (z11 == null || z12 == null || z21 == null || z22 == null) {
      return z11 ?? z12 ?? z21 ?? z22 ?? 0.0;
    }

    final z1 = z11 * (1 - fc) + z12 * fc;
    final z2 = z21 * (1 - fc) + z22 * fc;
    return z1 * (1 - fr) + z2 * fr;
  }

  double? _read(int row, int col) {
    final v = _data[row * _samples + col];
    if (v <= -32768 || v >= 32767) return null;
    return v.toDouble();
  }
}
