import 'dart:io';
import 'dart:convert';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'dem_download_service.dart';

/// 缓存的DEM区域信息
class CachedDemRegion {
  final String filePath;
  final DemBounds bounds;
  final int size; // 文件大小（字节）
  final DateTime downloadTime;
  DateTime? lastUsedTime; // 最后使用时间（可修改）

  CachedDemRegion({
    required this.filePath,
    required this.bounds,
    required this.size,
    required this.downloadTime,
    this.lastUsedTime,
  });

  factory CachedDemRegion.fromJson(Map<String, dynamic> json) {
    final sizeRaw = json['size'];
    final size =
        sizeRaw is int ? sizeRaw : (sizeRaw is num ? sizeRaw.toInt() : 0);
    return CachedDemRegion(
      filePath: json['filePath'] as String,
      bounds: DemBounds(
        minLat: (json['bounds'] as Map)['minLat'] as double,
        maxLat: (json['bounds'] as Map)['maxLat'] as double,
        minLon: (json['bounds'] as Map)['minLon'] as double,
        maxLon: (json['bounds'] as Map)['maxLon'] as double,
      ),
      size: size,
      downloadTime: DateTime.parse(json['downloadTime'] as String),
      lastUsedTime: json['lastUsedTime'] != null
          ? DateTime.parse(json['lastUsedTime'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'filePath': filePath,
      'bounds': {
        'minLat': bounds.minLat,
        'maxLat': bounds.maxLat,
        'minLon': bounds.minLon,
        'maxLon': bounds.maxLon,
      },
      'size': size,
      'downloadTime': downloadTime.toIso8601String(),
      'lastUsedTime': lastUsedTime?.toIso8601String(),
    };
  }
}

/// DEM缓存服务
/// 负责管理本地DEM数据缓存
class DemCacheService {
  static final DemCacheService _instance = DemCacheService._internal();
  factory DemCacheService() => _instance;
  DemCacheService._internal();

  Directory? _cacheDir;
  Directory? _regionsDir;
  File? _indexFile;
  bool _initialized = false;

  // 缓存配置
  static const int defaultMaxCacheSizeMB = 1000; // 默认最大缓存1GB
  static const int defaultExpireDays = 90; // 默认90天过期

  // 内存中的索引缓存
  Map<String, CachedDemRegion> _cachedRegions = {};

  /// 初始化缓存服务
  Future<void> init() async {
    if (_initialized) {
      return;
    }

    try {
      // 获取缓存目录
      final appCacheDir = await getTemporaryDirectory();
      _cacheDir = Directory(path.join(appCacheDir.path, 'dem_terrain'));
      _regionsDir = Directory(path.join(_cacheDir!.path, 'regions'));
      _indexFile = File(path.join(_cacheDir!.path, 'index.json'));

      // 创建缓存目录（如果不存在）
      if (!await _cacheDir!.exists()) {
        await _cacheDir!.create(recursive: true);
      }
      if (!await _regionsDir!.exists()) {
        await _regionsDir!.create(recursive: true);
      }

      // 加载索引文件
      await _loadIndex();

      _initialized = true;
      debugPrint('🗺️ [DEM缓存] 初始化成功: ${_cacheDir!.path}');
      debugPrint('   已缓存区域数: ${_cachedRegions.length}');
    } catch (e) {
      debugPrint('🗺️ [DEM缓存] 初始化失败: $e');
      _initialized = false;
    }
  }

  /// 加载索引文件
  Future<void> _loadIndex() async {
    if (_indexFile == null || !await _indexFile!.exists()) {
      _cachedRegions = {};
      return;
    }

    try {
      final content = await _indexFile!.readAsString();
      final json = jsonDecode(content) as Map<String, dynamic>;
      final regionsJson = json['regions'] as List<dynamic>?;

      if (regionsJson != null) {
        _cachedRegions = {};
        for (final regionJson in regionsJson) {
          final region = CachedDemRegion.fromJson(
            regionJson as Map<String, dynamic>,
          );
          // 验证文件是否存在
          final file = File(region.filePath);
          if (await file.exists()) {
            _cachedRegions[region.filePath] = region;
          }
        }
      }
    } catch (e) {
      debugPrint('🗺️ [DEM缓存] 加载索引失败: $e');
      _cachedRegions = {};
    }
  }

  /// 保存索引文件
  Future<void> _saveIndex() async {
    if (_indexFile == null) return;

    try {
      final regionsJson =
          _cachedRegions.values.map((region) => region.toJson()).toList();
      final json = {'regions': regionsJson};
      await _indexFile!.writeAsString(
        const JsonEncoder.withIndent('  ').convert(json),
      );
    } catch (e) {
      debugPrint('🗺️ [DEM缓存] 保存索引失败: $e');
    }
  }

  /// 检查是否已初始化
  bool get isInitialized => _initialized;

  /// 获取缓存目录
  Directory? get cacheDir => _cacheDir;

  /// 检查指定区域是否有缓存的DEM数据
  /// 返回匹配的DEM文件路径列表（可能包含多个分块）
  Future<List<String>> getCachedDemPaths(DemBounds bounds) async {
    if (!_initialized) {
      await init();
      if (!_initialized) return [];
    }

    final matchingPaths = <String>[];

    for (final region in _cachedRegions.values) {
      // 检查边界框是否重叠
      if (region.bounds.overlaps(bounds)) {
        final file = File(region.filePath);
        if (await file.exists()) {
          matchingPaths.add(region.filePath);
          // 更新最后使用时间
          region.lastUsedTime = DateTime.now();
        } else {
          // 文件不存在，从索引中移除
          _cachedRegions.remove(region.filePath);
        }
      }
    }

    if (matchingPaths.isNotEmpty) {
      await _saveIndex(); // 保存更新的使用时间
      debugPrint('🗺️ [DEM缓存] 找到 ${matchingPaths.length} 个匹配的DEM文件');
    }

    return matchingPaths;
  }

  /// 检查指定区域是否完全被缓存覆盖
  Future<bool> isRegionCached(DemBounds bounds) async {
    if (!_initialized) {
      await init();
      if (!_initialized) return false;
    }

    // 检查是否有缓存的区域完全覆盖请求的区域
    for (final region in _cachedRegions.values) {
      if (region.bounds.minLat <= bounds.minLat &&
          region.bounds.maxLat >= bounds.maxLat &&
          region.bounds.minLon <= bounds.minLon &&
          region.bounds.maxLon >= bounds.maxLon) {
        final file = File(region.filePath);
        if (await file.exists()) {
          return true;
        }
      }
    }

    return false;
  }

  /// 保存下载的DEM文件到缓存
  Future<void> saveDemFile(
    String filePath,
    DemBounds bounds,
  ) async {
    if (!_initialized) {
      await init();
      if (!_initialized) return;
    }

    try {
      final file = File(filePath);
      if (!await file.exists()) {
        throw Exception('文件不存在: $filePath');
      }

      final stat = await file.stat();
      final region = CachedDemRegion(
        filePath: filePath,
        bounds: bounds,
        size: stat.size,
        downloadTime: DateTime.now(),
        lastUsedTime: DateTime.now(),
      );

      _cachedRegions[filePath] = region;
      await _saveIndex();

      debugPrint('✅ [DEM缓存] 已保存DEM文件到缓存: $filePath');
      debugPrint('   边界: $bounds');
      debugPrint('   大小: ${(stat.size / 1024 / 1024).toStringAsFixed(2)} MB');
    } catch (e) {
      debugPrint('❌ [DEM缓存] 保存DEM文件失败: $e');
      rethrow;
    }
  }

  /// 列出所有已缓存的区域
  /// 若某条 size 为 0 但文件存在，则从文件读取实际大小并回写索引
  Future<List<CachedDemRegion>> listCachedRegions() async {
    if (!_initialized) {
      await init();
      if (!_initialized) return [];
    }

    final validRegions = <CachedDemRegion>[];
    bool indexDirty = false;
    for (final region in _cachedRegions.values) {
      final file = File(region.filePath);
      if (!await file.exists()) {
        _cachedRegions.remove(region.filePath);
        indexDirty = true;
        continue;
      }
      CachedDemRegion toAdd = region;
      if (region.size == 0) {
        try {
          final stat = await file.stat();
          toAdd = CachedDemRegion(
            filePath: region.filePath,
            bounds: region.bounds,
            size: stat.size,
            downloadTime: region.downloadTime,
            lastUsedTime: region.lastUsedTime,
          );
          _cachedRegions[region.filePath] = toAdd;
          indexDirty = true;
        } catch (_) {}
      }
      validRegions.add(toAdd);
    }

    if (indexDirty) await _saveIndex();
    return validRegions;
  }

  /// 删除指定的缓存区域
  Future<bool> deleteCachedRegion(String filePath) async {
    if (!_initialized) {
      await init();
      if (!_initialized) return false;
    }

    try {
      final file = File(filePath);
      if (await file.exists()) {
        await file.delete();
      }

      _cachedRegions.remove(filePath);
      await _saveIndex();

      debugPrint('✅ [DEM缓存] 已删除缓存区域: $filePath');
      return true;
    } catch (e) {
      debugPrint('❌ [DEM缓存] 删除缓存区域失败: $e');
      return false;
    }
  }

  /// 清理缓存
  /// [onlyUnused] 如果为true，只清理未使用的缓存（超过指定天数未使用）
  Future<void> clearCache({bool onlyUnused = false}) async {
    if (!_initialized) {
      await init();
      if (!_initialized) return;
    }

    try {
      int deletedCount = 0;
      int deletedSize = 0;
      final now = DateTime.now();

      final regionsToDelete = <String>[];

      for (final entry in _cachedRegions.entries) {
        final region = entry.value;
        final file = File(region.filePath);

        bool shouldDelete = false;
        if (onlyUnused) {
          // 只删除未使用的
          final lastUsed = region.lastUsedTime ?? region.downloadTime;
          final daysSinceUsed = now.difference(lastUsed).inDays;
          if (daysSinceUsed > defaultExpireDays) {
            shouldDelete = true;
          }
        } else {
          // 删除所有
          shouldDelete = true;
        }

        if (shouldDelete && await file.exists()) {
          try {
            final stat = await file.stat();
            await file.delete();
            deletedSize += stat.size;
            deletedCount++;
            regionsToDelete.add(entry.key);
          } catch (e) {
            debugPrint('🗺️ [DEM缓存] 删除文件失败: $e');
          }
        }
      }

      // 从索引中移除
      for (final key in regionsToDelete) {
        _cachedRegions.remove(key);
      }

      await _saveIndex();

      debugPrint(
          '🗺️ [DEM缓存] 清理完成: 删除 $deletedCount 个文件，释放 ${(deletedSize / 1024 / 1024).toStringAsFixed(2)}MB');
    } catch (e) {
      debugPrint('🗺️ [DEM缓存] 清理缓存失败: $e');
    }
  }

  /// 获取缓存总大小（字节）
  Future<int> getCacheSize() async {
    if (!_initialized) {
      await init();
      if (!_initialized) return 0;
    }

    int totalSize = 0;

    try {
      for (final region in _cachedRegions.values) {
        final file = File(region.filePath);
        if (await file.exists()) {
          try {
            final stat = await file.stat();
            totalSize += stat.size;
          } catch (e) {
            // 忽略无法访问的文件
          }
        }
      }
    } catch (e) {
      debugPrint('🗺️ [DEM缓存] 计算缓存大小失败: $e');
    }

    return totalSize;
  }

  /// 获取缓存文件数量
  Future<int> getCacheFileCount() async {
    if (!_initialized) {
      await init();
      if (!_initialized) return 0;
    }

    int count = 0;
    for (final region in _cachedRegions.values) {
      final file = File(region.filePath);
      if (await file.exists()) {
        count++;
      }
    }

    return count;
  }

  /// 清理所有缓存
  Future<void> clearAllCache() async {
    if (!_initialized) {
      await init();
      if (!_initialized) return;
    }

    try {
      // 删除所有缓存文件
      for (final region in _cachedRegions.values) {
        final file = File(region.filePath);
        if (await file.exists()) {
          try {
            await file.delete();
          } catch (e) {
            debugPrint('🗺️ [DEM缓存] 删除文件失败: $e');
          }
        }
      }

      _cachedRegions.clear();
      await _saveIndex();

      debugPrint('🗺️ [DEM缓存] 已清理所有缓存');
    } catch (e) {
      debugPrint('🗺️ [DEM缓存] 清理所有缓存失败: $e');
    }
  }

  /// 检查并清理过期缓存（如果超过大小限制）
  Future<void> checkAndCleanCache() async {
    if (!_initialized) {
      await init();
      if (!_initialized) return;
    }

    try {
      final cacheSize = await getCacheSize();
      const maxSizeBytes = defaultMaxCacheSizeMB * 1024 * 1024;

      if (cacheSize > maxSizeBytes) {
        debugPrint(
            '🗺️ [DEM缓存] 缓存大小超过限制 (${(cacheSize / 1024 / 1024).toStringAsFixed(2)}MB)，开始清理...');

        // 先清理过期缓存
        await clearCache(onlyUnused: true);

        // 如果仍然超过限制，清理最旧的缓存
        final newSize = await getCacheSize();
        if (newSize > maxSizeBytes) {
          await _cleanOldestCache(maxSizeBytes);
        }
      }
    } catch (e) {
      debugPrint('🗺️ [DEM缓存] 检查缓存大小失败: $e');
    }
  }

  /// 清理最旧的缓存（LRU策略）
  Future<void> _cleanOldestCache(int targetSize) async {
    try {
      // 按最后使用时间排序
      final sortedRegions = _cachedRegions.values.toList()
        ..sort((a, b) {
          final aTime = a.lastUsedTime ?? a.downloadTime;
          final bTime = b.lastUsedTime ?? b.downloadTime;
          return aTime.compareTo(bTime);
        });

      int currentSize = await getCacheSize();
      for (final region in sortedRegions) {
        if (currentSize <= targetSize) break;

        final file = File(region.filePath);
        if (await file.exists()) {
          try {
            final stat = await file.stat();
            await file.delete();
            _cachedRegions.remove(region.filePath);
            currentSize -= stat.size;
          } catch (e) {
            debugPrint('🗺️ [DEM缓存] 删除文件失败: $e');
          }
        }
      }

      await _saveIndex();
      debugPrint(
          '🗺️ [DEM缓存] 清理完成，当前大小: ${(currentSize / 1024 / 1024).toStringAsFixed(2)}MB');
    } catch (e) {
      debugPrint('🗺️ [DEM缓存] 清理最旧缓存失败: $e');
    }
  }
}
