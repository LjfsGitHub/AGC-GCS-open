import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_config.dart';
import '../config/app_version.dart';
import '../models/app_update_info.dart';
import 'update_service_android.dart';
import 'update_service_ios.dart';
import 'update_service_windows.dart';
import '../utils/app_text.dart';

/// Apply更新服务
class UpdateService {
  static final UpdateService _instance = UpdateService._internal();
  factory UpdateService() => _instance;
  UpdateService._internal();

  final Dio _dio = Dio();
  PackageInfo? _packageInfo;
  DateTime? _lastCheckTime;
  AppUpdateInfo? _cachedUpdateInfo;

  /// 最近一次下载/安装失败的具体原因，供界面展示
  String? lastErrorMessage;

  /// 初始化服务
  Future<void> init() async {
    try {
      final fromPlatform = await PackageInfo.fromPlatform();
      // 展示/更新比对以 [AppVersion] 为准，与 pubspec 一致；Windows PE 资源偶发未随构建刷新。
      _packageInfo = PackageInfo(
        appName: fromPlatform.appName,
        packageName: fromPlatform.packageName,
        version: AppVersion.version,
        buildNumber: AppVersion.buildNumber,
        buildSignature: fromPlatform.buildSignature,
        installerStore: fromPlatform.installerStore,
        installTime: fromPlatform.installTime,
        updateTime: fromPlatform.updateTime,
      );
    } catch (e) {
      debugPrint('获取Apply信息失败: $e');
    }
  }

  /// 获取当前Apply版本信息
  Future<PackageInfo?> getCurrentVersion() async {
    if (_packageInfo == null) {
      await init();
    }
    return _packageInfo;
  }

  /// 检查是否有新版本
  /// 返回更新信息，如果没有新版本则返回null
  /// 直接访问UpdateInfo.json文件，读取version字段与当前版本比较
  Future<AppUpdateInfo?> checkForUpdate({bool forceCheck = false}) async {
    try {
      // 检查是否启用自动更新检查
      if (!AppConfig.enableAutoUpdateCheck && !forceCheck) {
        return null;
      }

      // 获取当前版本
      final packageInfo = await getCurrentVersion();
      if (packageInfo == null) {
        debugPrint('无法获取当前版本信息');
        return null;
      }

      final currentVersion = packageInfo.version.trim();
      final currentBuildNumber =
          int.tryParse(packageInfo.buildNumber.trim()) ?? 0;
      final platform = _getPlatform();

      // 获取当前平台的UpdateInfo.json URL
      final updateInfoUrl = AppConfig.getUpdateInfoUrl(platform);
      debugPrint('检查更新: 访问 $updateInfoUrl');

      // 访问UpdateInfo.json文件（禁止缓存，避免 CDN/代理返回旧 JSON 导致「已最新仍提示更新」）
      final response = await _dio
          .get(
            updateInfoUrl,
            options: Options(
              headers: {
                'Content-Type': 'application/json',
                'Accept': 'application/json',
                'Cache-Control': 'no-cache',
                'Pragma': 'no-cache',
              },
            ),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200 && response.data != null) {
        final jsonData = response.data as Map<String, dynamic>;

        final latestVersionRaw = _readVersionStringFromJson(jsonData);
        if (latestVersionRaw == null || latestVersionRaw.isEmpty) {
          debugPrint('UpdateInfo.json中缺少version字段');
          return null;
        }
        final latestVersion = latestVersionRaw.trim();

        // 检查版本是否有更新
        final hasVersionUpdate = _isNewerVersion(latestVersion, currentVersion);

        if (hasVersionUpdate) {
          // buildNumber 在部分服务端/手工 JSON 中可能是字符串或 double，不能强转 int?
          final latestBuildNumber =
              _readBuildNumberFromJson(jsonData['buildNumber']);
          // 将UpdateInfo.json格式转换为AppUpdateInfo格式
          final updateInfo = _convertToAppUpdateInfo(
              jsonData, platform, latestVersion, latestBuildNumber);

          _cachedUpdateInfo = updateInfo;
          _lastCheckTime = DateTime.now();
          await _saveLastCheckTime();
          debugPrint(
              '发现新版本: 本地 $currentVersion (build $currentBuildNumber) -> 服务端 $latestVersion (build $latestBuildNumber)');
          return updateInfo;
        } else {
          debugPrint(
              '当前已是最新版本: $currentVersion (build $currentBuildNumber), 服务端 $latestVersion');
        }
      }

      _lastCheckTime = DateTime.now();
      await _saveLastCheckTime();
      _cachedUpdateInfo = null;
      return null;
    } catch (e) {
      debugPrint('检查更新失败: $e');
      return null;
    }
  }

  /// 将UpdateInfo.json格式转换为AppUpdateInfo格式
  AppUpdateInfo _convertToAppUpdateInfo(
    Map<String, dynamic> jsonData,
    String platform,
    String version,
    int buildNumber,
  ) {
    // 获取下载URL
    var downloadUrl = jsonData['downloadUrl'] as String?;

    // 构建downloadUrls Map
    final downloadUrls = <String, String>{};
    if (downloadUrl != null && downloadUrl.isNotEmpty) {
      // 检查URL末尾是否缺少文件扩展名，如果缺少则自动添加
      // 获取URL路径部分的最后一个文件名
      final urlPath = downloadUrl.split('?').first; // 移除查询参数
      final fileName = urlPath.split('/').last;

      // 如果文件名不包含点（没有扩展名），或者以点结尾，则添加扩展名
      if (!fileName.contains('.') || fileName.endsWith('.')) {
        // 根据平台添加对应的文件扩展名
        switch (platform) {
          case 'android':
            downloadUrl = '$downloadUrl.apk';
            break;
          case 'windows':
            downloadUrl = '$downloadUrl.exe';
            break;
          case 'ios':
            downloadUrl = '$downloadUrl.ipa';
            break;
        }
      }
      downloadUrls[platform] = downloadUrl;
    } else {
      // 如果JSON中没有downloadUrl，根据平台和版本号构建
      final baseUrl = 'https://download.example.com/AGC';
      switch (platform) {
        case 'android':
          downloadUrls[platform] = '$baseUrl/Android/AGC_$version.apk';
          break;
        case 'windows':
          downloadUrls[platform] = '$baseUrl/Windows/AGC_$version.exe';
          break;
        case 'ios':
          downloadUrls[platform] = '$baseUrl/IOS/AGC_$version.ipa';
          break;
        default:
          downloadUrls[platform] = '$baseUrl/Android/AGC_$version.apk';
      }
    }

    // 获取更新内容
    final updateContent = (jsonData['updateContent'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [];

    // 获取文件大小（服务端可能是 int 或 JSON number）
    final fileSize = (jsonData['fileSize'] as num?)?.toInt();
    final fileSizes = fileSize != null ? {platform: fileSize} : null;

    // Android 增量更新：补丁 URL、源版本、补丁大小
    final patchUrl = jsonData['patchUrl'] as String?;
    final patchFromVersion = jsonData['patchFromVersion'] as String?;
    final patchSize = (jsonData['patchSize'] as num?)?.toInt();

    return AppUpdateInfo(
      latestVersion: version,
      buildNumber: buildNumber,
      downloadUrls: downloadUrls,
      updateContent: updateContent,
      isForced: jsonData['isForced'] as bool? ?? false,
      minSupportedVersion: jsonData['minSupportedVersion'] as String?,
      releaseDate: jsonData['releaseDate'] as String?,
      fileSizes: fileSizes,
      patchUrl: patchUrl,
      patchFromVersion: patchFromVersion,
      patchSize: patchSize,
    );
  }

  /// 下载并安装更新
  /// [onProgress] 下载进度回调 (0.0 - 1.0)
  Future<bool> downloadAndInstall(
    AppUpdateInfo updateInfo, {
    Function(double progress)? onProgress,
  }) async {
    lastErrorMessage = null;
    try {
      final platform = _getPlatform();
      final packageInfo = await getCurrentVersion();

      // Android：若服务端提供补丁且当前版本匹配，优先走增量更新
      if (platform == 'android' &&
          packageInfo != null &&
          updateInfo.canUsePatch(platform, packageInfo.version)) {
        final ok = await UpdateServiceAndroid().downloadAndInstallWithPatch(
          updateInfo: updateInfo,
          currentVersion: packageInfo.version,
          onProgress: onProgress,
        );
        if (ok) return true;
        debugPrint('增量更新失败，回退为全量下载');
      }

      final downloadUrl = updateInfo.getDownloadUrl(platform);
      if (downloadUrl == null || downloadUrl.isEmpty) {
        lastErrorMessage = '当前平台($platform)没有可用的下载链接';
        debugPrint('当前平台($platform)没有可用的下载链接');
        return false;
      }

      final expectedFileSize = updateInfo.getFileSize(platform);

      // 根据平台调用相应的下载和安装方法
      switch (platform) {
        case 'android':
          final androidService = UpdateServiceAndroid();
          final ok = await androidService.downloadAndInstall(
            downloadUrl,
            expectedFileSize: expectedFileSize,
            onProgress: onProgress,
          );
          if (!ok) lastErrorMessage = androidService.lastErrorMessage;
          return ok;
        case 'ios':
          return await UpdateServiceIOS().downloadAndInstall(
            downloadUrl,
            onProgress: onProgress,
          );
        case 'windows':
          return await UpdateServiceWindows().downloadAndInstall(
            downloadUrl,
            expectedFileSize: expectedFileSize,
            onProgress: onProgress,
          );
        default:
          lastErrorMessage = '不支持的平台: $platform';
          debugPrint('不支持的平台: $platform');
          return false;
      }
    } catch (e) {
      lastErrorMessage = '下载和安装更新失败: $e';
      debugPrint('下载和安装更新失败: $e');
      return false;
    }
  }

  /// 从 UpdateInfo JSON 读取 [version]（兼容 String / num）。
  String? _readVersionStringFromJson(Map<String, dynamic> json) {
    final v = json['version'];
    if (v == null) return null;
    if (v is String) return v;
    return v.toString();
  }

  /// 从 JSON 读取 [buildNumber]（兼容 int / num / String），非法则返回 0。
  int _readBuildNumberFromJson(dynamic raw) {
    if (raw == null) return 0;
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim()) ?? 0;
    return int.tryParse(raw.toString().trim()) ?? 0;
  }

  /// 比较版本号
  /// 返回true表示newVersion比currentVersion新
  bool _isNewerVersion(String newVersion, String currentVersion) {
    try {
      final nv = newVersion.trim();
      final cv = currentVersion.trim();
      if (nv.isEmpty || cv.isEmpty) return false;

      final newParts =
          nv.split('.').map((e) => int.tryParse(e.trim()) ?? 0).toList();
      final currentParts =
          cv.split('.').map((e) => int.tryParse(e.trim()) ?? 0).toList();

      // 补齐长度
      while (newParts.length < currentParts.length) {
        newParts.add(0);
      }
      while (currentParts.length < newParts.length) {
        currentParts.add(0);
      }

      for (int i = 0; i < newParts.length; i++) {
        if (newParts[i] > currentParts[i]) {
          return true;
        } else if (newParts[i] < currentParts[i]) {
          return false;
        }
      }

      return false; // 版本相同
    } catch (e) {
      debugPrint('版本号比较失败: $e');
      return false;
    }
  }

  /// 获取当前平台标识
  String _getPlatform() {
    if (Platform.isAndroid) {
      return 'android';
    } else if (Platform.isIOS) {
      return 'ios';
    } else if (Platform.isWindows) {
      return 'windows';
    } else if (Platform.isLinux) {
      return 'linux';
    } else if (Platform.isMacOS) {
      return 'macos';
    }
    return 'unknown';
  }

  /// 判断是否应该检查更新
  /// 现在改为每次启动都检查，不再使用时间间隔限制
  @Deprecated('不再使用时间间隔限制，每次启动都检查')
  bool _shouldCheckForUpdate() {
    // 已废弃：现在每次启动都检查更新
    return true;
  }

  /// 保存最后检查时间
  Future<void> _saveLastCheckTime() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'last_update_check_time',
        _lastCheckTime?.toIso8601String() ?? '',
      );
    } catch (e) {
      debugPrint('保存最后检查时间失败: $e');
    }
  }

  /// 加载最后检查时间
  Future<void> loadLastCheckTime() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final timeString = prefs.getString('last_update_check_time');
      if (timeString != null && timeString.isNotEmpty) {
        _lastCheckTime = DateTime.parse(timeString);
      }
    } catch (e) {
      debugPrint('加载最后检查时间失败: $e');
    }
  }
}
