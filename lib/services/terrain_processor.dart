import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:developer' as developer;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import '../models/terrain_data.dart';
import '../services/dem_cache_service.dart';
import '../services/dem_download_service.dart';
import 'geotiff_parser.dart';
import 'package:latlong2/latlong.dart';

/// 地形数据处理器
/// 负责从DEM数据生成OpenGL可用的地形几何体
class TerrainProcessor {
  final DemCacheService _cacheService = DemCacheService();
  final DemDownloadService _downloadService = DemDownloadService();

  /// 从DEM文件加载地形数据
  /// 返回高程网格数据
  Future<TerrainRegion?> loadTerrainFromDem({
    required double minLat,
    required double maxLat,
    required double minLon,
    required double maxLon,
    int resolution = 50,
  }) async {
    try {
      debugPrint('🔄 [TerrainProcessor] 开始加载DEM地形数据...');
      debugPrint('   边界: lat[$minLat, $maxLat], lon[$minLon, $maxLon]');
      debugPrint('   分辨率: $resolution');

      // 优先检查缓存目录（文件已经在这里了，直接读取）
      await _cacheService.init();

      final cacheDir = _cacheService.cacheDir;
      if (cacheDir == null) {
        debugPrint('⚠️ [TerrainProcessor] 缓存目录未初始化');
        return null;
      }

      debugPrint('📁 [TerrainProcessor] 缓存目录: ${cacheDir.path}');

      // 直接检查缓存目录中的.tif文件（regions子目录）
      final regionsDir = Directory(path.join(cacheDir.path, 'regions'));
      List<String> cachedPaths = [];

      if (await regionsDir.exists()) {
        // 首先尝试通过边界匹配查找文件
        final bounds = DemBounds(
          minLat: minLat,
          maxLat: maxLat,
          minLon: minLon,
          maxLon: maxLon,
        );
        cachedPaths = await _cacheService.getCachedDemPaths(bounds);

        // 如果边界匹配没有找到，直接列出regions目录中的所有.tif文件
        if (cachedPaths.isEmpty) {
          debugPrint(
              '⚠️ [TerrainProcessor] 未找到边界匹配的DEM文件，检查regions目录中的所有文件...');
          final allTifFiles = await regionsDir
              .list()
              .where((entity) =>
                  entity is File &&
                  (entity.path.endsWith('.tif') ||
                      entity.path.endsWith('.tiff')))
              .cast<File>()
              .toList();

          if (allTifFiles.isNotEmpty) {
            debugPrint(
                '✅ [TerrainProcessor] 在regions目录中找到 ${allTifFiles.length} 个DEM文件');
            for (final file in allTifFiles) {
              if (await file.exists()) {
                final fileSize = await file.length();
                final filePath = file.path;
                cachedPaths.add(filePath);
                debugPrint(
                    '   📁 ${path.basename(filePath)} (${(fileSize / 1024 / 1024).toStringAsFixed(2)} MB)');
              }
            }
          }
        } else {
          debugPrint(
              '✅ [TerrainProcessor] 找到 ${cachedPaths.length} 个边界匹配的DEM文件');
        }
      } else {
        debugPrint('⚠️ [TerrainProcessor] regions目录不存在: ${regionsDir.path}');
      }

      if (cachedPaths.isEmpty) {
        debugPrint('⚠️ [TerrainProcessor] 缓存目录中未找到DEM文件，将使用API获取');
        return null;
      }

      debugPrint(
          '✅ [TerrainProcessor] 将从缓存目录直接读取 ${cachedPaths.length} 个DEM文件');
      for (final filePath in cachedPaths) {
        final file = File(filePath);
        if (await file.exists()) {
          final fileSize = await file.length();
          debugPrint(
              '   ✅ ${path.basename(filePath)} (${(fileSize / 1024 / 1024).toStringAsFixed(2)} MB)');
        } else {
          debugPrint('   ⚠️ 文件不存在: $filePath');
        }
      }

      // 使用自定义GeoTIFF解析器读取文件
      try {
        // 使用第一个找到的文件（如果有多个文件，可以后续优化为选择最合适的）
        final demFilePath = cachedPaths.first;
        debugPrint(
            '📖 [TerrainProcessor] 开始读取GeoTIFF文件: ${path.basename(demFilePath)}');

        // 创建解析器并加载文件
        final parser = GeoTIFFParser(File(demFilePath));
        await parser.load();

        // 获取文件边界
        final fileMinLat = parser.minLat;
        final fileMaxLat = parser.maxLat;
        final fileMinLon = parser.minLon;
        final fileMaxLon = parser.maxLon;

        debugPrint(
            '   📍 文件边界: lat[$fileMinLat, $fileMaxLat], lon[$fileMinLon, $fileMaxLon]');
        debugPrint('   📐 图像尺寸: ${parser.width}x${parser.height}');

        // 检查请求的区域是否在文件范围内
        if (minLat < fileMinLat ||
            maxLat > fileMaxLat ||
            minLon < fileMinLon ||
            maxLon > fileMaxLon) {
          debugPrint('   ⚠️ 请求的区域超出文件范围，将使用文件范围内的数据');
        }

        // 创建高程网格
        final elevationGrid = <List<double>>[];

        debugPrint('   🔄 开始提取高程数据（分辨率: $resolution x $resolution）...');

        // 提取高程数据（采样）
        for (int y = 0; y < resolution; y++) {
          final lat = minLat + (y / (resolution - 1)) * (maxLat - minLat);
          // 确保在文件范围内
          final clampedLat = lat.clamp(fileMinLat, fileMaxLat);

          final row = <double>[];
          for (int x = 0; x < resolution; x++) {
            final lon = minLon + (x / (resolution - 1)) * (maxLon - minLon);
            // 确保在文件范围内
            final clampedLon = lon.clamp(fileMinLon, fileMaxLon);

            // 从GeoTIFF读取高程值
            try {
              final elevation = parser.getElevation(clampedLat, clampedLon);
              row.add(elevation);
            } catch (e) {
              debugPrint(
                  '   ⚠️ 读取高程失败 (lat: $clampedLat, lon: $clampedLon): $e');
              row.add(0.0);
            }
          }
          elevationGrid.add(row);

          // 每10行打印一次进度
          if ((y + 1) % 10 == 0 || y == resolution - 1) {
            debugPrint('   📊 进度: ${y + 1}/$resolution 行');
          }
        }

        debugPrint('✅ [TerrainProcessor] 成功从GeoTIFF文件提取高程数据');
        debugPrint(
            '   网格大小: ${elevationGrid.length} x ${elevationGrid[0].length}');

        // 规范化高程：GeoTIFF 可能返回原始 16 位或 noData，导致地形在数万米高度不可见
        _normalizeElevationGrid(elevationGrid);

        // 记录内存使用情况（估算）
        final estimatedMemoryMB =
            (elevationGrid.length * elevationGrid[0].length * 8) /
                (1024 * 1024);
        debugPrint(
            '   💾 估算内存使用: ${estimatedMemoryMB.toStringAsFixed(2)} MB (高程网格)');

        // 计算实际使用的边界（可能被文件边界裁剪）
        final actualMinLat = math.max(minLat, fileMinLat);
        final actualMaxLat = math.min(maxLat, fileMaxLat);
        final actualMinLon = math.max(minLon, fileMinLon);
        final actualMaxLon = math.min(maxLon, fileMaxLon);

        // 创建TerrainRegion
        final terrainRegion = TerrainRegion(
          minLat: actualMinLat,
          maxLat: actualMaxLat,
          minLon: actualMinLon,
          maxLon: actualMaxLon,
          elevationGrid: elevationGrid,
          resolutionX: resolution,
          resolutionY: resolution,
          source: TerrainDataSource.demFile,
        );

        debugPrint('   ✅ TerrainRegion创建成功');
        return terrainRegion;
      } catch (e, stackTrace) {
        debugPrint('❌ [TerrainProcessor] 读取GeoTIFF文件失败: $e');
        debugPrint('堆栈跟踪: $stackTrace');
        debugPrint('   💡 将回退到在线API获取地形数据');
        return null;
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [TerrainProcessor] 加载DEM地形数据失败: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      return null;
    }
  }

  /// 规范化高程网格：处理 noData 与单位（米/分米/厘米），使地形在合理米制范围内显示
  /// noData 候选与 GeoTIFFParser.noDataCandidates 统一
  void _normalizeElevationGrid(List<List<double>> grid) {
    if (grid.isEmpty || grid.first.isEmpty) return;
    const noDataCandidates = GeoTIFFParser.noDataCandidates;
    double? minValid;
    double? maxValid;
    int noDataCount = 0;
    for (final row in grid) {
      for (final h in row) {
        final isNoData = noDataCandidates.any((nd) => (h - nd).abs() < 0.5);
        if (isNoData) {
          noDataCount++;
        } else if (h.isFinite && h > -1000 && h < 1000000) {
          minValid = minValid == null ? h : math.min(minValid, h);
          maxValid = maxValid == null ? h : math.max(maxValid, h);
        }
      }
    }
    final fillValue = (minValid ?? 0.0).clamp(0.0, 5000.0);
    double scale = 1.0;
    if (maxValid != null && minValid != null) {
      final range = maxValid! - minValid!;
      if (maxValid! > 100000) {
        scale = 0.01;
        debugPrint('   📐 高程疑似厘米单位 (max=$maxValid)，乘以 0.01 转为米');
      } else if (maxValid! > 10000 && maxValid! <= 100000) {
        scale = 0.1;
        debugPrint('   📐 高程疑似分米单位 (max=$maxValid)，乘以 0.1 转为米');
      } else if (maxValid! > 9000 && range > 50000) {
        scale = 0.01;
        debugPrint('   📐 高程范围过大疑似非米制 (max=$maxValid, range=$range)，乘以 0.01');
      }
    }
    if (noDataCount > 0) {
      debugPrint('   📐 替换 $noDataCount 个 noData 为 $fillValue m');
    }
    for (final row in grid) {
      for (var i = 0; i < row.length; i++) {
        var h = row[i];
        if (noDataCandidates.any((nd) => (h - nd).abs() < 0.5)) {
          row[i] = fillValue;
        } else {
          row[i] = h * scale;
        }
      }
    }
  }

  /// 从高程网格生成顶点数据
  /// [elevationGrid] 高程网格（行x列）
  /// [minLat, maxLat, minLon, maxLon] 边界
  /// 返回：顶点数据列表 [x, y, z, u, v, nx, ny, nz, ...]
  List<double> generateVertices({
    required List<List<double>> elevationGrid,
    required double minLat,
    required double maxLat,
    required double minLon,
    required double maxLon,
  }) {
    final vertices = <double>[];
    final gridY = elevationGrid.length;
    final gridX = elevationGrid[0].length;

    final scale = 111000.0; // 1度约等于111km
    final centerLat = (minLat + maxLat) / 2;
    final centerLon = (minLon + maxLon) / 2;

    for (int y = 0; y < gridY; y++) {
      for (int x = 0; x < gridX; x++) {
        final lat = minLat + (y / (gridY - 1)) * (maxLat - minLat);
        final lon = minLon + (x / (gridX - 1)) * (maxLon - minLon);
        final elevation = elevationGrid[y][x];

        // 转换为3D坐标（相对于中心点）
        final xPos = (lon - centerLon) * scale;
        final yPos = elevation;
        final zPos = -(lat - centerLat) * scale;

        // 顶点位置
        vertices.addAll([xPos, yPos, zPos]);

        // UV坐标
        vertices.addAll([x / (gridX - 1), y / (gridY - 1)]);

        // 法线（计算相邻顶点计算）
        final normal =
            _calculateNormal(elevationGrid, x, y, gridX, gridY, scale);
        vertices.addAll([normal[0], normal[1], normal[2]]);
      }
    }

    return vertices;
  }

  /// 计算顶点法线
  List<double> _calculateNormal(
    List<List<double>> elevationGrid,
    int x,
    int y,
    int gridX,
    int gridY,
    double scale,
  ) {
    // 获取相邻顶点的高程
    final h00 = elevationGrid[y][x];
    final h10 = x < gridX - 1 ? elevationGrid[y][x + 1] : h00;
    final h01 = y < gridY - 1 ? elevationGrid[y + 1][x] : h00;

    // 计算两个边的向量
    final v1 = [scale / (gridX - 1), h10 - h00, 0.0];
    final v2 = [0.0, h01 - h00, -scale / (gridY - 1)];

    // 计算叉积得到法线
    final nx = v1[1] * v2[2] - v1[2] * v2[1];
    final ny = v1[2] * v2[0] - v1[0] * v2[2];
    final nz = v1[0] * v2[1] - v1[1] * v2[0];

    // 归一化
    final length = math.sqrt(nx * nx + ny * ny + nz * nz);
    if (length > 0) {
      return [nx / length, ny / length, nz / length];
    } else {
      return [0.0, 1.0, 0.0]; // 默认向上
    }
  }

  /// 生成索引数据
  /// [gridX] 网格X方向分辨率
  /// [gridY] 网格Y方向分辨率
  /// 返回：索引列表
  List<int> generateIndices(int gridX, int gridY) {
    final indices = <int>[];

    for (int y = 0; y < gridY - 1; y++) {
      for (int x = 0; x < gridX - 1; x++) {
        final i = y * gridX + x;

        // 第一个三角形
        indices.addAll([i, i + 1, i + gridX]);

        // 第二个三角形
        indices.addAll([i + 1, i + gridX + 1, i + gridX]);
      }
    }

    return indices;
  }

  /// 将本地DEM文件拷贝到Apply缓存目录
  /// [localFiles] 本地DEM文件列表
  /// 返回：拷贝后的文件列表
  Future<List<File>> _copyLocalDemFilesToCache(List<File> localFiles) async {
    final copiedFiles = <File>[];

    try {
      // 确保缓存服务已初始化
      await _cacheService.init();
      final cacheDir = _cacheService.cacheDir;
      if (cacheDir == null) {
        debugPrint('❌ [TerrainProcessor] 缓存目录未初始化');
        return copiedFiles;
      }

      // 使用regions目录存储拷贝的文件
      final regionsDir = Directory(path.join(cacheDir.path, 'regions'));
      if (!await regionsDir.exists()) {
        await regionsDir.create(recursive: true);
      }

      for (final localFile in localFiles) {
        try {
          // 获取文件名
          final fileName = path.basename(localFile.path);
          final targetPath = path.join(regionsDir.path, fileName);
          final targetFile = File(targetPath);

          // 检查目标文件是否已存在
          if (await targetFile.exists()) {
            // 比较文件大小，如果相同则跳过拷贝
            final localSize = await localFile.length();
            final targetSize = await targetFile.length();
            if (localSize == targetSize) {
              debugPrint('   ⏭️ 文件已存在且大小相同，跳过拷贝: $fileName');
              copiedFiles.add(targetFile);
              continue;
            } else {
              debugPrint('   🔄 文件已存在但大小不同，重新拷贝: $fileName');
            }
          }

          // 拷贝文件（大文件拷贝，添加进度提示）
          debugPrint('   📋 正在拷贝: ${localFile.path} -> $targetPath');
          final fileSize = await localFile.length();
          debugPrint(
              '   📊 文件大小: ${(fileSize / 1024 / 1024).toStringAsFixed(2)} MB');

          // 使用流式拷贝，避免一次性加载整个文件到内存
          final sourceFile = localFile.openRead();
          final targetSink = targetFile.openWrite();

          try {
            await sourceFile.pipe(targetSink);
            await targetSink.flush();
            await targetSink.close();
            // Stream会自动关闭，不需要手动调用close()
          } catch (e) {
            await targetSink.close();
            // 如果流式拷贝失败，尝试删除不完整的文件
            try {
              if (await targetFile.exists()) {
                await targetFile.delete();
              }
            } catch (_) {}
            rethrow;
          }
          // Stream在完成或取消时会自动关闭，不需要finally块

          // 验证拷贝结果
          final copiedFile = File(targetPath);
          if (await copiedFile.exists()) {
            final copiedSize = await copiedFile.length();
            final originalSize = await localFile.length();
            if (copiedSize == originalSize) {
              debugPrint(
                  '   ✅ 拷贝成功: $fileName (${(copiedSize / 1024 / 1024).toStringAsFixed(2)} MB)');
              copiedFiles.add(copiedFile);

              // 将文件注册到缓存索引（使用全中国范围作为边界，因为这是完整的地形文件）
              // 注意：这里使用一个很大的边界框，实际使用时可能需要根据文件的实际范围调整
              final bounds = DemBounds(
                minLat: 18.0, // 中国最南端
                maxLat: 54.0, // 中国最北端
                minLon: 73.0, // 中国最西端
                maxLon: 135.0, // 中国最东端
              );

              // 保存到缓存索引
              await _cacheService.saveDemFile(
                targetPath,
                bounds,
              );
            } else {
              debugPrint(
                  '   ❌ 拷贝failed: 文件大小不匹配 ($copiedSize vs $originalSize)');
            }
          } else {
            debugPrint('   ❌ 拷贝failed: 目标文件不存在');
          }
        } catch (e) {
          debugPrint('   ❌ 拷贝文件失败: ${localFile.path}');
          debugPrint('      错误: $e');
        }
      }
    } catch (e) {
      debugPrint('❌ [TerrainProcessor] 拷贝本地DEM文件失败: $e');
    }

    return copiedFiles;
  }
}
