import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:latlong2/latlong.dart';
import 'package:html/parser.dart' as html_parser;
import '../utils/app_text.dart';

/// DEM边界框
class DemBounds {
  final double minLat;
  final double maxLat;
  final double minLon;
  final double maxLon;

  const DemBounds({
    required this.minLat,
    required this.maxLat,
    required this.minLon,
    required this.maxLon,
  });

  /// 从LatLng列表计算边界框
  factory DemBounds.fromLatLngList(List<LatLng> points) {
    if (points.isEmpty) {
      throw ArgumentError('点列表不能为空');
    }

    double minLat = points.first.latitude;
    double maxLat = points.first.latitude;
    double minLon = points.first.longitude;
    double maxLon = points.first.longitude;

    for (final point in points) {
      minLat = minLat < point.latitude ? minLat : point.latitude;
      maxLat = maxLat > point.latitude ? maxLat : point.latitude;
      minLon = minLon < point.longitude ? minLon : point.longitude;
      maxLon = maxLon > point.longitude ? maxLon : point.longitude;
    }

    return DemBounds(
      minLat: minLat,
      maxLat: maxLat,
      minLon: minLon,
      maxLon: maxLon,
    );
  }

  /// 检查两个边界框是否重叠
  bool overlaps(DemBounds other) {
    return !(maxLat < other.minLat ||
        minLat > other.maxLat ||
        maxLon < other.minLon ||
        minLon > other.maxLon);
  }

  /// 检查点是否在边界框内
  bool contains(LatLng point) {
    return point.latitude >= minLat &&
        point.latitude <= maxLat &&
        point.longitude >= minLon &&
        point.longitude <= maxLon;
  }

  /// 获取中心点
  LatLng get center => LatLng(
        (minLat + maxLat) / 2,
        (minLon + maxLon) / 2,
      );

  /// 获取宽度（经度差）
  double get width => maxLon - minLon;

  /// 获取高度（纬度差）
  double get height => maxLat - minLat;

  /// 获取面积估算（平方度）
  double get area => width * height;

  @override
  String toString() =>
      'DemBounds(minLat: $minLat, maxLat: $maxLat, minLon: $minLon, maxLon: $maxLon)';
}

/// DEM分块信息
class DemTile {
  final String id;
  final DemBounds bounds;
  final int size; // 文件大小（字节）
  final String url;
  final String? checksum; // MD5或SHA256校验和

  DemTile({
    required this.id,
    required this.bounds,
    required this.size,
    required this.url,
    this.checksum,
  });

  factory DemTile.fromJson(Map<String, dynamic> json) {
    return DemTile(
      id: json['id'] as String,
      bounds: DemBounds(
        minLat: (json['bounds'] as Map)['minLat'] as double,
        maxLat: (json['bounds'] as Map)['maxLat'] as double,
        minLon: (json['bounds'] as Map)['minLon'] as double,
        maxLon: (json['bounds'] as Map)['maxLon'] as double,
      ),
      size: json['size'] as int,
      url: json['url'] as String,
      checksum: json['checksum'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'bounds': {
        'minLat': bounds.minLat,
        'maxLat': bounds.maxLat,
        'minLon': bounds.minLon,
        'maxLon': bounds.maxLon,
      },
      'size': size,
      'url': url,
      'checksum': checksum,
    };
  }
}

/// DEM区域下载响应
class DemRegionResponse {
  final String url;
  final int size;
  final DateTime? expiresAt;
  final DemBounds bounds;

  DemRegionResponse({
    required this.url,
    required this.size,
    this.expiresAt,
    required this.bounds,
  });

  factory DemRegionResponse.fromJson(Map<String, dynamic> json) {
    return DemRegionResponse(
      url: json['url'] as String,
      size: json['size'] as int,
      expiresAt: json['expiresAt'] != null
          ? DateTime.parse(json['expiresAt'] as String)
          : null,
      bounds: DemBounds(
        minLat: (json['bounds'] as Map)['minLat'] as double,
        maxLat: (json['bounds'] as Map)['maxLat'] as double,
        minLon: (json['bounds'] as Map)['minLon'] as double,
        maxLon: (json['bounds'] as Map)['maxLon'] as double,
      ),
    );
  }
}

/// DEM下载服务
/// 负责从服务器下载DEM地形数据（与固件同站：download.example.com，Directory Lister）
class DemDownloadService {
  // 与固件同站，使用 Directory Lister 目录页
  static const String _baseUrl = 'https://download.example.com';

  /// 列表 URL：GET 此地址得到目录页 HTML（路径需 URL 编码）
  static String get _listDirUrl => '/?dir=${Uri.encodeComponent('AET/DEM')}';

  /// 全国范围 DEM 固定下载链接（中国陆地区域.tif），列表失败或全国单文件时统一使用
  static const String chinaFullDemUrl =
      'https://download.example.com/AET/DEM/%E4%B8%AD%E5%9B%BD%E9%99%86%E5%9C%B0%E5%8C%BA%E5%9F%9F.tif';

  // 本地DEM目录路径（用于测试）
  // 如果设置了此路径，将优先从此目录加载DEM文件
  static String? _localDemDir =
      r'D:\BaiduNetdiskDownload\中国陆地区域的DEM地形\中国陆地区域的DEM地形';

  // 本地DEM文件路径（已废弃，保留用于兼容）
  // 如果只指定单个文件，可以使用此变量
  static const String? _localDemPath = null;

  /// 获取本地DEM目录路径（供外部访问）
  static String? get localDemDir => _localDemDir;

  /// 测试注入：把 DEM 来源指向包含 .tif 的本地目录，使下载路径无需访问服务器。
  /// 传入 null 可恢复为仅走服务器目录列表。
  @visibleForTesting
  static set localDemDir(String? dir) => _localDemDir = dir;

  final Dio _dio = Dio();

  /// 从服务器目录列表获取所有主 DEM 文件（仅 .tif 栅格，排除 .ovr/.vat 等）
  Future<List<String>> listDemFiles() async {
    try {
      final url = '$_baseUrl$_listDirUrl';
      debugPrint('🗺️ [DEM下载] 获取DEM文件列表: $url');

      final response = await _dio.get<String>(
        url,
        options: Options(
          responseType: ResponseType.plain,
          receiveTimeout: const Duration(seconds: 30),
        ),
      );

      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}: 无法获取文件列表');
      }

      final htmlContent = response.data;
      if (htmlContent == null || htmlContent.isEmpty) {
        throw Exception('服务器返回空内容');
      }

      final document = html_parser.parse(htmlContent);
      final demFiles = <String>[];

      String pathFromHref(String href) {
        href = href.trim();
        if (href.startsWith('http')) return href;
        if (href.startsWith('?')) {
          final query = href.substring(1);
          for (final part in query.split('&')) {
            final idx = part.indexOf('=');
            if (idx > 0 &&
                Uri.decodeComponent(part.substring(0, idx)) == 'dir') {
              final dir = Uri.decodeComponent(
                  part.substring(idx + 1).replaceAll('+', ' '));
              if (dir.isNotEmpty) return dir;
            }
          }
        }
        return href.startsWith('/') ? href.substring(1) : href;
      }

      final links = document.querySelectorAll('a');
      for (final link in links) {
        final href = link.attributes['href'];
        if (href == null || href.isEmpty) continue;
        final pathPart = pathFromHref(href);
        if (pathPart.isEmpty) continue;
        final lower = pathPart.toLowerCase();
        if (!lower.endsWith('.tif') && !lower.endsWith('.tiff')) continue;
        if (lower.contains('.tif.ovr') || lower.contains('.tif.vat')) continue;

        String fileUrl;
        if (pathPart.startsWith('http')) {
          fileUrl = pathPart;
        } else {
          final parts = pathPart.split('/').where((s) => s.isNotEmpty).toList();
          final encodedPath =
              parts.map((p) => Uri.encodeComponent(p)).join('/');
          fileUrl = '$_baseUrl/$encodedPath';
        }
        if (!demFiles.contains(fileUrl)) demFiles.add(fileUrl);
      }

      if (demFiles.isEmpty) {
        debugPrint('⚠️ [DEM下载] 解析未得到 .tif 链接，使用固定全国 DEM 链接');
        demFiles.add(chinaFullDemUrl);
      } else {
        debugPrint('✅ [DEM下载] 找到 ${demFiles.length} 个DEM文件');
      }
      return demFiles;
    } catch (e, stackTrace) {
      debugPrint('❌ [DEM下载] 获取文件列表失败: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      // 仍返回固定全国 DEM 链接，让下载流程有机会执行
      return [chinaFullDemUrl];
    }
  }

  /// 查询覆盖指定区域的可用DEM分块
  /// 从服务器目录列表中找到所有.tif文件，返回覆盖指定区域的文件
  /// 如果存在全国范围的GeoTIFF文件，优先返回该文件，一次性下载
  Future<List<DemTile>> queryAvailableTiles({
    required double minLat,
    required double maxLat,
    required double minLon,
    required double maxLon,
  }) async {
    try {
      debugPrint('🗺️ [DEM下载] 查询可用分块');
      debugPrint('   区域: lat[$minLat, $maxLat], lon[$minLon, $maxLon]');

      // 获取所有DEM文件
      final demFiles = await listDemFiles();

      if (demFiles.isEmpty) {
        debugPrint('⚠️ [DEM下载] 未找到DEM文件，使用固定全国 DEM 链接');
        return [
          DemTile(
            id: 'china_full',
            bounds: DemBounds(
              minLat: 18.0, // 中国大致边界
              maxLat: 54.0,
              minLon: 73.0,
              maxLon: 135.0,
            ),
            size: 0, // 大小未知，下载时获取
            url: chinaFullDemUrl,
          ),
        ];
      }

      // 优先检查是否有全国范围的GeoTIFF文件
      // 如果存在，直接返回该文件，一次性下载，不再查找分块
      final chinaFullKeywords = [AppText.ui('中国陆地区域'), AppText.ui('中国陆地'), 'china', AppText.ui('全国'), AppText.ui('全国范围')];
      for (final fileUrl in demFiles) {
        final fileName =
            Uri.decodeComponent(fileUrl.split('/').last.toLowerCase());
        final isChinaFull = chinaFullKeywords
            .any((keyword) => fileName.contains(keyword.toLowerCase()));

        if (isChinaFull) {
          debugPrint('✅ [DEM下载] 检测到全国范围GeoTIFF文件: $fileName');
          debugPrint('   将一次性下载该完整文件，不再查找分块');
          return [
            DemTile(
              id: 'china_full',
              bounds: DemBounds(
                minLat: 18.0, // 中国大致边界
                maxLat: 54.0,
                minLon: 73.0,
                maxLon: 135.0,
              ),
              size: 0, // 大小未知，下载时获取
              url: chinaFullDemUrl,
            ),
          ];
        }
      }

      // 将文件转换为DemTile
      // 注意：这里假设文件名包含区域信息，或者使用完整文件
      // 实际Apply中，可能需要从文件名解析边界信息，或者使用元数据文件
      final tiles = <DemTile>[];
      for (int i = 0; i < demFiles.length; i++) {
        final fileUrl = demFiles[i];
        final fileName = fileUrl.split('/').last;

        // 尝试从文件名解析边界信息（如果文件名包含经纬度）
        // 例如：dem_30_40_100_110.tif 表示 lat[30,40], lon[100,110]
        DemBounds? bounds;
        try {
          // 尝试匹配文件名模式：dem_minLat_maxLat_minLon_maxLon.tif
          final pattern = RegExp(
              r'(\d+\.?\d*)[_\-](\d+\.?\d*)[_\-](\d+\.?\d*)[_\-](\d+\.?\d*)');
          final match = pattern.firstMatch(fileName);
          if (match != null) {
            bounds = DemBounds(
              minLat: double.parse(match.group(1)!),
              maxLat: double.parse(match.group(2)!),
              minLon: double.parse(match.group(3)!),
              maxLon: double.parse(match.group(4)!),
            );
          }
        } catch (e) {
          // 解析失败，使用默认边界
        }

        // 如果没有解析出边界，使用完整中国边界（假设是完整DEM文件）
        bounds ??= DemBounds(
          minLat: 18.0,
          maxLat: 54.0,
          minLon: 73.0,
          maxLon: 135.0,
        );

        // 检查是否与请求区域重叠
        final requestBounds = DemBounds(
          minLat: minLat,
          maxLat: maxLat,
          minLon: minLon,
          maxLon: maxLon,
        );

        if (bounds.overlaps(requestBounds)) {
          tiles.add(
            DemTile(
              id: 'tile_$i',
              bounds: bounds,
              size: 0, // 大小未知，下载时获取
              url: fileUrl,
            ),
          );
        }
      }

      // 如果没有找到匹配的分块，使用固定全国 DEM 链接
      if (tiles.isEmpty && demFiles.isNotEmpty) {
        debugPrint('⚠️ [DEM下载] 未找到匹配的分块，使用固定全国 DEM 链接');
        tiles.add(
          DemTile(
            id: 'full_dem',
            bounds: DemBounds(
              minLat: 18.0,
              maxLat: 54.0,
              minLon: 73.0,
              maxLon: 135.0,
            ),
            size: 0,
            url: chinaFullDemUrl,
          ),
        );
      }

      debugPrint('✅ [DEM下载] 找到 ${tiles.length} 个可用分块');
      return tiles;
    } catch (e, stackTrace) {
      debugPrint('❌ [DEM下载] 查询分块失败: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      rethrow;
    }
  }

  /// 请求服务器裁剪指定区域的DEM数据
  /// 注意：当前实现直接下载完整DEM文件，客户端裁剪
  /// 如果服务器支持裁剪API，可以在这里实现
  Future<DemRegionResponse> requestRegion({
    required DemBounds bounds,
  }) async {
    try {
      debugPrint('🗺️ [DEM下载] 请求区域DEM数据');
      debugPrint('   边界: $bounds');

      // 优先检查本地DEM目录（用于测试）
      if (_localDemDir != null) {
        final localDir = Directory(_localDemDir!);
        if (await localDir.exists()) {
          // 在目录中查找.tif文件
          final tifFiles = await localDir
              .list()
              .where((entity) =>
                  entity is File &&
                  (entity.path.endsWith('.tif') ||
                      entity.path.endsWith('.tiff')))
              .cast<File>()
              .toList();

          if (tifFiles.isNotEmpty) {
            // 使用第一个找到的.tif文件（如果有多个，可以后续实现更智能的选择逻辑）
            final localFile = tifFiles.first;
            final localSize = await localFile.length();
            debugPrint('✅ [DEM下载] 使用本地DEM目录: $_localDemDir');
            debugPrint('   找到 ${tifFiles.length} 个DEM文件');
            debugPrint('   使用文件: ${localFile.path}');
            debugPrint(
                '   文件大小: ${(localSize / 1024 / 1024).toStringAsFixed(2)} MB');
            debugPrint('   注意：需要实现区域裁剪功能');

            // 返回本地文件路径（使用file://协议）
            return DemRegionResponse(
              url: 'file://${localFile.path}',
              size: localSize,
              bounds: bounds,
            );
          } else {
            debugPrint('⚠️ [DEM下载] 本地DEM目录中未找到.tif文件: $_localDemDir');
          }
        } else {
          debugPrint('⚠️ [DEM下载] 本地DEM目录不存在: $_localDemDir');
        }
      }

      // 检查是否使用本地单个文件（用于兼容旧配置）
      if (_localDemPath != null) {
        final localFile = File(_localDemPath!);
        if (await localFile.exists()) {
          final localSize = await localFile.length();
          debugPrint('✅ [DEM下载] 使用本地DEM文件: $_localDemPath');
          debugPrint(
              '   文件大小: ${(localSize / 1024 / 1024).toStringAsFixed(2)} MB');
          debugPrint('   注意：需要实现区域裁剪功能');

          // 返回本地文件路径（使用file://协议）
          return DemRegionResponse(
            url: 'file://$_localDemPath',
            size: localSize,
            bounds: bounds,
          );
        } else {
          debugPrint('⚠️ [DEM下载] 本地DEM文件不存在: $_localDemPath');
        }
      }

      // 查找覆盖该区域的DEM文件
      final tiles = await queryAvailableTiles(
        minLat: bounds.minLat,
        maxLat: bounds.maxLat,
        minLon: bounds.minLon,
        maxLon: bounds.maxLon,
      );

      if (tiles.isEmpty) {
        throw Exception('未找到覆盖该区域的DEM文件');
      }

      // 使用第一个匹配的文件（如果有多个，可以选择最大的或最匹配的）
      final tile = tiles.first;

      // 获取文件大小
      int fileSize = 0;
      try {
        final headResponse = await _dio.head(
          tile.url,
          options: Options(
            followRedirects: true,
            receiveTimeout: const Duration(seconds: 10),
          ),
        );
        final contentLength = headResponse.headers.value('content-length');
        if (contentLength != null) {
          fileSize = int.tryParse(contentLength) ?? 0;
        }
      } catch (e) {
        debugPrint('⚠️ [DEM下载] 无法获取文件大小: $e');
        // 如果无法获取大小，使用估算值
        fileSize = await estimateRegionSize(bounds);
      }

      debugPrint('✅ [DEM下载] 找到DEM文件: ${tile.url}');
      debugPrint('   文件大小: ${(fileSize / 1024 / 1024).toStringAsFixed(2)} MB');
      debugPrint('   注意：这是完整文件大小，实际下载后需要裁剪区域');

      return DemRegionResponse(
        url: tile.url,
        size: fileSize,
        bounds: bounds,
      );
    } catch (e, stackTrace) {
      debugPrint('❌ [DEM下载] 请求区域DEM数据失败: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      rethrow;
    }
  }

  /// 下载指定的DEM分块
  /// [tile] DEM分块信息
  /// [onProgress] 下载进度回调 (0.0-1.0)
  /// 返回下载后的文件路径
  Future<String> downloadDemTile({
    required DemTile tile,
    required Function(double progress) onProgress,
  }) async {
    try {
      // 获取临时目录
      final tempDir = await getTemporaryDirectory();
      final demDir = Directory(path.join(tempDir.path, 'dem_tiles'));
      if (!await demDir.exists()) {
        await demDir.create(recursive: true);
      }

      // 从URL提取文件名，或使用tile.id
      String fileName;
      if (tile.url.contains('/')) {
        final urlParts = tile.url.split('/');
        fileName = urlParts.last;
        // 确保文件名以.tif结尾
        if (!fileName.endsWith('.tif') && !fileName.endsWith('.tiff')) {
          fileName = '${tile.id}.tif';
        }
      } else {
        fileName = '${tile.id}.tif';
      }

      // 清理文件名（移除特殊字符）
      fileName = fileName.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');

      final savePath = path.join(demDir.path, fileName);

      debugPrint('📥 [DEM下载] 开始下载分块: ${tile.id}');
      if (tile.size > 0) {
        debugPrint(
            '   文件大小: ${(tile.size / 1024 / 1024).toStringAsFixed(2)} MB');
      }
      debugPrint('   保存路径: $savePath');

      // 检查文件是否已存在
      final file = File(savePath);
      if (await file.exists()) {
        final existingSize = await file.length();
        // 如果tile.size为0（未知），跳过大小检查
        if (tile.size > 0 && existingSize == tile.size) {
          debugPrint('✅ [DEM下载] 文件已存在且大小匹配，跳过下载');
          onProgress(1.0);
          return savePath;
        } else if (tile.size == 0) {
          // 大小未知，检查文件是否有效（至少大于0）
          if (existingSize > 0) {
            debugPrint('✅ [DEM下载] 文件已存在，跳过下载');
            onProgress(1.0);
            return savePath;
          }
        } else {
          debugPrint('⚠️ [DEM下载] 文件已存在但大小不匹配，重新下载');
          await file.delete();
        }
      }

      // 下载文件（支持断点续传）
      await _dio.download(
        tile.url,
        savePath,
        onReceiveProgress: (received, total) {
          if (total > 0) {
            final progress = (received / total).clamp(0.0, 1.0);
            onProgress(progress);
          }
        },
        options: Options(
          receiveTimeout: const Duration(minutes: 10), // DEM文件可能较大
          followRedirects: true,
          validateStatus: (status) => status != null && status < 500,
        ),
      );

      // 验证文件
      if (!await file.exists()) {
        throw Exception('下载failed: 文件不存在');
      }

      final fileSize = await file.length();
      if (fileSize == 0) {
        throw Exception('下载failed: 文件大小为0');
      }

      // 验证文件大小（如果tile.size为0，跳过验证）
      if (tile.size > 0 && fileSize != tile.size) {
        debugPrint('⚠️ [DEM下载] 文件大小不匹配: 期望 ${tile.size}, 实际 $fileSize');
        // 不抛出异常，允许继续使用（可能是服务器更新了文件）
      }

      debugPrint('✅ [DEM下载] 分块下载完成: $savePath');
      return savePath;
    } catch (e, stackTrace) {
      debugPrint('❌ [DEM下载] 下载分块失败: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      rethrow;
    }
  }

  /// 下载指定区域的DEM数据
  /// [bounds] 区域边界
  /// [onProgress] 下载进度回调 (0.0-1.0)
  /// 返回下载后的文件路径
  Future<String> downloadDemRegion({
    required DemBounds bounds,
    required Function(double progress) onProgress,
  }) async {
    try {
      // 先请求服务器裁剪区域
      final regionResponse = await requestRegion(bounds: bounds);

      // 获取临时目录
      final tempDir = await getTemporaryDirectory();
      final demDir = Directory(path.join(tempDir.path, 'dem_regions'));
      if (!await demDir.exists()) {
        await demDir.create(recursive: true);
      }

      // 生成文件名（基于边界框）
      final fileName =
          'dem_${bounds.minLat.toStringAsFixed(4)}_${bounds.maxLat.toStringAsFixed(4)}_${bounds.minLon.toStringAsFixed(4)}_${bounds.maxLon.toStringAsFixed(4)}.tif';
      final savePath = path.join(demDir.path, fileName);

      debugPrint('📥 [DEM下载] 开始下载区域DEM数据');
      debugPrint(
          '   文件大小: ${(regionResponse.size / 1024 / 1024).toStringAsFixed(2)} MB');
      debugPrint('   保存路径: $savePath');

      // 检查是否是本地文件
      if (regionResponse.url.startsWith('file://')) {
        // 使用本地文件，直接复制
        final localPath = regionResponse.url.substring(7); // 移除 'file://' 前缀
        final localFile = File(localPath);
        if (await localFile.exists()) {
          debugPrint('📋 [DEM下载] 复制本地文件: $localPath -> $savePath');
          await localFile.copy(savePath);
          onProgress(1.0);
        } else {
          throw Exception('本地DEM文件不存在: $localPath');
        }
      } else {
        // 从网络下载文件
        await _dio.download(
          regionResponse.url,
          savePath,
          onReceiveProgress: (received, total) {
            if (total > 0) {
              final progress = (received / total).clamp(0.0, 1.0);
              onProgress(progress);
            }
          },
          options: Options(
            receiveTimeout: const Duration(minutes: 10),
            followRedirects: true,
            validateStatus: (status) => status != null && status < 500,
          ),
        );
      }

      // 验证文件
      final file = File(savePath);
      if (!await file.exists()) {
        throw Exception('下载failed: 文件不存在');
      }

      final fileSize = await file.length();
      if (fileSize == 0) {
        throw Exception('下载failed: 文件大小为0');
      }

      debugPrint('✅ [DEM下载] 区域DEM数据下载完成: $savePath');
      debugPrint(
          '   实际文件大小: ${(fileSize / 1024 / 1024).toStringAsFixed(2)} MB');

      // 如果下载的是完整文件（341MB），需要裁剪出指定区域
      // 注意：当前实现直接下载完整文件，后续需要实现裁剪功能
      if (fileSize > 100 * 1024 * 1024) {
        // 如果文件大于100MB，可能是完整文件
        debugPrint(
            '⚠️ [DEM下载] 检测到完整DEM文件（${(fileSize / 1024 / 1024).toStringAsFixed(2)}MB）');
        debugPrint('   提示：当前版本下载完整文件，后续版本将实现区域裁剪功能');
        debugPrint('   建议：使用本地文件进行测试，避免重复下载大文件');

        // 估算裁剪后的大小
        final estimatedSize = await estimateRegionSize(bounds);
        debugPrint(
            '   估算裁剪后大小: ${(estimatedSize / 1024 / 1024).toStringAsFixed(2)} MB');
      }

      return savePath;
    } catch (e, stackTrace) {
      debugPrint('❌ [DEM下载] 下载区域DEM数据失败: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      rethrow;
    }
  }

  /// 估算区域DEM数据大小（字节）
  /// 优先使用实际单文件量级；全国范围时返回典型单文件大小，避免按30m理论算出数十GB
  Future<int> estimateRegionSize(DemBounds bounds) async {
    const double fullChinaMinLat = 18.0,
        fullChinaMaxLat = 54.0,
        fullChinaMinLon = 73.0,
        fullChinaMaxLon = 135.0;
    final bool isFullChina = bounds.minLat <= fullChinaMinLat + 1 &&
        bounds.maxLat >= fullChinaMaxLat - 1 &&
        bounds.minLon <= fullChinaMinLon + 1 &&
        bounds.maxLon >= fullChinaMaxLon - 1;
    if (isFullChina) {
      const int typicalFullChinaBytes = 400 * 1024 * 1024;
      debugPrint(
          '📊 [DEM下载] 全国范围，使用典型单文件估算: ${(typicalFullChinaBytes / 1024 / 1024).toStringAsFixed(0)} MB');
      return typicalFullChinaBytes;
    }
    const pixelsPerDegree = 3700.0;
    final widthPixels = bounds.width * pixelsPerDegree;
    final heightPixels = bounds.height * pixelsPerDegree;
    final totalPixels = widthPixels * heightPixels;
    const bytesPerPixel = 2;
    final estimatedSize = (totalPixels * bytesPerPixel).round();
    debugPrint(
        '📊 [DEM下载] 区域大小估算: ${(estimatedSize / 1024 / 1024).toStringAsFixed(2)} MB');
    return estimatedSize;
  }
}
