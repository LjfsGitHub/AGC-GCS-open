import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;

import '../config/app_version.dart';
import '../models/offline_map_package_manifest.dart';
import 'map_tile_cache_service.dart';
import 'storage_service.dart';

enum MapTilePackagePhase {
  validating,
  exporting,
  importing,
  registering,
  done,
}

class MapTilePackageProgress {
  final int completed;
  final int total;
  final MapTilePackagePhase phase;

  const MapTilePackageProgress({
    required this.completed,
    required this.total,
    required this.phase,
  });
}

typedef MapTilePackageProgressCallback = void Function(
  MapTilePackageProgress progress,
);

class MapTilePackageImportResult {
  final bool success;
  final String? error;
  final Map<String, dynamic>? regionRecord;
  final int tilesImported;
  final int tilesSkipped;
  final int actualTileCount;
  final bool tileCountMismatch;

  const MapTilePackageImportResult({
    required this.success,
    this.error,
    this.regionRecord,
    this.tilesImported = 0,
    this.tilesSkipped = 0,
    this.actualTileCount = 0,
    this.tileCountMismatch = false,
  });
}

class MapTilePackageExportResult {
  final bool success;
  final String? error;
  final String? outputPath;
  final int tileCount;
  final int totalBytes;

  const MapTilePackageExportResult({
    required this.success,
    this.error,
    this.outputPath,
    this.tileCount = 0,
    this.totalBytes = 0,
  });
}

class MapTilePackageBuildResult {
  final bool success;
  final String? error;
  final Uint8List? bytes;
  final int tileCount;
  final int totalBytes;

  const MapTilePackageBuildResult({
    required this.success,
    this.error,
    this.bytes,
    this.tileCount = 0,
    this.totalBytes = 0,
  });
}

class _PreparedRegionExport {
  final bool success;
  final String? error;
  final List<OfflineRegionTileEntry> tiles;
  final OfflineMapPackageManifest? manifest;
  final int totalBytes;

  const _PreparedRegionExport({
    required this.success,
    this.error,
    this.tiles = const [],
    this.manifest,
    this.totalBytes = 0,
  });
}

/// 离线地图包导入/导出服务（`.agcmap.zip`）。
class MapTilePackageService {
  static const String storageKeyRegions = 'offline_map_regions_v1';
  static const int _isolateThresholdBytes = 50 * 1024 * 1024;

  final MapTileCacheService _cache;
  final StorageService _storage;

  MapTilePackageService({
    MapTileCacheService? cacheService,
    StorageService? storageService,
  })  : _cache = cacheService ?? MapTileCacheService(),
        _storage = storageService ?? StorageService();

  /// 读取 ZIP 中的 manifest（不解压瓦片）。
  Future<OfflineMapPackageManifest?> readManifestFromZip(String zipPath) async {
    try {
      final input = InputFileStream(zipPath);
      final archive = ZipDecoder().decodeBuffer(input, verify: true);
      for (final file in archive.files) {
        if (file.isFile &&
            path.basename(file.name) ==
                OfflineMapPackageManifest.manifestFileName) {
          final content = utf8.decode(file.content as List<int>);
          final json = jsonDecode(content);
          if (json is! Map<String, dynamic>) return null;
          final err = OfflineMapPackageManifest.validate(json);
          if (err != null) {
            debugPrint('🗺️ [地图包] manifest 校验失败: $err');
            return null;
          }
          return OfflineMapPackageManifest.fromJson(json);
        }
      }
      return null;
    } catch (e) {
      debugPrint('🗺️ [地图包] 读取 manifest 失败: $e');
      return null;
    }
  }

  /// 导出已下载区域为 `.agcmap.zip`。
  Future<MapTilePackageExportResult> exportRegion({
    required Map<String, dynamic> regionRecord,
    required String outputPath,
    MapTileRegionExportMode exportMode =
        MapTileRegionExportMode.offlinePrefetch,
    MapTilePackageProgressCallback? onProgress,
  }) async {
    final prepared = await _prepareRegionExport(
      regionRecord: regionRecord,
      exportMode: exportMode,
    );
    if (!prepared.success) {
      return MapTilePackageExportResult(
        success: false,
        error: prepared.error,
      );
    }

    final tiles = prepared.tiles;
    final manifest = prepared.manifest!;
    final totalBytes = prepared.totalBytes;

    final encoder = ZipFileEncoder();
    try {
      final outFile = File(outputPath);
      if (await outFile.exists()) {
        await outFile.delete();
      }
      encoder.create(outputPath);

      final manifestBytes = utf8.encode(jsonEncode(manifest.toJson()));
      encoder.addArchiveFile(
        ArchiveFile(
          OfflineMapPackageManifest.manifestFileName,
          manifestBytes.length,
          manifestBytes,
        ),
      );

      var completed = 0;
      final total = tiles.length + 1;
      onProgress?.call(MapTilePackageProgress(
        completed: completed,
        total: total,
        phase: MapTilePackagePhase.exporting,
      ));

      for (final tile in tiles) {
        encoder.addFile(tile.file, tile.zipEntryPath);
        completed++;
        if (completed % 20 == 0 || completed == total - 1) {
          onProgress?.call(MapTilePackageProgress(
            completed: completed,
            total: total,
            phase: MapTilePackagePhase.exporting,
          ));
        }
      }

      encoder.close();
      onProgress?.call(MapTilePackageProgress(
        completed: total,
        total: total,
        phase: MapTilePackagePhase.done,
      ));

      return MapTilePackageExportResult(
        success: true,
        outputPath: outputPath,
        tileCount: tiles.length,
        totalBytes: totalBytes,
      );
    } catch (e) {
      try {
        encoder.close();
      } catch (_) {}
      debugPrint('🗺️ [地图包] 导出失败: $e');
      return MapTilePackageExportResult(success: false, error: e.toString());
    }
  }

  Future<MapTilePackageBuildResult> buildRegionPackageBytes({
    required Map<String, dynamic> regionRecord,
    MapTileRegionExportMode exportMode =
        MapTileRegionExportMode.offlinePrefetch,
    MapTilePackageProgressCallback? onProgress,
  }) async {
    final prepared = await _prepareRegionExport(
      regionRecord: regionRecord,
      exportMode: exportMode,
    );
    if (!prepared.success) {
      return MapTilePackageBuildResult(
        success: false,
        error: prepared.error,
      );
    }

    final tiles = prepared.tiles;
    final manifest = prepared.manifest!;
    final archive = Archive();
    final manifestBytes = utf8.encode(jsonEncode(manifest.toJson()));
    archive.addFile(ArchiveFile(
      OfflineMapPackageManifest.manifestFileName,
      manifestBytes.length,
      manifestBytes,
    ));

    var completed = 0;
    final total = tiles.length + 1;
    onProgress?.call(MapTilePackageProgress(
      completed: completed,
      total: total,
      phase: MapTilePackagePhase.exporting,
    ));

    try {
      for (final tile in tiles) {
        final bytes = await tile.file.readAsBytes();
        archive.addFile(ArchiveFile(tile.zipEntryPath, bytes.length, bytes));
        completed++;
        if (completed % 20 == 0 || completed == total - 1) {
          onProgress?.call(MapTilePackageProgress(
            completed: completed,
            total: total,
            phase: MapTilePackagePhase.exporting,
          ));
        }
      }

      final encoded = ZipEncoder().encode(archive);
      if (encoded == null) {
        return const MapTilePackageBuildResult(
          success: false,
          error: 'zip encode failed',
        );
      }

      onProgress?.call(MapTilePackageProgress(
        completed: total,
        total: total,
        phase: MapTilePackagePhase.done,
      ));

      return MapTilePackageBuildResult(
        success: true,
        bytes: Uint8List.fromList(encoded),
        tileCount: tiles.length,
        totalBytes: prepared.totalBytes,
      );
    } catch (e) {
      debugPrint('🗺️ [地图包] 构建失败: $e');
      return MapTilePackageBuildResult(success: false, error: e.toString());
    }
  }

  Future<_PreparedRegionExport> _prepareRegionExport({
    required Map<String, dynamic> regionRecord,
    required MapTileRegionExportMode exportMode,
  }) async {
    await _cache.init();
    final cacheDir = _cache.cacheDir;
    if (cacheDir == null) {
      return const _PreparedRegionExport(
        success: false,
        error: 'cache not initialized',
      );
    }

    final bounds = (regionRecord['bounds'] as Map?) ?? const {};
    final sourceIndex = (regionRecord['mapSource'] as num?)?.toInt() ?? 0;
    final mapLayerType = (regionRecord['mapLayerType'] as num?)?.toInt() ?? 1;
    final zoomMin = (regionRecord['zoomMin'] as num?)?.toInt() ?? 12;
    final zoomMax = (regionRecord['zoomMax'] as num?)?.toInt() ?? 18;
    final source = OfflineMapPackageManifest.mapSourceFromIndex(sourceIndex);
    final layerTypes =
        OfflineMapPackageManifest.layerTypesForSource(source, mapLayerType);

    final tiles = await _cache.listOfflineRegionTileFiles(
      layerTypes: layerTypes,
      source: source,
      minLat: (bounds['minLat'] as num?)?.toDouble() ?? 0,
      maxLat: (bounds['maxLat'] as num?)?.toDouble() ?? 0,
      minLon: (bounds['minLon'] as num?)?.toDouble() ?? 0,
      maxLon: (bounds['maxLon'] as num?)?.toDouble() ?? 0,
      zoomMin: zoomMin,
      zoomMax: zoomMax,
      exportMode: exportMode,
    );

    if (tiles.isEmpty) {
      return const _PreparedRegionExport(
        success: false,
        error: 'no tiles found',
      );
    }

    final pointsRaw = regionRecord['points'];
    final points = <Map<String, double>>[];
    if (pointsRaw is List) {
      for (final p in pointsRaw) {
        if (p is Map) {
          points.add({
            'lat': (p['lat'] as num?)?.toDouble() ?? 0,
            'lon': (p['lon'] as num?)?.toDouble() ?? 0,
          });
        }
      }
    }

    int totalBytes = 0;
    for (final t in tiles) {
      try {
        totalBytes += await t.file.length();
      } catch (_) {}
    }

    final manifest = OfflineMapPackageManifest(
      mapSource: source,
      mapLayerType: mapLayerType,
      zoomMin: zoomMin,
      zoomMax: zoomMax,
      bounds: {
        'minLat': (bounds['minLat'] as num?)?.toDouble() ?? 0,
        'maxLat': (bounds['maxLat'] as num?)?.toDouble() ?? 0,
        'minLon': (bounds['minLon'] as num?)?.toDouble() ?? 0,
        'maxLon': (bounds['maxLon'] as num?)?.toDouble() ?? 0,
      },
      points: points,
      layerTypes: layerTypes,
      tileCount: tiles.length,
      totalBytes: totalBytes,
      createdAt: (regionRecord['createdAt'] ?? DateTime.now().toIso8601String())
          .toString(),
      appVersion: AppVersion.version,
    );

    return _PreparedRegionExport(
      success: true,
      tiles: tiles,
      manifest: manifest,
      totalBytes: totalBytes,
    );
  }

  /// 导入 `.agcmap.zip` 到离线预下载目录并注册区域记录。
  Future<MapTilePackageImportResult> importPackage({
    required String zipPath,
    bool skipExisting = true,
    MapTilePackageProgressCallback? onProgress,
  }) async {
    await _cache.init();
    final cacheDir = _cache.cacheDir;
    if (cacheDir == null) {
      return const MapTilePackageImportResult(
        success: false,
        error: 'cache not initialized',
      );
    }

    onProgress?.call(const MapTilePackageProgress(
      completed: 0,
      total: 1,
      phase: MapTilePackagePhase.validating,
    ));

    final manifest = await readManifestFromZip(zipPath);
    if (manifest == null) {
      return const MapTilePackageImportResult(
        success: false,
        error: 'invalid manifest',
      );
    }

    final zipSize = await File(zipPath).length();
    final destRoot =
        path.join(cacheDir.path, MapTileCacheService.offlinePrefetchDirName);

    _ImportOutcome outcome;
    if (zipSize >= _isolateThresholdBytes) {
      outcome = await Isolate.run(() => _importZipInIsolate(
            _IsolateImportParams(
              zipPath: zipPath,
              destRoot: destRoot,
              skipExisting: skipExisting,
            ),
          ));
    } else {
      outcome = _extractZipToOfflinePrefetch(
        zipPath: zipPath,
        destRoot: destRoot,
        skipExisting: skipExisting,
        onProgress: onProgress,
      );
    }

    if (!outcome.success) {
      return MapTilePackageImportResult(
        success: false,
        error: outcome.error,
        tilesImported: outcome.imported,
        tilesSkipped: outcome.skipped,
        actualTileCount: outcome.imported,
      );
    }

    if (zipSize >= _isolateThresholdBytes) {
      onProgress?.call(MapTilePackageProgress(
        completed: outcome.imported + outcome.skipped,
        total: outcome.imported + outcome.skipped,
        phase: MapTilePackagePhase.importing,
      ));
    }

    onProgress?.call(const MapTilePackageProgress(
      completed: 1,
      total: 1,
      phase: MapTilePackagePhase.registering,
    ));

    final regionRecord = manifest.toRegionRecord();
    await _registerRegionRecord(regionRecord);
    await _storage.setBool('map_cache_enabled', true);
    await _storage.saveMapSource(
      (regionRecord['mapSource'] as num?)?.toInt() ?? 0,
    );
    await _storage.saveMapLayerType(manifest.mapLayerType);

    final tileCountMismatch = manifest.tileCount > 0 &&
        outcome.imported != manifest.tileCount &&
        !skipExisting;

    onProgress?.call(const MapTilePackageProgress(
      completed: 1,
      total: 1,
      phase: MapTilePackagePhase.done,
    ));

    return MapTilePackageImportResult(
      success: true,
      regionRecord: regionRecord,
      tilesImported: outcome.imported,
      tilesSkipped: outcome.skipped,
      actualTileCount: outcome.imported,
      tileCountMismatch: tileCountMismatch,
    );
  }

  Future<void> _registerRegionRecord(Map<String, dynamic> record) async {
    await _storage.init();
    final raw = _storage.getString(storageKeyRegions);
    final list = <Map<String, dynamic>>[];
    if (raw != null && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              list.add(Map<String, dynamic>.from(item));
            }
          }
        }
      } catch (_) {}
    }

    list.removeWhere((e) => _sameRegion(e, record));
    list.insert(0, record);
    if (list.length > 30) {
      list.removeRange(30, list.length);
    }
    await _storage.setString(storageKeyRegions, jsonEncode(list));
  }

  bool _sameRegion(Map<String, dynamic> a, Map<String, dynamic> b) {
    final ba = (a['bounds'] as Map?) ?? const {};
    final bb = (b['bounds'] as Map?) ?? const {};
    bool closeEq(Object? x, Object? y) {
      final dx = (x as num?)?.toDouble();
      final dy = (y as num?)?.toDouble();
      if (dx == null || dy == null) return false;
      return (dx - dy).abs() < 1e-6;
    }

    return a['mapSource'] == b['mapSource'] &&
        a['mapLayerType'] == b['mapLayerType'] &&
        a['zoomMin'] == b['zoomMin'] &&
        a['zoomMax'] == b['zoomMax'] &&
        closeEq(ba['minLat'], bb['minLat']) &&
        closeEq(ba['maxLat'], bb['maxLat']) &&
        closeEq(ba['minLon'], bb['minLon']) &&
        closeEq(ba['maxLon'], bb['maxLon']);
  }
}

class _ImportOutcome {
  final bool success;
  final String? error;
  final int imported;
  final int skipped;

  const _ImportOutcome({
    required this.success,
    this.error,
    this.imported = 0,
    this.skipped = 0,
  });
}

class _IsolateImportParams {
  final String zipPath;
  final String destRoot;
  final bool skipExisting;

  const _IsolateImportParams({
    required this.zipPath,
    required this.destRoot,
    required this.skipExisting,
  });
}

_ImportOutcome _importZipInIsolate(_IsolateImportParams params) {
  return _extractZipToOfflinePrefetch(
    zipPath: params.zipPath,
    destRoot: params.destRoot,
    skipExisting: params.skipExisting,
  );
}

_ImportOutcome _extractZipToOfflinePrefetch({
  required String zipPath,
  required String destRoot,
  required bool skipExisting,
  MapTilePackageProgressCallback? onProgress,
}) {
  try {
    final input = InputFileStream(zipPath);
    final archive = ZipDecoder().decodeBuffer(input, verify: true);
    var imported = 0;
    var skipped = 0;
    var tileTotal = 0;
    for (final file in archive.files) {
      if (!file.isFile) continue;
      final name = file.name.replaceAll('\\', '/');
      if (name == OfflineMapPackageManifest.manifestFileName) continue;
      if (!name.startsWith('${OfflineMapPackageManifest.tilesRootDir}/')) {
        continue;
      }
      tileTotal++;
    }

    var processed = 0;
    for (final file in archive.files) {
      if (!file.isFile) continue;
      final name = file.name.replaceAll('\\', '/');
      if (name == OfflineMapPackageManifest.manifestFileName) continue;
      if (!name.startsWith('${OfflineMapPackageManifest.tilesRootDir}/')) {
        continue;
      }

      final relative = name.substring(
        '${OfflineMapPackageManifest.tilesRootDir}/'.length,
      );
      final destPath = path.join(destRoot, relative);
      final destFile = File(destPath);

      if (skipExisting && destFile.existsSync()) {
        skipped++;
        processed++;
        continue;
      }

      destFile.parent.createSync(recursive: true);
      destFile.writeAsBytesSync(file.content as List<int>);
      imported++;
      processed++;

      if (onProgress != null &&
          (processed % 50 == 0 || processed == tileTotal)) {
        onProgress(MapTilePackageProgress(
          completed: processed,
          total: tileTotal,
          phase: MapTilePackagePhase.importing,
        ));
      }
    }

    return _ImportOutcome(success: true, imported: imported, skipped: skipped);
  } catch (e) {
    return _ImportOutcome(success: false, error: e.toString());
  }
}
