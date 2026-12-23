import 'dart:io';
import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:flutter/foundation.dart';
import '../utils/map_tile_interaction_policy.dart';
import '../utils/map_tile_memory_cache.dart';
import '../utils/map_tile_payload_limits.dart';

/// 地图瓦片缓存服务
/// 负责管理地图瓦片的本地缓存，包括存储、检索、清理等功能
class MapTileCacheService {
  static final MapTileCacheService _instance = MapTileCacheService._internal();
  factory MapTileCacheService() => _instance;

  Directory? _cacheDir;
  bool _initialized = false;
  Future<void>? _initFuture;
  bool _migratedOldCache = false;

  // 缓存配置
  static const int defaultMaxCacheSizeMB = 500; // 默认最大缓存500MB
  static const int defaultExpireDays = 30; // 默认30天过期
  static const int maxConcurrentDownloads = 8; // 最大并发下载数

  /// 离线地图「预下载」专用子目录：不参与 LRU 容量清理与按天过期删除，避免大包被浏览缓存挤掉。
  static const String offlinePrefetchDirName = 'offline_prefetch';

  // 内存缓存（使用LinkedHashMap实现真正的LRU）
  final MapTileMemoryCache _memoryCache = MapTileMemoryCache(
    maxEntries: memoryCacheLimit,
    maxBytes: memoryCacheMaxBytes,
  );

  /// 内存 LRU 瓦片数上限；由 [AppPerformanceHints.syncFromPreferences] 同步。
  static int memoryCacheLimit = 140;
  static int memoryCacheMaxBytes = 48 * 1024 * 1024;

  // 正在下载的瓦片（避免重复下载）
  final Map<String, Future<Uint8List?>> _downloadingTiles = {};

  // 延迟批量检查缓存大小的机制
  Timer? _cacheCheckTimer;
  int _savedTileCount = 0;
  static const int _tilesBeforeCheck = 50; // 每保存50个瓦片才检查一次
  bool _isCleaning = false; // 防止并发清理

  static const int _maxConcurrentDiskReads = 3;
  static int _activeDiskReads = 0;
  static final Queue<Completer<void>> _diskReadQueue = Queue();

  final List<_PendingTileWrite> _pendingTileWrites = [];

  MapTileCacheService._internal() {
    MapTileInteractionPolicy.addGestureEndedListener(_onMapGestureEnded);
  }

  void _onMapGestureEnded() {
    unawaited(flushDeferredTileWrites());
  }

  static Future<T> _withDiskReadSlot<T>(Future<T> Function() action) async {
    await _acquireDiskReadSlot();
    try {
      return await action();
    } finally {
      _releaseDiskReadSlot();
    }
  }

  static Future<void> _acquireDiskReadSlot() async {
    if (_activeDiskReads < _maxConcurrentDiskReads) {
      _activeDiskReads++;
      return;
    }
    final completer = Completer<void>();
    _diskReadQueue.add(completer);
    await completer.future;
  }

  static void _releaseDiskReadSlot() {
    _activeDiskReads--;
    if (_diskReadQueue.isEmpty) return;
    _activeDiskReads++;
    _diskReadQueue.removeFirst().complete();
  }

  /// 手势结束后批量落盘，避免拖动中与读盘争抢磁盘。
  Future<void> flushDeferredTileWrites() async {
    if (_pendingTileWrites.isEmpty) return;
    final batch = List<_PendingTileWrite>.from(_pendingTileWrites);
    _pendingTileWrites.clear();
    for (final pending in batch) {
      await _writeTileToDisk(
        pending.source,
        pending.layerType,
        pending.z,
        pending.x,
        pending.y,
        pending.data,
        offlinePrefetch: pending.offlinePrefetch,
        skipMemoryCache: true,
      );
    }
  }

  /// 初始化缓存服务
  Future<void> init() async {
    if (_initialized) {
      // 已初始化，不重复打印日志
      return;
    }
    final existing = _initFuture;
    if (existing != null) {
      await existing;
      return;
    }

    final future = _doInit();
    _initFuture = future;
    await future;
  }

  Future<void> _doInit() async {
    try {
      // 使用持久目录保存离线瓦片，避免系统清理临时目录导致“离线包丢失”
      final supportDir = await getApplicationSupportDirectory();
      final newCacheDir = Directory(path.join(supportDir.path, 'map_tiles'));

      // 旧版本使用临时目录，尝试一次性迁移
      final tempDir = await getTemporaryDirectory();
      final oldCacheDir = Directory(path.join(tempDir.path, 'map_tiles'));

      await _ensureDirectoryExists(newCacheDir);
      await _migrateOldCacheIfNeeded(
          oldCacheDir: oldCacheDir, newCacheDir: newCacheDir);

      _cacheDir = newCacheDir;

      _initialized = true;
      // 只在第一次初始化时打印日志
      debugPrint('🗺️ [地图缓存] 初始化成功: ${_cacheDir!.path}');
    } catch (e) {
      debugPrint('🗺️ [地图缓存] 初始化失败: $e');
      _initialized = false;
    } finally {
      _initFuture = null;
    }
  }

  Future<void> _ensureDirectoryExists(Directory dir) async {
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
  }

  Future<bool> _isDirectoryEmpty(Directory dir) async {
    try {
      if (!await dir.exists()) return true;
      // 只取第一个元素，避免大目录遍历
      final first =
          await dir.list(recursive: true, followLinks: false).take(1).toList();
      return first.isEmpty;
    } catch (_) {
      // 无法访问时按“非空”处理，避免误迁移
      return false;
    }
  }

  Future<void> _migrateOldCacheIfNeeded({
    required Directory oldCacheDir,
    required Directory newCacheDir,
  }) async {
    if (_migratedOldCache) return;
    _migratedOldCache = true;

    try {
      if (!await oldCacheDir.exists()) return;
      final newEmpty = await _isDirectoryEmpty(newCacheDir);
      if (!newEmpty) return;

      debugPrint(
          '🗺️ [地图缓存] 发现旧缓存目录，开始迁移: ${oldCacheDir.path} -> ${newCacheDir.path}');
      await _copyDirectory(oldCacheDir, newCacheDir);

      // 尝试删除旧目录（失败不影响使用）
      try {
        await oldCacheDir.delete(recursive: true);
      } catch (_) {}

      debugPrint('🗺️ [地图缓存] 旧缓存迁移完成');
    } catch (e) {
      debugPrint('🗺️ [地图缓存] 旧缓存迁移失败: $e');
    }
  }

  Future<void> _copyDirectory(Directory source, Directory destination) async {
    await _ensureDirectoryExists(destination);
    await for (final entity
        in source.list(recursive: false, followLinks: false)) {
      if (entity is Directory) {
        final newDir =
            Directory(path.join(destination.path, path.basename(entity.path)));
        await _copyDirectory(entity, newDir);
      } else if (entity is File) {
        final newFile =
            File(path.join(destination.path, path.basename(entity.path)));
        try {
          await newFile.parent.create(recursive: true);
          await entity.copy(newFile.path);
        } catch (e) {
          // 单个文件失败不阻塞整体
          debugPrint(
              '🗺️ [地图缓存] 迁移文件失败: ${entity.path} -> ${newFile.path}: $e');
        }
      }
    }
  }

  /// 获取缓存目录
  Directory? get cacheDir => _cacheDir;

  /// 检查是否已初始化
  bool get isInitialized => _initialized;

  /// 获取瓦片文件路径
  /// [offlinePrefetch] 为 true 时写入/读取离线预下载目录，与浏览缓存隔离。
  String _getTilePath(
    String source,
    String layerType,
    int z,
    int x,
    int y, {
    bool offlinePrefetch = false,
  }) {
    final base = offlinePrefetch
        ? path.join(_cacheDir!.path, offlinePrefetchDirName)
        : _cacheDir!.path;
    return path.join(
      base,
      source,
      layerType,
      z.toString(),
      x.toString(),
      '$y.png',
    );
  }

  /// 是否属于「浏览缓存」瓦片路径（用于 LRU / 过期清理）
  bool _isVolatileTilePath(String absolutePath) {
    if (_cacheDir == null) return true;
    final rel = path.relative(absolutePath, from: _cacheDir!.path);
    return !rel.startsWith('$offlinePrefetchDirName${path.separator}');
  }

  /// 快速检查瓦片是否存在（不读取文件内容）
  Future<bool> hasCachedTile(
    String source,
    String layerType,
    int z,
    int x,
    int y,
  ) async {
    if (!_initialized) {
      await init();
      if (!_initialized) return false;
    }

    try {
      final offlinePath =
          _getTilePath(source, layerType, z, x, y, offlinePrefetch: true);
      if (await File(offlinePath).exists()) return true;
      final volatilePath = _getTilePath(source, layerType, z, x, y);
      return await File(volatilePath).exists();
    } catch (_) {
      return false;
    }
  }

  /// 获取瓦片缓存键（用于内存缓存）
  String _getTileKey(String source, String layerType, int z, int x, int y) {
    return '$source/$layerType/$z/$x/$y';
  }

  Uint8List? getCachedTileFromMemory(
    String source,
    String layerType,
    int z,
    int x,
    int y,
  ) {
    final key = _getTileKey(source, layerType, z, x, y);
    return _memoryCache.get(key);
  }

  /// 获取缓存的瓦片
  /// 返回null表示缓存不存在或已过期
  /// [memoryOnly] 为 true 时仅查内存（地图拖动期间避免读盘洪峰）。
  Future<Uint8List?> getCachedTile(
    String source,
    String layerType,
    int z,
    int x,
    int y, {
    bool memoryOnly = false,
  }) async {
    if (!_initialized) {
      await init();
      if (!_initialized) return null;
    }

    final key = _getTileKey(source, layerType, z, x, y);
    final memoryData = _memoryCache.get(key);
    if (memoryData != null) {
      return memoryData;
    }
    if (memoryOnly) return null;

    return _withDiskReadSlot(() async {
      Future<Uint8List?> readFromDisk(String tilePath,
          {required bool allowExpire}) async {
        final file = File(tilePath);
        try {
          final stat = await file.stat();
          if (allowExpire) {
            final age = DateTime.now().difference(stat.modified);
            if (age.inDays > defaultExpireDays) {
              file.delete().ignore();
              return null;
            }
          }
          if (!MapTilePayloadLimits.isValidByteLength(stat.size)) {
            file.delete().ignore();
            return null;
          }
          final data = await file.readAsBytes();
          _addToMemoryCache(key, data);
          return data;
        } catch (e) {
          final code = e is FileSystemException ? e.osError?.errorCode : null;
          if (code != 2 && code != 3) {
            debugPrint('🗺️ [地图缓存] 读取缓存失败: $e');
          }
          return null;
        }
      }

      final offlinePath =
          _getTilePath(source, layerType, z, x, y, offlinePrefetch: true);
      final fromOffline = await readFromDisk(offlinePath, allowExpire: false);
      if (fromOffline != null) return fromOffline;

      final volatilePath = _getTilePath(source, layerType, z, x, y);
      return readFromDisk(volatilePath, allowExpire: true);
    });
  }

  /// 带“父瓦片降级兜底”的缓存查询：
  /// 精确层级命中则返回 [CachedTileLookup.isExact] = true；
  /// 否则向上回溯父瓦片（z-1, z-2 …，最多 [maxParentLevels] 级），命中则返回父瓦片字节
  /// 及其在父瓦片中的子区域信息，供调用方裁剪放大显示，避免离线时出现白块。
  Future<CachedTileLookup?> getCachedTileWithFallback(
    String source,
    String layerType,
    int z,
    int x,
    int y, {
    int maxParentLevels = 4,
    bool memoryOnly = false,
  }) async {
    final exact = await getCachedTile(
      source,
      layerType,
      z,
      x,
      y,
      memoryOnly: memoryOnly,
    );
    if (exact != null) {
      return CachedTileLookup(bytes: exact, isExact: true);
    }

    for (int delta = 1; delta <= maxParentLevels; delta++) {
      final pz = z - delta;
      if (pz < 0) break;
      final px = x >> delta;
      final py = y >> delta;
      final bytes = await getCachedTile(
        source,
        layerType,
        pz,
        px,
        py,
        memoryOnly: memoryOnly,
      );
      if (bytes != null) {
        final factor = 1 << delta;
        final subX = x - (px << delta);
        final subY = y - (py << delta);
        return CachedTileLookup(
          bytes: bytes,
          isExact: false,
          zoomDelta: delta,
          factor: factor,
          subX: subX,
          subY: subY,
        );
      }
    }
    return null;
  }

  /// 保存瓦片到缓存
  /// [offlinePrefetch] 为 true 时写入预下载目录，不参与容量 LRU 与按天过期。
  Future<void> saveTileToCache(
    String source,
    String layerType,
    int z,
    int x,
    int y,
    Uint8List data, {
    bool offlinePrefetch = false,
  }) async {
    if (!MapTilePayloadLimits.isValidByteLength(data.length)) {
      return;
    }
    if (!_initialized) {
      await init();
      if (!_initialized) return;
    }

    final key = _getTileKey(source, layerType, z, x, y);
    if (!offlinePrefetch) {
      _addToMemoryCache(key, data);
    }

    if (MapTileInteractionPolicy.deferDiskTileIo && !offlinePrefetch) {
      _pendingTileWrites.add(
        _PendingTileWrite(
          source: source,
          layerType: layerType,
          z: z,
          x: x,
          y: y,
          data: data,
          offlinePrefetch: offlinePrefetch,
        ),
      );
      return;
    }

    await _writeTileToDisk(
      source,
      layerType,
      z,
      x,
      y,
      data,
      offlinePrefetch: offlinePrefetch,
      skipMemoryCache: true,
    );
  }

  Future<void> _writeTileToDisk(
    String source,
    String layerType,
    int z,
    int x,
    int y,
    Uint8List data, {
    required bool offlinePrefetch,
    required bool skipMemoryCache,
  }) async {
    try {
      final tilePath = _getTilePath(source, layerType, z, x, y,
          offlinePrefetch: offlinePrefetch);
      final file = File(tilePath);
      await file.parent.create(recursive: true);
      await file.writeAsBytes(data, flush: false);

      if (!skipMemoryCache && !offlinePrefetch) {
        final key = _getTileKey(source, layerType, z, x, y);
        _addToMemoryCache(key, data);
      }

      if (!offlinePrefetch) {
        _savedTileCount++;
        if (_savedTileCount >= _tilesBeforeCheck) {
          _savedTileCount = 0;
          Future.microtask(() => _scheduleCacheCheck());
        }
      }
    } catch (e) {
      debugPrint('🗺️ [地图缓存] 保存缓存失败: $e');
    }
  }

  /// 安排缓存检查（延迟执行，不阻塞）
  void _scheduleCacheCheck() {
    // 取消之前的定时器
    _cacheCheckTimer?.cancel();

    // 设置新的定时器，延迟执行检查
    _cacheCheckTimer = Timer(const Duration(seconds: 2), () {
      // 异步执行，不等待完成
      _checkAndCleanCache().catchError((e) {
        debugPrint('🗺️ [地图缓存] 后台清理失败: $e');
      });
    });
  }

  /// 添加到内存缓存（实现真正的LRU）
  void _addToMemoryCache(String key, Uint8List data) {
    // 如果已存在，先移除（使其成为最新的）
    _memoryCache.put(key, data);
    // 如果内存缓存已满，移除最旧的（第一个）
    // 添加到末尾（最新的）
  }

  /// 检查并清理缓存（异步执行，不阻塞）
  Future<void> _checkAndCleanCache() async {
    // 防止并发清理
    if (_isCleaning) {
      return;
    }

    try {
      _isCleaning = true;
      // 仅统计「浏览缓存」体积；离线预下载不计入 500MB 上限
      final cacheSize = await getVolatileCacheSize();
      const maxSizeBytes = defaultMaxCacheSizeMB * 1024 * 1024;

      if (cacheSize > maxSizeBytes) {
        debugPrint(
            '🗺️ [地图缓存] 浏览缓存超过限制 (${(cacheSize / 1024 / 1024).toStringAsFixed(2)}MB)，开始清理...');
        await cleanExpiredCache();

        // 如果清理过期缓存后仍然超过限制，清理最旧的缓存
        final newSize = await getVolatileCacheSize();
        if (newSize > maxSizeBytes) {
          await _cleanOldestCache(maxSizeBytes);
        }
      }
    } catch (e) {
      debugPrint('🗺️ [地图缓存] 检查缓存大小失败: $e');
    } finally {
      _isCleaning = false;
    }
  }

  /// 清理最旧的缓存（LRU策略）
  Future<void> _cleanOldestCache(int targetSize) async {
    if (_cacheDir == null || !await _cacheDir!.exists()) return;

    try {
      // 收集所有缓存文件及其修改时间
      final allFiles = <File>[];
      await for (final entity in _cacheDir!.list(recursive: true)) {
        if (entity is File &&
            entity.path.endsWith('.png') &&
            _isVolatileTilePath(entity.path)) {
          allFiles.add(entity);
        }
      }

      // 按修改时间排序（最旧的在前）
      // 先获取所有文件的修改时间
      final fileStats = <MapEntry<File, DateTime>>[];
      for (final file in allFiles) {
        try {
          final stat = await file.stat();
          fileStats.add(MapEntry(file, stat.modified));
        } catch (e) {
          // 忽略无法访问的文件
        }
      }

      // 按修改时间排序
      fileStats.sort((a, b) => a.value.compareTo(b.value));
      final files = fileStats.map((e) => e.key).toList();

      // 删除最旧的文件，直到浏览缓存体积降到目标值以下
      int currentSize = await getVolatileCacheSize();
      for (final file in files) {
        if (currentSize <= targetSize) break;

        try {
          final stat = await file.stat();
          await file.delete();
          currentSize -= stat.size;
        } catch (e) {
          debugPrint('🗺️ [地图缓存] 删除文件失败: $e');
        }
      }

      debugPrint(
          '🗺️ [地图缓存] 清理完成，当前大小: ${(currentSize / 1024 / 1024).toStringAsFixed(2)}MB');
    } catch (e) {
      debugPrint('🗺️ [地图缓存] 清理最旧缓存失败: $e');
    }
  }

  /// 清理过期缓存
  Future<void> cleanExpiredCache() async {
    if (_cacheDir == null || !await _cacheDir!.exists()) return;

    int deletedCount = 0;
    int deletedSize = 0;

    try {
      await for (final entity in _cacheDir!.list(recursive: true)) {
        if (entity is File &&
            entity.path.endsWith('.png') &&
            _isVolatileTilePath(entity.path)) {
          try {
            final stat = await entity.stat();
            final age = DateTime.now().difference(stat.modified);

            if (age.inDays > defaultExpireDays) {
              deletedSize += stat.size;
              await entity.delete();
              deletedCount++;
            }
          } catch (e) {
            debugPrint('🗺️ [地图缓存] 检查文件失败: $e');
          }
        }
      }

      debugPrint(
          '🗺️ [地图缓存] 清理过期缓存: 删除 $deletedCount 个文件，释放 ${(deletedSize / 1024 / 1024).toStringAsFixed(2)}MB');
    } catch (e) {
      debugPrint('🗺️ [地图缓存] 清理过期缓存失败: $e');
    }
  }

  /// 获取缓存大小（字节，含离线预下载）
  Future<int> getCacheSize() async {
    if (_cacheDir == null || !await _cacheDir!.exists()) return 0;

    int totalSize = 0;

    try {
      await for (final entity in _cacheDir!.list(recursive: true)) {
        if (entity is File) {
          try {
            final stat = await entity.stat();
            totalSize += stat.size;
          } catch (e) {
            // 忽略无法访问的文件
          }
        }
      }
    } catch (e) {
      debugPrint('🗺️ [地图缓存] 计算缓存大小失败: $e');
    }

    return totalSize;
  }

  /// 浏览缓存体积（不含 [offlinePrefetchDirName]），用于 500MB 限制与 LRU
  Future<int> getVolatileCacheSize() async {
    if (_cacheDir == null || !await _cacheDir!.exists()) return 0;

    int totalSize = 0;

    try {
      await for (final entity in _cacheDir!.list(recursive: true)) {
        if (entity is File && _isVolatileTilePath(entity.path)) {
          try {
            final stat = await entity.stat();
            totalSize += stat.size;
          } catch (_) {}
        }
      }
    } catch (e) {
      debugPrint('🗺️ [地图缓存] 计算浏览缓存大小失败: $e');
    }

    return totalSize;
  }

  /// 获取缓存文件数量
  Future<int> getCacheFileCount() async {
    if (_cacheDir == null || !await _cacheDir!.exists()) return 0;

    int count = 0;

    try {
      await for (final entity in _cacheDir!.list(recursive: true)) {
        if (entity is File && entity.path.endsWith('.png')) {
          count++;
        }
      }
    } catch (e) {
      debugPrint('🗺️ [地图缓存] 计算缓存文件数量失败: $e');
    }

    return count;
  }

  /// 仅清空内存 LRU（保留磁盘缓存）；低内存回调时使用。
  void clearMemoryCacheOnly() {
    _memoryCache.clear();
  }

  /// 切换低性能档位后裁剪内存 LRU 至 [limit]。
  void trimMemoryCacheToLimit(int limit, {int? maxBytes}) {
    memoryCacheLimit = limit;
    if (maxBytes != null) memoryCacheMaxBytes = maxBytes;
    _memoryCache.trimToLimits(
      maxEntries: memoryCacheLimit,
      maxBytes: memoryCacheMaxBytes,
    );
  }

  /// 清理所有缓存
  Future<void> clearAllCache() async {
    if (_cacheDir == null || !await _cacheDir!.exists()) return;

    try {
      // 清空内存缓存
      _memoryCache.clear();
      _downloadingTiles.clear();

      // 删除所有缓存文件
      await for (final entity in _cacheDir!.list(recursive: true)) {
        if (entity is File || entity is Directory) {
          try {
            await entity.delete(recursive: true);
          } catch (e) {
            debugPrint('🗺️ [地图缓存] 删除失败: $e');
          }
        }
      }

      debugPrint('🗺️ [地图缓存] 已清理所有缓存');
    } catch (e) {
      debugPrint('🗺️ [地图缓存] 清理所有缓存失败: $e');
    }
  }

  /// 注册正在下载的瓦片（避免重复下载）
  void registerDownloading(String key, Future<Uint8List?> future) {
    _downloadingTiles[key] = future;
    future.whenComplete(() {
      _downloadingTiles.remove(key);
    });
  }

  /// 检查瓦片是否正在下载
  Future<Uint8List?>? getDownloadingTile(String key) {
    return _downloadingTiles[key];
  }

  /// 离线预下载瓦片绝对路径。
  String getOfflinePrefetchTilePath(
    String source,
    String layerType,
    int z,
    int x,
    int y,
  ) {
    return _getTilePath(source, layerType, z, x, y, offlinePrefetch: true);
  }

  /// Web 墨卡托瓦片范围，返回 [xMin, xMax, yMin, yMax]。
  List<int> tileRangeForBounds(
    double minLat,
    double maxLat,
    double minLon,
    double maxLon,
    int z,
  ) {
    return _tileRangeForBounds(minLat, maxLat, minLon, maxLon, z);
  }

  /// 枚举区域内已存在的离线预下载瓦片文件。
  Future<List<OfflineRegionTileEntry>> listOfflineRegionTileFiles({
    required List<String> layerTypes,
    required String source,
    required double minLat,
    required double maxLat,
    required double minLon,
    required double maxLon,
    required int zoomMin,
    required int zoomMax,
    MapTileRegionExportMode exportMode =
        MapTileRegionExportMode.offlinePrefetch,
  }) async {
    if (!_initialized) {
      await init();
      if (!_initialized) return const [];
    }

    final entries = <OfflineRegionTileEntry>[];
    final added = <String>{};
    final zStart = math.min(zoomMin, zoomMax);
    final zEnd = math.max(zoomMin, zoomMax);
    for (final layerType in layerTypes) {
      for (int z = zStart; z <= zEnd; z++) {
        final range = _tileRangeForBounds(minLat, maxLat, minLon, maxLon, z);
        for (int x = range[0]; x <= range[1]; x++) {
          for (int y = range[2]; y <= range[3]; y++) {
            final rel = path.join(
              offlinePrefetchDirName,
              source,
              layerType,
              z.toString(),
              x.toString(),
              '$y.png',
            );
            try {
              if (exportMode.includesOfflinePrefetch) {
                final tilePath = _getTilePath(
                  source,
                  layerType,
                  z,
                  x,
                  y,
                  offlinePrefetch: true,
                );
                final file = File(tilePath);
                if (await file.exists() && added.add(rel)) {
                  entries.add(
                    OfflineRegionTileEntry(file: file, zipEntryPath: rel),
                  );
                  if (!exportMode.includesVolatileCache) continue;
                }
              }

              if (!exportMode.includesVolatileCache || added.contains(rel)) {
                continue;
              }

              final volatilePath = _getTilePath(source, layerType, z, x, y);
              final volatileFile = File(volatilePath);
              if (!await volatileFile.exists()) continue;
              final stat = await volatileFile.stat();
              final age = DateTime.now().difference(stat.modified);
              if (age.inDays > defaultExpireDays) {
                volatileFile.delete().ignore();
                continue;
              }
              if (added.add(rel)) {
                entries.add(
                  OfflineRegionTileEntry(file: volatileFile, zipEntryPath: rel),
                );
              }
            } catch (_) {}
          }
        }
      }
    }
    return entries;
  }

  /// 统计某离线预下载区域（按 source/layerType + 经纬度范围 + 缩放范围）占用的字节数。
  Future<int> getOfflineRegionSize({
    required List<String> layerTypes,
    required String source,
    required double minLat,
    required double maxLat,
    required double minLon,
    required double maxLon,
    required int zoomMin,
    required int zoomMax,
  }) async {
    return _regionTilesAction(
      action: _RegionAction.size,
      layerTypes: layerTypes,
      source: source,
      minLat: minLat,
      maxLat: maxLat,
      minLon: minLon,
      maxLon: maxLon,
      zoomMin: zoomMin,
      zoomMax: zoomMax,
    );
  }

  /// 删除某离线预下载区域对应的瓦片文件，返回释放的字节数（近似）。
  Future<int> deleteOfflineRegionTiles({
    required List<String> layerTypes,
    required String source,
    required double minLat,
    required double maxLat,
    required double minLon,
    required double maxLon,
    required int zoomMin,
    required int zoomMax,
  }) async {
    return _regionTilesAction(
      action: _RegionAction.delete,
      layerTypes: layerTypes,
      source: source,
      minLat: minLat,
      maxLat: maxLat,
      minLon: minLon,
      maxLon: maxLon,
      zoomMin: zoomMin,
      zoomMax: zoomMax,
    );
  }

  Future<int> _regionTilesAction({
    required _RegionAction action,
    required List<String> layerTypes,
    required String source,
    required double minLat,
    required double maxLat,
    required double minLon,
    required double maxLon,
    required int zoomMin,
    required int zoomMax,
  }) async {
    if (!_initialized) {
      await init();
      if (!_initialized) return 0;
    }
    int bytes = 0;
    final zStart = math.min(zoomMin, zoomMax);
    final zEnd = math.max(zoomMin, zoomMax);
    for (final layerType in layerTypes) {
      for (int z = zStart; z <= zEnd; z++) {
        final range = _tileRangeForBounds(minLat, maxLat, minLon, maxLon, z);
        for (int x = range[0]; x <= range[1]; x++) {
          for (int y = range[2]; y <= range[3]; y++) {
            final p =
                _getTilePath(source, layerType, z, x, y, offlinePrefetch: true);
            final file = File(p);
            try {
              if (!await file.exists()) continue;
              final stat = await file.stat();
              bytes += stat.size;
              if (action == _RegionAction.delete) {
                await file.delete();
                _memoryCache.remove(_getTileKey(source, layerType, z, x, y));
              }
            } catch (_) {}
          }
        }
      }
    }
    return bytes;
  }

  // Web 墨卡托瓦片范围（与预下载服务保持一致），返回 [xMin,xMax,yMin,yMax]。
  List<int> _tileRangeForBounds(
      double minLat, double maxLat, double minLon, double maxLon, int z) {
    const maxLatMerc = 85.05112878;
    double clampLat(double v) => v.clamp(-maxLatMerc, maxLatMerc);
    double clampLon(double v) => v.clamp(-180.0, 180.0);
    final n = 1 << z;
    int lonToX(double lon) => ((clampLon(lon) + 180.0) / 360.0 * n).floor();
    int latToY(double lat) {
      final latRad = clampLat(lat) * math.pi / 180.0;
      final a = math.log(math.tan(latRad) + 1 / math.cos(latRad));
      return ((1 - a / math.pi) / 2 * n).floor();
    }

    int xMin = lonToX(minLon).clamp(0, n - 1);
    int xMax = lonToX(maxLon).clamp(0, n - 1);
    int yMin = latToY(maxLat).clamp(0, n - 1);
    int yMax = latToY(minLat).clamp(0, n - 1);
    if (xMin > xMax) {
      final t = xMin;
      xMin = xMax;
      xMax = t;
    }
    if (yMin > yMax) {
      final t = yMin;
      yMin = yMax;
      yMax = t;
    }
    return [xMin, xMax, yMin, yMax];
  }
}

enum _RegionAction { size, delete }

enum MapTileRegionExportMode {
  offlinePrefetch,
  volatileCache,
  combined,
}

extension MapTileRegionExportModeX on MapTileRegionExportMode {
  bool get includesOfflinePrefetch =>
      this == MapTileRegionExportMode.offlinePrefetch ||
      this == MapTileRegionExportMode.combined;

  bool get includesVolatileCache =>
      this == MapTileRegionExportMode.volatileCache ||
      this == MapTileRegionExportMode.combined;
}

/// 离线区域瓦片文件及其在地图包 ZIP 内的相对路径。
class OfflineRegionTileEntry {
  final File file;
  final String zipEntryPath;

  const OfflineRegionTileEntry({
    required this.file,
    required this.zipEntryPath,
  });
}

/// 父瓦片降级兜底查询结果。
class CachedTileLookup {
  final Uint8List bytes;

  /// 是否为精确层级瓦片。为 false 时 [bytes] 是父瓦片，需按下列字段裁剪放大。
  final bool isExact;

  /// 请求层级与父瓦片层级的差（>=1，仅 !isExact 有效）。
  final int zoomDelta;

  /// 缩放倍率 = 2^zoomDelta（仅 !isExact 有效）。
  final int factor;

  /// 目标子瓦片在父瓦片内的列/行索引（0..factor-1，仅 !isExact 有效）。
  final int subX;
  final int subY;

  const CachedTileLookup({
    required this.bytes,
    required this.isExact,
    this.zoomDelta = 0,
    this.factor = 1,
    this.subX = 0,
    this.subY = 0,
  });
}

class _PendingTileWrite {
  const _PendingTileWrite({
    required this.source,
    required this.layerType,
    required this.z,
    required this.x,
    required this.y,
    required this.data,
    required this.offlinePrefetch,
  });

  final String source;
  final String layerType;
  final int z;
  final int x;
  final int y;
  final Uint8List data;
  final bool offlinePrefetch;
}
