import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:agc_flutter/models/offline_map_package_manifest.dart';
import 'package:agc_flutter/services/map_tile_cache_service.dart';
import 'package:agc_flutter/services/map_tile_package_service.dart';
import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestPathProvider extends PathProviderPlatform {
  _TestPathProvider(this.root);

  final String root;

  @override
  Future<String?> getApplicationSupportPath() async => root;

  @override
  Future<String?> getTemporaryPath() async => p.join(root, 'tmp');
}

Map<String, double> _boundsForTile(int z, int x, int y) {
  double tileLon(int tx) => tx / math.pow(2, z) * 360.0 - 180.0;
  double tileLat(int ty) {
    final n = math.pi - 2.0 * math.pi * ty / math.pow(2, z);
    return 180.0 / math.pi * math.atan(0.5 * (math.exp(n) - math.exp(-n)));
  }

  return {
    'minLon': tileLon(x),
    'maxLon': tileLon(x + 1),
    'maxLat': tileLat(y),
    'minLat': tileLat(y + 1),
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('OfflineMapPackageManifest', () {
    test('validate accepts valid manifest', () {
      final json = <String, dynamic>{
        'format': OfflineMapPackageManifest.formatId,
        'version': 1,
        'mapSource': 'tianditu',
        'layerTypes': ['vec', 'vec_label'],
        'bounds': {
          'minLat': 31.0,
          'maxLat': 31.5,
          'minLon': 120.0,
          'maxLon': 120.5,
        },
      };
      expect(OfflineMapPackageManifest.validate(json), isNull);
    });

    test('validate rejects unknown format', () {
      final json = <String, dynamic>{
        'format': 'other',
        'version': 1,
        'mapSource': 'tianditu',
        'layerTypes': ['vec'],
        'bounds': {
          'minLat': 31.0,
          'maxLat': 31.5,
          'minLon': 120.0,
          'maxLon': 120.5,
        },
      };
      expect(OfflineMapPackageManifest.validate(json), isNotNull);
    });
  });

  group('MapTilePackageService round-trip', () {
    late Directory root;
    late MapTileCacheService cache;
    late MapTilePackageService packageService;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      root = await Directory.systemTemp.createTemp('agc_map_pkg_test');
      PathProviderPlatform.instance = _TestPathProvider(root.path);
      cache = MapTileCacheService();
      await cache.init();
      packageService = MapTilePackageService(cacheService: cache);
    });

    tearDown(() async {
      try {
        if (await root.exists()) {
          await root.delete(recursive: true);
        }
      } catch (_) {}
    });

    test('export and import region package', () async {
      const z = 12;
      const x = 3374;
      const y = 1670;
      final bounds = _boundsForTile(z, x, y);
      final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47]);
      final tilePath = cache.getOfflinePrefetchTilePath(
        'tianditu',
        'vec',
        z,
        x,
        y,
      );
      await File(tilePath).parent.create(recursive: true);
      await File(tilePath).writeAsBytes(png);

      final region = <String, dynamic>{
        'id': 'test-region',
        'createdAt': DateTime.now().toIso8601String(),
        'mapSource': 0,
        'mapLayerType': 1,
        'zoomMin': z,
        'zoomMax': z,
        'totalRequests': 1,
        'bounds': bounds,
        'points': [
          {'lat': bounds['minLat'], 'lon': bounds['minLon']},
          {'lat': bounds['maxLat'], 'lon': bounds['minLon']},
          {'lat': bounds['maxLat'], 'lon': bounds['maxLon']},
        ],
      };

      final zipPath = p.join(root.path, 'test.agcmap.zip');
      final exportResult = await packageService.exportRegion(
        regionRecord: region,
        outputPath: zipPath,
      );
      expect(exportResult.success, isTrue);
      expect(exportResult.tileCount, greaterThan(0));
      expect(File(zipPath).existsSync(), isTrue);

      await cache.deleteOfflineRegionTiles(
        layerTypes: const ['vec', 'vec_label'],
        source: 'tianditu',
        minLat: bounds['minLat']!,
        maxLat: bounds['maxLat']!,
        minLon: bounds['minLon']!,
        maxLon: bounds['maxLon']!,
        zoomMin: z,
        zoomMax: z,
      );
      expect(await File(tilePath).exists(), isFalse);

      final importResult = await packageService.importPackage(
        zipPath: zipPath,
        skipExisting: false,
      );
      expect(importResult.success, isTrue);
      expect(importResult.tilesImported, greaterThan(0));
      expect(await File(tilePath).exists(), isTrue);

      final manifest = await packageService.readManifestFromZip(zipPath);
      expect(manifest, isNotNull);
      expect(manifest!.mapSource, 'tianditu');
      expect(manifest.layerTypes, contains('vec'));
    });

    test('export region can use browsing cache only', () async {
      const z = 12;
      const x = 3374;
      const y = 1670;
      final bounds = _boundsForTile(z, x, y);
      final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x01]);
      await cache.saveTileToCache('tianditu', 'vec', z, x, y, png);

      final region = <String, dynamic>{
        'id': 'cache-region',
        'createdAt': DateTime.now().toIso8601String(),
        'mapSource': 0,
        'mapLayerType': 1,
        'zoomMin': z,
        'zoomMax': z,
        'bounds': bounds,
      };

      final zipPath = p.join(root.path, 'cache-only.agcmap.zip');
      final exportResult = await packageService.exportRegion(
        regionRecord: region,
        outputPath: zipPath,
        exportMode: MapTileRegionExportMode.volatileCache,
      );

      expect(exportResult.success, isTrue);
      expect(exportResult.tileCount, greaterThan(0));
      final archive = ZipDecoder().decodeBytes(File(zipPath).readAsBytesSync());
      expect(
        archive.files
            .any((f) => f.name == 'offline_prefetch/tianditu/vec/$z/$x/$y.png'),
        isTrue,
      );
    });

    test('combined export prefers prefetched tile over browsing cache',
        () async {
      const z = 12;
      const x = 3374;
      const y = 1670;
      final bounds = _boundsForTile(z, x, y);
      final cachePng = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x01]);
      final prefetchPng = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x02]);
      await cache.saveTileToCache('tianditu', 'vec', z, x, y, cachePng);
      await cache.saveTileToCache(
        'tianditu',
        'vec',
        z,
        x,
        y,
        prefetchPng,
        offlinePrefetch: true,
      );

      final region = <String, dynamic>{
        'id': 'combined-region',
        'createdAt': DateTime.now().toIso8601String(),
        'mapSource': 0,
        'mapLayerType': 1,
        'zoomMin': z,
        'zoomMax': z,
        'bounds': bounds,
      };

      final zipPath = p.join(root.path, 'combined.agcmap.zip');
      final exportResult = await packageService.exportRegion(
        regionRecord: region,
        outputPath: zipPath,
        exportMode: MapTileRegionExportMode.combined,
      );

      expect(exportResult.success, isTrue);
      final archive = ZipDecoder().decodeBytes(File(zipPath).readAsBytesSync());
      final tile = archive.files.singleWhere(
        (f) => f.name == 'offline_prefetch/tianditu/vec/$z/$x/$y.png',
      );
      expect(tile.content, prefetchPng);
    });

    test('buildRegionPackageBytes creates importable package bytes', () async {
      const z = 12;
      const x = 3374;
      const y = 1670;
      final bounds = _boundsForTile(z, x, y);
      final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x03]);
      await cache.saveTileToCache(
        'tianditu',
        'vec',
        z,
        x,
        y,
        png,
        offlinePrefetch: true,
      );

      final region = <String, dynamic>{
        'id': 'bytes-region',
        'createdAt': DateTime.now().toIso8601String(),
        'mapSource': 0,
        'mapLayerType': 1,
        'zoomMin': z,
        'zoomMax': z,
        'bounds': bounds,
      };

      final buildResult = await packageService.buildRegionPackageBytes(
        regionRecord: region,
        exportMode: MapTileRegionExportMode.offlinePrefetch,
      );

      expect(buildResult.success, isTrue);
      expect(buildResult.bytes, isNotNull);

      final archive = ZipDecoder().decodeBytes(buildResult.bytes!);
      expect(
        archive.files
            .any((f) => f.name == OfflineMapPackageManifest.manifestFileName),
        isTrue,
      );
      expect(
        archive.files
            .any((f) => f.name == 'offline_prefetch/tianditu/vec/$z/$x/$y.png'),
        isTrue,
      );
    });

    test('readManifestFromZip parses manifest.json', () async {
      final manifest = OfflineMapPackageManifest(
        mapSource: 'gaode',
        mapLayerType: 0,
        zoomMin: 10,
        zoomMax: 12,
        bounds: const {
          'minLat': 30.0,
          'maxLat': 31.0,
          'minLon': 120.0,
          'maxLon': 121.0,
        },
        points: const [
          {'lat': 30.0, 'lon': 120.0},
        ],
        layerTypes: const ['img'],
        tileCount: 0,
        totalBytes: 0,
        createdAt: DateTime.now().toIso8601String(),
      );
      final zipPath = p.join(root.path, 'manifest_only.zip');
      final bytes = utf8.encode(jsonEncode(manifest.toJson()));
      final encoder = ZipFileEncoder()..create(zipPath);
      encoder.addArchiveFile(
        ArchiveFile(
            OfflineMapPackageManifest.manifestFileName, bytes.length, bytes),
      );
      encoder.close();

      final read = await packageService.readManifestFromZip(zipPath);
      expect(read?.mapSource, 'gaode');
      expect(read?.zoomMin, 10);
    });
  });
}
