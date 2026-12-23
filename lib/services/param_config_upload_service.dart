import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../config/app_config.dart';
import '../firmware/firmware_plugin_registry.dart';
import '../protocol/mavlink_command_builder.dart';
import '../models/frame_parameter_config.dart';
import '../utils/vehicle_type_detector.dart';
import 'storage_service.dart';
import '../utils/app_text.dart';

/// 在后台 isolate 中 utf8 解码 + jsonDecode（供 compute 使用），避免大 JSON 阻塞 UI isolate。
Map<String, dynamic> _decodeJsonUtf8Map(List<int> bytes) =>
    jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;

/// 配置元数据 JSON 解码：小体积直接解析（避免 isolate 开销），大体积放后台 isolate。
/// "全部"分类会聚合大量配置，逐项解码若全在 UI isolate 易累积卡顿。
Future<Map<String, dynamic>> _decodeConfigMetaBytes(List<int> bytes) async {
  const int kInlineThreshold = 16 * 1024;
  if (bytes.length < kInlineThreshold) {
    return jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  }
  return compute(_decodeJsonUtf8Map, bytes);
}

/// 有限并发地映射列表；单项失败被跳过，其余结果照常返回。
///
/// 配置分享目录有近百个元数据 JSON，串行请求在弱网下要 16–32 秒、
/// 任意一个超时就会让整个列表清空。这里改成并发 + 部分成功保留。
/// Dart 事件循环下 `cursor++` 在 await 之前，worker 之间不会取到同一项。
Future<List<T>> mapWithConcurrency<T, E>(
  List<E> items,
  Future<T?> Function(E item) action, {
  int concurrency = 6,
}) async {
  if (items.isEmpty) return <T>[];
  final results = <T>[];
  var cursor = 0;
  final workerCount = concurrency < items.length ? concurrency : items.length;

  Future<void> worker() async {
    while (true) {
      final index = cursor++;
      if (index >= items.length) return;
      try {
        final value = await action(items[index]);
        if (value != null) results.add(value);
      } catch (_) {
        // 单项失败不影响其它项：宁可少几条，也不要整页空白。
      }
    }
  }

  await Future.wait(List.generate(workerCount, (_) => worker()));
  return results;
}

/// 上传速率超限时抛出
class ParamConfigUploadRateLimitedException implements Exception {
  ParamConfigUploadRateLimitedException();
}

/// 列出/下载配置目录失败（含 HTTP 401/404 等），避免静默返回空列表误导 UI。
class ParamConfigListException implements Exception {
  final int? statusCode;
  final String message;

  ParamConfigListException({this.statusCode, required this.message});

  @override
  String toString() => message;
}

/// 最近一次全量配置列表加载的完整性统计。
///
/// 以前目录/元数据失败会被 [mapWithConcurrency] 静默吞掉，UI 只能看到「少了
/// 几条」却没有任何提示。现在把失败数带出来，由 UI 明确告知「N 项加载失败」。
class ParamConfigLoadStats {
  const ParamConfigLoadStats({
    this.totalDirs = 0,
    this.failedDirs = 0,
    this.failedMetadata = 0,
    this.usedCacheFallback = false,
    this.fromCache = false,
    this.at,
  });

  /// 参与拉取的子分类目录总数
  final int totalDirs;

  /// 目录列举失败的子分类数（整类配置都会缺）
  final int failedDirs;

  /// 元数据 JSON 读取失败的条目数（单条配置缺失）
  final int failedMetadata;

  /// 是否因根目录读取失败而整体沿用上次缓存
  final bool usedCacheFallback;

  /// 本次结果是否直接来自 5 分钟缓存（未真正请求服务器）
  final bool fromCache;

  final DateTime? at;

  int get failures => failedDirs + failedMetadata;

  bool get isPartial => failures > 0;

  @override
  String toString() =>
      'ParamConfigLoadStats(dirs=$totalDirs, failedDirs=$failedDirs, '
      'failedMetadata=$failedMetadata, cacheFallback=$usedCacheFallback, '
      'fromCache=$fromCache)';
}

/// Parameter configuration云端分享服务
/// 使用后端 /config 接口上传/下载Parameter configuration。
/// 配置模块登录使用 POST /config/auth/login，与用户登录的 POST /auth/login 为不同接口，均在同一服务器。
class ParamConfigUploadService {
  static String get _apiBase => '${AppConfig.baseUrl}/config';
  static const Duration _timeout = Duration(seconds: 30);
  static const int _kDirectoryConcurrency = 4;
  static const int _kMetadataConcurrency = 6;
  static const Duration _allConfigsCacheTtl = Duration(minutes: 5);

  /// 全量配置列表缓存：弱网或服务端抖动时优先用上次成功结果兜底。
  /// 只有「完整成功」的加载才会写入缓存，残缺结果不落缓存（见 listAllConfigs）。
  List<ParamConfigInfo>? _allConfigsCache;
  DateTime? _allConfigsCacheAt;

  ParamConfigLoadStats _lastLoadStats = const ParamConfigLoadStats();

  /// 最近一次 listAllConfigs 的完整性统计，供 UI 显示失败条数与重试入口。
  ParamConfigLoadStats get lastLoadStats => _lastLoadStats;

  /// 上传/删除配置后调用，避免论坛列表还显示旧缓存。
  void invalidateAllConfigsCache() {
    _allConfigsCache = null;
    _allConfigsCacheAt = null;
  }

  /// 速率限制：时间窗口内允许的最大完整配置上传次数
  static const int _maxUploadsPerWindow = 3;
  static const Duration _rateLimitWindow = Duration(seconds: 60);

  final List<DateTime> _uploadConfigTimestamps = [];

  final Dio _dio = Dio(BaseOptions(
    connectTimeout: _timeout,
    receiveTimeout: _timeout,
    sendTimeout: _timeout,
  ));

  /// 逻辑路径各段 URL 编码（与 GET /config/resources、/config/raw 一致）
  static String encodeRelativePath(String path) =>
      path.split('/').map((s) => Uri.encodeComponent(s)).join('/');

  /// App-Key + 已登录用户 Token（后端二者满足其一即可访问目录）
  Map<String, String> _requestHeaders() {
    final headers = <String, String>{
      'X-AGC-App-Key': AppConfig.paramConfigAppKey,
    };
    final token = StorageService().getToken();
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  /// 根据 VehicleType 和 FrameType 生成上传路径
  /// 返回如 "AET/Config/固定翼/单发平尾"
  String getUploadPath(VehicleType vehicleType, FrameType? frameType) {
    final base = AppConfig.paramConfigUploadPath;
    final category = _getCategoryDir(vehicleType);
    final subDir = _getSubDir(vehicleType, frameType);
    return '$base/$category/$subDir';
  }

  // 服务器上的目录名是**内部键**，永远用简体中文，绝不随界面语言变化。
  // 之前这里用 AppText.ui()，英文界面会把 '固定翼' 变成 'Fixed-wing'，
  // 拼出服务器上不存在的路径，导致英文界面的客户上传/读取配置失败。
  // 下拉框展示时由 UI 层包 AppText.ui() 翻译，见 quick_settings.dart。
  String _getCategoryDir(VehicleType vehicleType) {
    switch (vehicleType) {
      case VehicleType.plane:
      case VehicleType.vtol:
        return '固定翼';
      case VehicleType.copter:
        return '多旋翼';
      case VehicleType.helicopter:
        return '直升机';
      case VehicleType.rover:
        return '地面车辆';
      case VehicleType.boat:
        return '船';
      case VehicleType.unknown:
        return '通用';
    }
  }

  String _getSubDir(VehicleType vehicleType, FrameType? frameType) {
    if (frameType != null &&
        (vehicleType == VehicleType.plane || vehicleType == VehicleType.vtol)) {
      return frameType.name;
    }
    return '通用';
  }

  /// 根据 VehicleType 获取该大类下的机型/子目录列表（与服务器目录一致）。
  /// 返回的是**服务器目录名**，展示前需自行翻译。
  /// 多旋翼与 [CopterFrameType] 一致（ArduPilot FRAME_CLASS / FRAME_TYPE）
  List<String> getSubDirsForCategory(VehicleType vehicleType) {
    switch (vehicleType) {
      case VehicleType.plane:
      case VehicleType.vtol:
        return [
          '单发平尾',
          '单发V尾',
          '单发飞翼',
          '双发平尾',
          '双发V尾',
          'Y3垂起(平尾)',
          'Y3垂起(V尾)',
          '4+1垂起',
          '4+2倾转',
          '两轴倾转',
        ];
      case VehicleType.copter:
        return [
          ...CopterFrameType.values.map((e) => e.name),
          '通用',
        ];
      case VehicleType.helicopter:
        return ['传统单旋翼', '共轴双旋翼'];
      case VehicleType.rover:
      case VehicleType.boat:
        return ['车', '船'];
      case VehicleType.unknown:
        return ['通用'];
    }
  }

  /// 使用指定子目录名生成上传路径（用于上传时用户选择的机型）
  String getUploadPathWithSubDir(VehicleType vehicleType, String subDir) {
    final base = AppConfig.paramConfigUploadPath;
    final category = _getCategoryDir(vehicleType);
    return '$base/$category/$subDir';
  }

  /// 获取当前机型大类路径（用于下载时先列子分类），如 AET/Config/固定翼
  String getCategoryPath(VehicleType vehicleType) {
    final base = AppConfig.paramConfigUploadPath;
    final category = _getCategoryDir(vehicleType);
    return '$base/$category';
  }

  /// 车/船（ArduRover）固件下载网络配置时使用的云目录大类。
  /// 与上传时 `车`、`船` 子目录一致，统一在「地面车辆」下，不因当前识别为车或船而改变。
  String getRoverBoatDownloadCategoryPath() {
    final base = AppConfig.paramConfigUploadPath;
    return '$base/地面车辆';
  }

  /// 上传文件
  Future<bool> uploadFile(String path, List<int> data,
      {String? contentType}) async {
    try {
      final response = await _dio.post<dynamic>(
        '$_apiBase/resources/$path?override=true',
        data: data,
        options: Options(
          headers: {
            'Content-Type': contentType ?? 'application/octet-stream',
            ..._requestHeaders(),
          },
        ),
      );
      final ok = response.statusCode == 200 || response.statusCode == 201;
      if (ok) invalidateAllConfigsCache();
      return ok;
    } catch (e) {
      debugPrint('❌ [ParamConfigUpload] 上传失败 $path: $e');
      return false;
    }
  }

  /// 删除文件（用于回滚或清理孤立文件）
  Future<bool> _deleteFile(String path) async {
    try {
      final encodedPath =
          path.split('/').map((s) => Uri.encodeComponent(s)).join('/');
      final response = await _dio.delete<dynamic>(
        '$_apiBase/resources/$encodedPath',
        options: Options(headers: _requestHeaders()),
      );
      final ok = response.statusCode == 200 || response.statusCode == 204;
      if (ok) invalidateAllConfigsCache();
      return ok;
    } catch (e) {
      debugPrint('❌ [ParamConfigUpload] 删除失败 $path: $e');
      return false;
    }
  }

  /// 检查速率限制，超限返回 false
  bool _checkRateLimit() {
    final now = DateTime.now();
    final cutoff = now.subtract(_rateLimitWindow);
    _uploadConfigTimestamps.removeWhere((t) => t.isBefore(cutoff));
    if (_uploadConfigTimestamps.length >= _maxUploadsPerWindow) {
      return false;
    }
    return true;
  }

  /// 上传Parameter configuration（含速率限制与 .param+.json 原子性校验）
  /// 必须同时成功上传 .param 和 .json，否则不提交
  Future<bool> uploadConfig({
    required String baseName,
    required String paramContent,
    required Map<String, dynamic> metaJson,
    required String uploadPath,
    List<int>? imageBytes,
    String? imageExt,
  }) async {
    if (FirmwarePluginRegistry.isPx4) {
      debugPrint('ℹ️ [ParamConfigUpload] PX4 跳过专用参数包上传（请用 SYS_AUTOSTART / 全部参数）。');
      return false;
    }
    if (!_checkRateLimit()) {
      debugPrint(
          '❌ [ParamConfigUpload] 速率限制：${_maxUploadsPerWindow} 次/${_rateLimitWindow.inSeconds}秒');
      throw ParamConfigUploadRateLimitedException();
    }
    final path = uploadPath.startsWith('AET')
        ? uploadPath
        : '${AppConfig.paramConfigUploadPath}/$uploadPath';
    final paramPath = '$path/$baseName.param';
    final jsonPath = '$path/$baseName.json';

    final meta = Map<String, dynamic>.from(metaJson);
    meta['paramFileName'] = '$baseName.param';
    if (imageBytes != null && imageBytes.isNotEmpty) {
      meta['imageFileName'] = '$baseName.$imageExt';
    }

    final paramOk = await uploadFile(paramPath, utf8.encode(paramContent),
        contentType: 'text/plain');
    if (!paramOk) return false;

    final jsonOk = await uploadFile(jsonPath, utf8.encode(jsonEncode(meta)),
        contentType: 'application/json');
    if (!jsonOk) {
      await _deleteFile(paramPath);
      debugPrint('❌ [ParamConfigUpload] JSON 上传失败，已回滚 .param 文件');
      return false;
    }

    _uploadConfigTimestamps.add(DateTime.now());

    if (imageBytes != null && imageBytes.isNotEmpty) {
      final imgPath = '$path/$baseName.$imageExt';
      await uploadFile(imgPath, imageBytes,
          contentType: 'image/${imageExt == 'png' ? 'png' : 'jpeg'}');
    }
    return true;
  }

  /// 下载文件
  Future<List<int>?> downloadFile(String path) async {
    try {
      final encoded = encodeRelativePath(path);
      final response = await _dio.get<List<int>>(
        '$_apiBase/raw/$encoded',
        options: Options(
          responseType: ResponseType.bytes,
          headers: _requestHeaders(),
        ),
      );
      if (response.statusCode == 200 && response.data != null) {
        return response.data;
      }
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      // 后端 /config/raw/*.param 必须登录（App-Key 只能读目录和 json/图片）。
      // 以前这里静默返回 null，未登录客户点「下载配置」只看到「没反应」，
      // 现在把 401/403 抛出去，UI 才能明确提示先登录。
      if (code == 401 || code == 403) {
        throw ParamConfigListException(
          statusCode: code,
          message: AppText.tr(
            '请先登录 AGC 客户端后再下载配置文件',
            'Please sign in to AGC before downloading config files',
          ),
        );
      }
      debugPrint('❌ [ParamConfigUpload] 下载失败 $path: $e');
    } catch (e) {
      debugPrint('❌ [ParamConfigUpload] 下载失败 $path: $e');
    }
    return null;
  }

  /// 列出目录下的文件（GET resources 返回 JSON）
  Future<List<FileBrowserItem>> listDirectory(String path) async {
    try {
      final encodedPath = encodeRelativePath(path);
      final response = await _dio.get<dynamic>(
        '$_apiBase/resources/$encodedPath',
        options: Options(headers: _requestHeaders()),
      );
      if (response.statusCode != 200) {
        throw ParamConfigListException(
          statusCode: response.statusCode,
          message: AppText.tr('列出目录失败 (${response.statusCode})', 'Failed to list directory (${response.statusCode})'),
        );
      }
      final data = response.data;
      final items = <FileBrowserItem>[];
      List? list;
      if (data is List) {
        list = data;
      } else if (data is Map) {
        list = data['items'] ?? data['files'] ?? data['children'] as List?;
      }
      list ??= [];
      if (list is List) {
        for (final item in list) {
          if (item is Map) {
            final name =
                item['name'] ?? item['path']?.toString().split('/').last;
            if (name != null) {
              items.add(FileBrowserItem(
                name: name.toString(),
                path: item['path']?.toString() ?? '$path/$name',
                size: (item['size'] as num?)?.toInt() ?? 0,
                isDir: item['isDir'] == true || item['is_dir'] == true,
              ));
            }
          }
        }
      }
      return items;
    } on ParamConfigListException {
      rethrow;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      String message = e.message ?? AppText.ui('网络错误');
      final data = e.response?.data;
      if (data is Map && data['message'] != null) {
        message = data['message'].toString();
      }
      debugPrint('❌ [ParamConfigUpload] 列出目录失败 $path: $e');
      throw ParamConfigListException(statusCode: status, message: message);
    } catch (e) {
      debugPrint('❌ [ParamConfigUpload] 列出目录失败 $path: $e');
      throw ParamConfigListException(message: e.toString());
    }
  }

  /// 列出某路径下的子目录名（供分类选择第一屏用）
  /// [categoryPath] 如 AET/Config/固定翼，返回 ['单发平尾', '双发平尾', ...]
  Future<List<String>> listSubDirNames(String categoryPath) async {
    final items = await listDirectory(categoryPath);
    final dirs = items.where((i) => i.isDir).map((i) => i.name).toList();
    dirs.sort();
    return dirs;
  }

  /// 列出某子分类路径下的配置（供第二屏卡片列表用）
  /// [subCategoryPath] 如 AET/Config/固定翼/单发平尾
  Future<List<ParamConfigInfo>> listConfigsInPath(
      String subCategoryPath, {void Function()? onItemFailure}) async {
    final path = subCategoryPath;
    final subDir = path.split('/').last;
    final items = await listDirectory(path);
    final pairs = <({String baseName, String jsonName})>[];
    for (final pf in items) {
      if (pf.isDir || !pf.name.endsWith('.param')) continue;
      final baseName = pf.name.replaceFirst(RegExp(r'\.param$'), '');
      final jsonName = '$baseName.json';
      if (items.any((i) => !i.isDir && i.name == jsonName)) {
        pairs.add((baseName: baseName, jsonName: jsonName));
      }
    }

    // 并发下元数据 JSON：单个失败只丢这一条，不再拖垮整个目录。
    final results =
        await mapWithConcurrency<ParamConfigInfo,
            ({String baseName, String jsonName})>(
      pairs,
      (pair) async {
        List<int>? jsonBytes;
        try {
          jsonBytes = await downloadFile('$path/${pair.jsonName}');
        } catch (_) {
          onItemFailure?.call();
          return null;
        }
        if (jsonBytes == null) {
          onItemFailure?.call();
          return null;
        }
        try {
          final meta = await _decodeConfigMetaBytes(jsonBytes);
          final imageFileName = meta['imageFileName'] as String?;
          return ParamConfigInfo(
            baseName: pair.baseName,
            subDir: subDir,
            fullPath: path,
            meta: meta,
            imagePath:
                imageFileName != null ? '$path/$imageFileName' : null,
          );
        } catch (_) {
          onItemFailure?.call();
          return null;
        }
      },
      concurrency: _kMetadataConcurrency,
    );
    results.sort((a, b) {
      final tA = a.meta['uploadTime'] as String? ?? '';
      final tB = b.meta['uploadTime'] as String? ?? '';
      return tB.compareTo(tA);
    });
    return results;
  }

  /// 按大类聚合配置列表
  Future<List<ParamConfigInfo>> listConfigsByCategory(
      VehicleType vehicleType) async {
    final base = AppConfig.paramConfigUploadPath;
    final category = _getCategoryDir(vehicleType);
    final paths = getSubDirsForCategory(vehicleType)
        .map((subDir) => '$base/$category/$subDir')
        .toList();
    final groups = await mapWithConcurrency<List<ParamConfigInfo>, String>(
      paths,
      (path) async => await listConfigsInPath(path),
      concurrency: _kDirectoryConcurrency,
    );
    final results = groups.expand((group) => group).toList();
    results.sort((a, b) {
      final tA = a.meta['uploadTime'] as String? ?? '';
      final tB = b.meta['uploadTime'] as String? ?? '';
      return tB.compareTo(tA);
    });
    return results;
  }

  /// 列出云端全部共享配置（AET/Config 下所有大类与子分类）。
  ///
  /// 目录层级由服务器动态返回，不依赖客户端枚举目录名。
  /// 三级并发 + 单项容错 + 5 分钟缓存：弱网下也能拿到「部分成功」的列表；
  /// 顶层失败优先用上次成功结果兜底，不再一失败就整页空白。
  ///
  /// 与旧实现的差别（修「配置分享看起来少了好多」）：
  /// - 目录/元数据失败会计数进 [lastLoadStats]，UI 才能提示「N 项加载失败」；
  /// - 部分失败时用上次完整缓存补齐缺的条目，避免整类配置凭空消失；
  /// - **只有完整成功才写缓存**，残缺结果不再污染 5 分钟缓存。
  Future<List<ParamConfigInfo>> listAllConfigs(
      {bool forceRefresh = false}) async {
    final cached = _allConfigsCache;
    final cacheAt = _allConfigsCacheAt;
    final cacheFresh = cached != null &&
        cacheAt != null &&
        DateTime.now().difference(cacheAt) < _allConfigsCacheTtl;
    if (!forceRefresh && cacheFresh) {
      // 缓存里只会存「完整成功」的列表，命中即代表当前无失败，必须把上次的
      // 失败计数清掉，否则 UI 的「N 项加载失败」提示会一直挂着不消失。
      _lastLoadStats = ParamConfigLoadStats(
        totalDirs: _lastLoadStats.totalDirs,
        fromCache: true,
        at: DateTime.now(),
      );
      return cached;
    }

    final base = AppConfig.paramConfigUploadPath;
    List<FileBrowserItem> topItems;
    try {
      topItems = await listDirectory(base);
    } catch (e) {
      if (cached != null && cached.isNotEmpty) {
        debugPrint(
            '⚠️ [ParamConfigUpload] 根目录读取失败，沿用缓存 ${cached.length} 条: $e');
        _lastLoadStats = ParamConfigLoadStats(
          totalDirs: 0,
          failedDirs: 1,
          usedCacheFallback: true,
          at: DateTime.now(),
        );
        return cached;
      }
      rethrow;
    }
    final categories =
        topItems.where((i) => i.isDir).map((i) => i.name).toList()..sort();

    var failedDirs = 0;
    final subGroups = await mapWithConcurrency<List<String>, String>(
      categories,
      (category) async {
        try {
          final items = await listDirectory('$base/$category');
          return items
              .where((i) => i.isDir)
              .map((i) => '$base/$category/${i.name}')
              .toList();
        } catch (e) {
          failedDirs++;
          debugPrint('⚠️ [ParamConfigUpload] 大类目录读取失败 $category: $e');
          return null;
        }
      },
      concurrency: _kDirectoryConcurrency,
    );
    final subPaths = subGroups.expand((group) => group).toList()..sort();

    var failedMetadata = 0;
    final configGroups =
        await mapWithConcurrency<List<ParamConfigInfo>, String>(
      subPaths,
      (path) async {
        try {
          return await listConfigsInPath(
            path,
            onItemFailure: () => failedMetadata++,
          );
        } catch (e) {
          failedDirs++;
          debugPrint('⚠️ [ParamConfigUpload] 子分类目录读取失败 $path: $e');
          return null;
        }
      },
      concurrency: _kDirectoryConcurrency,
    );
    final results = configGroups.expand((group) => group).toList();

    final partial = failedDirs > 0 || failedMetadata > 0;

    if (results.isEmpty && subPaths.isNotEmpty) {
      if (cached != null && cached.isNotEmpty) {
        debugPrint(
            '⚠️ [ParamConfigUpload] 元数据全部读取失败，沿用缓存 ${cached.length} 条');
        _lastLoadStats = ParamConfigLoadStats(
          totalDirs: subPaths.length,
          failedDirs: failedDirs > 0 ? failedDirs : subPaths.length,
          failedMetadata: failedMetadata,
          usedCacheFallback: true,
          at: DateTime.now(),
        );
        return cached;
      }
      _lastLoadStats = ParamConfigLoadStats(
        totalDirs: subPaths.length,
        failedDirs: failedDirs > 0 ? failedDirs : subPaths.length,
        failedMetadata: failedMetadata,
        at: DateTime.now(),
      );
      throw ParamConfigListException(
        message: AppText.tr(
          '配置元数据读取失败，请检查网络后重试',
          'Failed to read config metadata, check your connection',
        ),
      );
    }

    // 部分失败：拿上次完整缓存补位，缺的条目至少还能看到（最多 5 分钟陈旧）。
    var merged = results;
    if (partial && cached != null && cached.isNotEmpty) {
      final freshKeys = results.map((c) => c.configKey).toSet();
      final fill = cached.where((c) => !freshKeys.contains(c.configKey)).toList();
      if (fill.isNotEmpty) {
        merged = [...results, ...fill];
      }
    }

    merged.sort((a, b) => b.uploadTime.compareTo(a.uploadTime));

    if (!partial) {
      _allConfigsCache = merged;
      _allConfigsCacheAt = DateTime.now();
    }
    _lastLoadStats = ParamConfigLoadStats(
      totalDirs: subPaths.length,
      failedDirs: failedDirs,
      failedMetadata: failedMetadata,
      at: DateTime.now(),
    );
    debugPrint(
        '📥 [ParamConfigUpload] listAllConfigs: ${merged.length} 条'
        '（新增 ${results.length}，缓存补位 ${merged.length - results.length}，'
        '失败目录 $failedDirs，失败元数据 $failedMetadata）');
    return merged;
  }

  /// 下载参数文件内容
  Future<String?> downloadParamContent(String fullPath, String baseName) async {
    final bytes = await downloadFile('$fullPath/$baseName.param');
    if (bytes != null) {
      return utf8.decode(bytes);
    }
    return null;
  }

  /// 将指定配置的 JSON 中的下载次数 +1 并回写服务器（用户每下载一次调用）
  Future<void> incrementDownloadCount(ParamConfigInfo info) async {
    final jsonPath = '${info.fullPath}/${info.baseName}.json';
    final bytes = await downloadFile(jsonPath);
    if (bytes == null) return;
    try {
      final meta = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      final current = meta['downloadCount'];
      final next = (current is int
              ? current
              : (current is num ? (current as num).toInt() : 0)) +
          1;
      meta['downloadCount'] = next;
      await uploadFile(jsonPath, utf8.encode(jsonEncode(meta)),
          contentType: 'application/json');
    } catch (e) {
      debugPrint('❌ [ParamConfigUpload] incrementDownloadCount failed: $e');
    }
  }

  /// 解析 .param 内容，得到参数总数与分类统计（上传时写入 JSON）
  /// 分类与 parameter_settings 备份版一致，展示名：舵机参数、串口配置、导航参数、电池管理、遥控器、其他参数
  static ({int total, Map<String, int> categoryCounts})
      parseParamContentForMeta(String paramContent) {
    final counts = <String, int>{
      '舵机参数': 0,
      '串口配置': 0,
      '导航参数': 0,
      '电池管理': 0,
      '遥控器': 0,
      '其他参数': 0,
    };
    int total = 0;
    for (final line in paramContent.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
      final comma = trimmed.indexOf(',');
      if (comma <= 0) continue;
      final name = trimmed.substring(0, comma).trim();
      final valueStr = trimmed.substring(comma + 1).trim();
      if (double.tryParse(valueStr) == null) continue;
      total++;
      final cat = _paramNameToCategory(name);
      counts[cat] = (counts[cat] ?? 0) + 1;
    }
    return (total: total, categoryCounts: counts);
  }

  /// 参数名前缀 -> 展示类目（长前缀优先），供外部按分类展示参数使用
  static String paramNameToCategory(String name) {
    return _paramNameToCategory(name);
  }

  static String _paramNameToCategory(String name) {
    const rcLong = [
      'RC16',
      'RC15',
      'RC14',
      'RC13',
      'RC12',
      'RC11',
      'RC10',
      'RC9',
      'RC8',
      'RC7',
      'RC6',
      'RC5',
      'RC4',
      'RC3',
      'RC2',
      'RC1'
    ];
    if (name.startsWith('SERVO')) return AppText.ui('舵机参数');
    if (name.startsWith('SERIAL')) return AppText.ui('串口配置');
    for (final p in rcLong) {
      if (name.startsWith(p)) return AppText.ui('遥控器');
    }
    if (name.startsWith('RC')) return AppText.ui('遥控器');
    if (name.startsWith('BATT') || name.startsWith('BAT')) return AppText.ui('电池管理');
    const navPrefixes = [
      'WPNAV',
      'SMART_RTL',
      'PRECLAND',
      'LAND',
      'RTL',
      'NAV',
      'WP',
      'LOIT',
      'CRUISE'
    ];
    for (final p in navPrefixes) {
      if (name.startsWith(p)) return AppText.ui('导航参数');
    }
    return AppText.ui('其他参数');
  }
}

class FileBrowserItem {
  final String name;
  final String path;
  final int size;
  final bool isDir;
  FileBrowserItem(
      {required this.name,
      required this.path,
      required this.size,
      required this.isDir});
}

class ParamConfigInfo {
  final String baseName;
  final String subDir;
  final String fullPath;
  final Map<String, dynamic> meta;
  final String? imagePath;
  ParamConfigInfo({
    required this.baseName,
    required this.subDir,
    required this.fullPath,
    required this.meta,
    this.imagePath,
  });
  String get uploader => meta['uploader'] as String? ?? '';

  /// 上传者用户 ID（上传时写入 meta）。
  ///
  /// App Store Guideline 1.2 要求配置分享这类 UGC 也能「屏蔽滥用用户」，
  /// 而屏蔽必须按用户 ID 生效，所以这里把 meta 里的 uploader_id 统一解析出来。
  /// 老配置（写入 uploader_id 之前上传的）没有该字段，返回 0，调用方据此
  /// 只展示「举报」而不展示「屏蔽」。
  int get uploaderId {
    final raw = meta['uploader_id'];
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return int.tryParse(raw?.toString() ?? '') ?? 0;
  }

  String get aircraftModel => meta['aircraftModel'] as String? ?? '';
  String get frameType => meta['frameType'] as String? ?? subDir;
  String get wingspan => meta['wingspan'] as String? ?? '';
  String get description => meta['description'] as String? ?? '';
  String get uploadTime => meta['uploadTime'] as String? ?? '';

  /// 飞控型号（上传时根据固件检测写入，下载列表红框位置显示）
  String get flightControllerModel =>
      meta['flightControllerModel'] as String? ?? '';

  /// 固件版本号（上传时写入，格式如 "V4.6.3 (3fc7011a)"）
  String get firmwareVersion => meta['firmwareVersion'] as String? ?? '';

  /// 参数总数（上传时解析写入 JSON）
  int get paramCount => meta['paramCount'] is int
      ? meta['paramCount'] as int
      : (meta['paramCount'] is num ? (meta['paramCount'] as num).toInt() : 0);

  /// 参数分类统计（上传时解析写入 JSON），展示名 -> 数量
  Map<String, int> get paramCategoryCounts {
    final raw = meta['paramCategoryCounts'];
    if (raw is! Map) return {};
    return raw.map((k, v) =>
        MapEntry(k.toString(), v is int ? v : (v is num ? v.toInt() : 0)));
  }

  /// 下载次数（服务器 JSON 中 downloadCount 字段，无则为 0）
  int get downloadCount => meta['downloadCount'] is int
      ? meta['downloadCount'] as int
      : (meta['downloadCount'] is num
          ? (meta['downloadCount'] as num).toInt()
          : 0);

  /// 论坛配置分享话题唯一键（与后端 forum_config_threads.config_key 一致）
  ///
  /// 后端 `normalizeConfigKey` 会把反斜杠转成 `/` 并去掉末尾斜杠，这里必须完全
  /// 对齐，否则 provider 里 `thread.configKey == config.configKey` 永远不相等，
  /// 详情页点完赞爱心不变红，点赞还会重复建讨论串。
  String get configKey =>
      '${fullPath.replaceAll(r'\', '/').replaceAll(RegExp(r'/+$'), '')}/$baseName';
}
