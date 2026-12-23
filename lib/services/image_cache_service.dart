import 'dart:io';
import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:crypto/crypto.dart';

// hex编码辅助函数
String _bytesToHex(List<int> bytes) {
  return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

/// 通用图片缓存服务
/// 负责管理网络图片的本地缓存，包括存储、检索、清理等功能
/// 支持内存缓存（LRU）和磁盘缓存双重机制
class ImageCacheService {
  static final ImageCacheService _instance = ImageCacheService._internal();
  factory ImageCacheService() => _instance;
  ImageCacheService._internal();

  Directory? _cacheDir;
  bool _initialized = false;

  // 缓存配置
  static const int defaultMaxCacheSizeMB = 100; // 默认最大缓存100MB
  static const int defaultExpireDays = 30; // 默认30天过期
  static const int maxMemoryCacheSize = 100; // 最多缓存100张图片在内存中

  // 内存缓存（使用LinkedHashMap实现真正的LRU）
  final LinkedHashMap<String, Uint8List> _memoryCache =
      LinkedHashMap<String, Uint8List>();

  // 正在下载的图片（避免重复下载）
  final Map<String, Future<Uint8List?>> _downloadingImages = {};

  // 延迟批量检查缓存大小的机制
  Timer? _cacheCheckTimer;
  int _savedImageCount = 0;
  static const int _imagesBeforeCheck = 20; // 每保存20张图片才检查一次
  bool _isCleaning = false; // 防止并发清理

  /// 初始化缓存服务
  Future<void> init() async {
    if (_initialized) {
      return;
    }

    try {
      // 使用Apply支持目录保存缓存，避免系统清理临时目录
      final supportDir = await getApplicationSupportDirectory();
      final cacheDir = Directory(path.join(supportDir.path, 'image_cache'));

      await _ensureDirectoryExists(cacheDir);

      _cacheDir = cacheDir;
      _initialized = true;

      if (kDebugMode) {
        debugPrint('📷 [图片缓存] 初始化成功: ${_cacheDir!.path}');
      }
    } catch (e) {
      debugPrint('📷 [图片缓存] 初始化失败: $e');
      _initialized = false;
    }
  }

  Future<void> _ensureDirectoryExists(Directory dir) async {
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
  }

  /// 生成缓存键（使用URL的MD5哈希）
  String generateCacheKey(String url) {
    final bytes = utf8.encode(url);
    final digest = md5.convert(bytes);
    return _bytesToHex(digest.bytes);
  }

  /// 获取缓存文件路径
  String _getCacheFilePath(String cacheKey) {
    return path.join(_cacheDir!.path, '$cacheKey.bin');
  }

  /// 检查图片是否已缓存（不读取内容）
  Future<bool> hasCachedImage(String url) async {
    if (!_initialized) {
      await init();
      if (!_initialized) return false;
    }

    try {
      final cacheKey = generateCacheKey(url);

      // 先检查内存缓存
      if (_memoryCache.containsKey(cacheKey)) {
        return true;
      }

      // 再检查磁盘缓存
      final filePath = _getCacheFilePath(cacheKey);
      return await File(filePath).exists();
    } catch (_) {
      return false;
    }
  }

  /// 获取缓存的图片
  /// 返回null表示缓存不存在或已过期
  Future<Uint8List?> getCachedImage(String url) async {
    if (!_initialized) {
      await init();
      if (!_initialized) return null;
    }

    final cacheKey = generateCacheKey(url);

    // 先检查内存缓存
    if (_memoryCache.containsKey(cacheKey)) {
      // 更新LRU：移动到末尾
      final data = _memoryCache.remove(cacheKey)!;
      _memoryCache[cacheKey] = data;
      return data;
    }

    // 检查文件缓存
    final filePath = _getCacheFilePath(cacheKey);
    final file = File(filePath);

    try {
      // 使用stat()同时检查存在性和修改时间
      final stat = await file.stat();
      final now = DateTime.now();
      final age = now.difference(stat.modified);

      if (age.inDays > defaultExpireDays) {
        // 文件已过期，异步删除（不阻塞）
        file.delete().ignore();
        return null;
      }

      // 读取文件
      final data = await file.readAsBytes();

      // 存入内存缓存
      _addToMemoryCache(cacheKey, data);

      return data;
    } catch (e) {
      // 文件不存在或其他错误，返回null
      return null;
    }
  }

  /// Save image到缓存
  Future<void> saveImageToCache(String url, Uint8List data) async {
    if (!_initialized) {
      await init();
      if (!_initialized) return;
    }

    try {
      final cacheKey = generateCacheKey(url);
      final filePath = _getCacheFilePath(cacheKey);
      final file = File(filePath);

      // 写入文件
      await file.writeAsBytes(data);

      // 存入内存缓存
      _addToMemoryCache(cacheKey, data);

      // 延迟批量检查缓存大小，不阻塞当前操作
      _savedImageCount++;
      if (_savedImageCount >= _imagesBeforeCheck) {
        _savedImageCount = 0;
        // 使用Future.microtask异步执行，不阻塞当前保存操作
        Future.microtask(() => _scheduleCacheCheck());
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('📷 [图片缓存] 保存缓存失败: $e');
      }
    }
  }

  /// 添加到内存缓存（实现真正的LRU）
  void _addToMemoryCache(String key, Uint8List data) {
    // 如果已存在，先移除（使其成为最新的）
    if (_memoryCache.containsKey(key)) {
      _memoryCache.remove(key);
    }
    // 如果内存缓存已满，移除最旧的（第一个）
    else if (_memoryCache.length >= maxMemoryCacheSize) {
      _memoryCache.remove(_memoryCache.keys.first);
    }
    // 添加到末尾（最新的）
    _memoryCache[key] = data;
  }

  /// 安排缓存检查（延迟执行，不阻塞）
  void _scheduleCacheCheck() {
    // 取消之前的定时器
    _cacheCheckTimer?.cancel();

    // 设置新的定时器，延迟执行检查
    _cacheCheckTimer = Timer(const Duration(seconds: 2), () {
      // 异步执行，不等待完成
      _checkAndCleanCache().catchError((e) {
        if (kDebugMode) {
          debugPrint('📷 [图片缓存] 后台清理失败: $e');
        }
      });
    });
  }

  /// 检查并清理缓存（异步执行，不阻塞）
  Future<void> _checkAndCleanCache() async {
    // 防止并发清理
    if (_isCleaning) {
      return;
    }

    try {
      _isCleaning = true;
      final cacheSize = await getCacheSize();
      const maxSizeBytes = defaultMaxCacheSizeMB * 1024 * 1024;

      if (cacheSize > maxSizeBytes) {
        if (kDebugMode) {
          debugPrint(
              '📷 [图片缓存] 缓存大小超过限制 (${(cacheSize / 1024 / 1024).toStringAsFixed(2)}MB)，开始清理...');
        }
        await cleanExpiredCache();

        // 如果清理过期缓存后仍然超过限制，清理最旧的缓存
        final newSize = await getCacheSize();
        if (newSize > maxSizeBytes) {
          await _cleanOldestCache(maxSizeBytes);
        }
      }
    } catch (e) {
      debugPrint('📷 [图片缓存] 检查缓存大小失败: $e');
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
      await for (final entity in _cacheDir!.list(recursive: false)) {
        if (entity is File && entity.path.endsWith('.bin')) {
          allFiles.add(entity);
        }
      }

      // 按修改时间排序（最旧的在前）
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

      // 删除最旧的文件，直到缓存大小降到目标值以下
      int currentSize = await getCacheSize();
      for (final file in files) {
        if (currentSize <= targetSize) break;

        try {
          final stat = await file.stat();
          await file.delete();
          currentSize -= stat.size;
        } catch (e) {
          if (kDebugMode) {
            debugPrint('📷 [图片缓存] 删除文件失败: $e');
          }
        }
      }

      if (kDebugMode) {
        debugPrint(
            '📷 [图片缓存] 清理完成，当前大小: ${(currentSize / 1024 / 1024).toStringAsFixed(2)}MB');
      }
    } catch (e) {
      debugPrint('📷 [图片缓存] 清理最旧缓存失败: $e');
    }
  }

  /// 清理过期缓存
  Future<void> cleanExpiredCache() async {
    if (_cacheDir == null || !await _cacheDir!.exists()) return;

    int deletedCount = 0;
    int deletedSize = 0;

    try {
      await for (final entity in _cacheDir!.list(recursive: false)) {
        if (entity is File && entity.path.endsWith('.bin')) {
          try {
            final stat = await entity.stat();
            final age = DateTime.now().difference(stat.modified);

            if (age.inDays > defaultExpireDays) {
              deletedSize += stat.size;
              await entity.delete();
              deletedCount++;
            }
          } catch (e) {
            // 忽略单个文件错误
          }
        }
      }

      if (kDebugMode && deletedCount > 0) {
        debugPrint(
            '📷 [图片缓存] 清理过期缓存: 删除 $deletedCount 个文件，释放 ${(deletedSize / 1024 / 1024).toStringAsFixed(2)}MB');
      }
    } catch (e) {
      debugPrint('📷 [图片缓存] 清理过期缓存失败: $e');
    }
  }

  /// 获取缓存大小（字节）
  Future<int> getCacheSize() async {
    if (_cacheDir == null || !await _cacheDir!.exists()) return 0;

    int totalSize = 0;

    try {
      await for (final entity in _cacheDir!.list(recursive: false)) {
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
      debugPrint('📷 [图片缓存] 计算缓存大小失败: $e');
    }

    return totalSize;
  }

  /// 获取缓存文件数量
  Future<int> getCacheFileCount() async {
    if (_cacheDir == null || !await _cacheDir!.exists()) return 0;

    int count = 0;

    try {
      await for (final entity in _cacheDir!.list(recursive: false)) {
        if (entity is File && entity.path.endsWith('.bin')) {
          count++;
        }
      }
    } catch (e) {
      debugPrint('📷 [图片缓存] 计算缓存文件数量失败: $e');
    }

    return count;
  }

  /// 清除指定URL的缓存
  Future<void> removeCache(String url) async {
    if (!_initialized) return;

    try {
      final cacheKey = generateCacheKey(url);

      // 从内存缓存中移除
      _memoryCache.remove(cacheKey);

      // 从磁盘缓存中移除
      final filePath = _getCacheFilePath(cacheKey);
      final file = File(filePath);
      if (await file.exists()) {
        await file.delete();
      }

      if (kDebugMode) {
        debugPrint('📷 [图片缓存] 已清除缓存: $url');
      }
    } catch (e) {
      debugPrint('📷 [图片缓存] 清除缓存失败: $e');
    }
  }

  /// 清除所有缓存
  Future<void> clearAllCache() async {
    if (_cacheDir == null || !await _cacheDir!.exists()) return;

    try {
      // 清空内存缓存
      _memoryCache.clear();
      _downloadingImages.clear();

      // 删除所有缓存文件
      await for (final entity in _cacheDir!.list(recursive: false)) {
        if (entity is File || entity is Directory) {
          try {
            await entity.delete(recursive: true);
          } catch (e) {
            if (kDebugMode) {
              debugPrint('📷 [图片缓存] 删除失败: $e');
            }
          }
        }
      }

      if (kDebugMode) {
        debugPrint('📷 [图片缓存] 已清理所有缓存');
      }
    } catch (e) {
      debugPrint('📷 [图片缓存] 清理所有缓存失败: $e');
    }
  }

  /// 注册正在下载的图片（避免重复下载）
  void registerDownloading(String url, Future<Uint8List?> future) {
    _downloadingImages[url] = future;
    future.whenComplete(() {
      _downloadingImages.remove(url);
    });
  }

  /// 检查图片是否正在下载
  Future<Uint8List?>? getDownloadingImage(String url) {
    return _downloadingImages[url];
  }

  /// 获取缓存目录
  Directory? get cacheDir => _cacheDir;

  /// 检查是否已初始化
  bool get isInitialized => _initialized;
}
