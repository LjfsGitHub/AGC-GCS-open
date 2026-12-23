import 'dart:async';
import 'dart:io';
import 'package:bsdiff/bsdiff.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:open_file/open_file.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/app_update_info.dart';
import 'crash_log_service.dart';

/// Android平台更新服务（支持全量安装与增量补丁更新）
class UpdateServiceAndroid {
  static const MethodChannel _appUpdateChannel =
      MethodChannel('com.agc.groundcontrol/app_update');

  /// 最近一次失败的具体原因。
  ///
  /// 以前每个分支都只 `return false`，界面上只剩一句「下载或安装失败，请稍后重试」，
  /// 现场无法判断是权限、目录还是拉起安装器出了问题。现在由调用方读取并展示。
  String? lastErrorMessage;

  /// 统一记录失败原因（同时写进崩溃/事件日志，便于「问题反馈」里定位）。
  bool _fail(String message) {
    lastErrorMessage = message;
    debugPrint('❌ [更新] $message');
    try {
      CrashLogService.instance.recordEvent('app_update_failed', message);
    } catch (_) {}
    return false;
  }

  /// Dio 异常转成人能看懂的一句话。
  String _describeDioError(DioException e) {
    final type = switch (e.type) {
      DioExceptionType.connectionTimeout => '连接超时',
      DioExceptionType.sendTimeout => '发送超时',
      DioExceptionType.receiveTimeout => '接收超时',
      DioExceptionType.badCertificate => '证书校验失败',
      DioExceptionType.badResponse => '服务器响应异常',
      DioExceptionType.cancel => '已取消',
      DioExceptionType.connectionError => '网络连接中断',
      DioExceptionType.transformTimeout => '数据处理超时',
      DioExceptionType.unknown => '网络异常',
    };
    final parts = <String>[type];
    final status = e.response?.statusCode;
    if (status != null) parts.add('HTTP $status');
    final msg = e.message?.trim();
    if (msg != null && msg.isNotEmpty) parts.add(msg);
    return parts.join('｜');
  }

  /// 调原生安装器（MainActivity 的 `installApk`）。
  ///
  /// 返回 `null` 表示当前安装包里没有该通道（老版本），调用方回退到 open_file；
  /// 返回 false 时 [lastErrorMessage] 已写好具体原因（权限未开 / 无安装器 / 文件损坏）。
  Future<bool?> _installViaNative(String filePath) async {
    try {
      final ok = await _appUpdateChannel
          .invokeMethod<bool>('installApk', {'path': filePath});
      return ok == true;
    } on MissingPluginException {
      debugPrint('原生安装通道不存在，回退 open_file');
      return null;
    } on PlatformException catch (e) {
      final msg = (e.message ?? '').trim();
      _fail(msg.isNotEmpty ? msg : '拉起安装器失败（${e.code}）');
      return false;
    } catch (e) {
      debugPrint('原生安装异常，回退 open_file: $e');
      return null;
    }
  }

  /// 获取当前安装的 APK 路径（用于增量更新合成）
  Future<String?> getApkPath() async {
    try {
      final String? path =
          await _appUpdateChannel.invokeMethod<String>('getApkPath');
      return path;
    } catch (e) {
      debugPrint('getApkPath 失败: $e');
      return null;
    }
  }

  /// 使用补丁进行增量更新：下载补丁 → 与当前 APK 合成 → 安装
  /// 失败时返回 false，调用方将回退为全量下载。
  Future<bool> downloadAndInstallWithPatch({
    required AppUpdateInfo updateInfo,
    required String currentVersion,
    Function(double progress)? onProgress,
  }) async {
    final patchUrl = updateInfo.patchUrl;
    if (patchUrl == null || patchUrl.isEmpty) return false;

    try {
      final apkPath = await getApkPath();
      if (apkPath == null || apkPath.isEmpty) {
        debugPrint('无法获取当前 APK 路径，无法使用增量更新');
        return false;
      }
      final apkFile = File(apkPath);
      if (!await apkFile.exists()) {
        debugPrint('当前 APK 文件不存在: $apkPath');
        return false;
      }

      final storageOk = await _requestStoragePermission();
      if (!storageOk) {
        debugPrint('未获得存储权限，无法下载补丁');
        return false;
      }

      final downloadDir = await _resolveDownloadDir();
      if (downloadDir == null) {
        debugPrint('无法创建补丁下载目录');
        return false;
      }

      final patchFileName = patchUrl.split('/').last;
      final patchPath =
          '${downloadDir.path}/${patchFileName.endsWith('.patch') ? patchFileName : '$patchFileName.patch'}';
      final patchFile = File(patchPath);
      if (await patchFile.exists()) await patchFile.delete();

      debugPrint('开始下载增量补丁: $patchUrl');
      final dio = Dio();
      await dio.download(
        patchUrl,
        patchPath,
        onReceiveProgress: (received, total) {
          if (total > 0 && onProgress != null) {
            onProgress(received / total);
          }
        },
        options: Options(
          followRedirects: true,
          validateStatus: (status) => status! < 500,
        ),
      );
      if (!await patchFile.exists()) {
        debugPrint('补丁下载failed: 文件不存在');
        return false;
      }

      debugPrint('补丁下载完成，开始合成新 APK');
      onProgress?.call(0.95);
      final oldBytes = await apkFile.readAsBytes();
      final patchBytes = await patchFile.readAsBytes();
      final newApkBytes = bspatch(oldBytes, patchBytes);

      final newApkPath =
          '${downloadDir.path}/AGC_${updateInfo.latestVersion}_patched.apk';
      final newApkFile = File(newApkPath);
      if (await newApkFile.exists()) await newApkFile.delete();
      await newApkFile.writeAsBytes(newApkBytes);
      onProgress?.call(1.0);

      final installOk = await _requestInstallPermission();
      if (!installOk) {
        debugPrint('未获得安装权限');
        return false;
      }
      final result = await OpenFile.open(newApkPath);
      if (result.type == ResultType.done) {
        debugPrint('增量更新安装已启动');
        return true;
      }
      debugPrint('打开合成后的 APK 失败: ${result.message}');
      return false;
    } on Exception catch (e) {
      debugPrint('增量更新失败: $e');
      return false;
    }
  }

  /// 解析一个可写的下载目录。
  ///
  /// Android 10+ 默认走应用私有外部目录（无需任何存储权限），但少数机型/可移除存储
  /// 场景下 `getExternalStorageDirectory()` 可能返回 null 或建目录失败。以前这里一失败
  /// 就 `return false`，表现为「点立即更新瞬间报错、进度条根本不出现」。现在依次回退到
  /// 应用文档目录与临时目录，只要有一个可用就能继续下载。
  Future<Directory?> _resolveDownloadDir({List<String>? errors}) async {
    // ① 先问原生：Android 自己创建 getExternalFilesDir()/cacheDir 下的目录。
    //    path_provider 在个别 ROM / 新系统上会全部失败，导致更新在下载前就
    //    报「无法创建下载目录」（现场已复现）。
    try {
      final nativePath =
          await _appUpdateChannel.invokeMethod<String>('getUpdateDir');
      final p = nativePath?.trim() ?? '';
      if (p.isNotEmpty) {
        final dir = Directory(p);
        if (await dir.exists()) {
          debugPrint('下载目录: ${dir.path}（原生 getUpdateDir）');
          return dir;
        }
        errors?.add('原生目录不存在: $p');
      } else {
        errors?.add('原生目录为空');
      }
    } on MissingPluginException {
      errors?.add('安装包缺少原生目录通道');
    } catch (e) {
      errors?.add('原生目录异常: $e');
    }

    final probes = <String, Future<Directory?> Function()>{
      '外部私有目录': () async => getExternalStorageDirectory(),
      '应用文档目录': () async => getApplicationDocumentsDirectory(),
      '临时目录': () async => getTemporaryDirectory(),
    };

    for (final entry in probes.entries) {
      try {
        final base = await entry.value();
        if (base == null) {
          debugPrint('下载目录候选(${entry.key})为空');
          errors?.add('${entry.key}为空');
          continue;
        }
        final dir = Directory('${base.path}/downloads');
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }
        debugPrint('下载目录: ${dir.path}（来源 ${entry.key}）');
        return dir;
      } catch (e) {
        debugPrint('下载目录候选(${entry.key})不可用: $e');
        errors?.add('${entry.key}: $e');
      }
    }
    return null;
  }

  /// 下载并安装APK（全量）
  Future<bool> downloadAndInstall(
    String downloadUrl, {
    int? expectedFileSize,
    Function(double progress)? onProgress,
  }) async {
    try {
      // 请求存储权限（Android 10+需要）
      final storageStatus = await _requestStoragePermission();
      if (!storageStatus) {
        return _fail('未获得存储权限');
      }

      // 获取下载目录（原生优先 + path_provider 多重回退）
      final dirErrors = <String>[];
      final downloadDir = await _resolveDownloadDir(errors: dirErrors);
      if (downloadDir == null) {
        return _fail(
            '无法创建下载目录：${dirErrors.isEmpty ? "外部/文档/临时目录均不可用" : dirErrors.join("；")}');
      }

      // 从URL提取文件名
      final fileName = downloadUrl.split('/').last;
      if (!fileName.endsWith('.apk')) {
        return _fail('下载链接不是 APK 文件：$fileName');
      }

      final filePath = '${downloadDir.path}/$fileName';
      final file = File(filePath);

      // 清理上次更新留下的旧安装包（每份 ~100MB，长期不清理会白占空间）
      try {
        await for (final entity in downloadDir.list()) {
          if (entity is File &&
              entity.path.toLowerCase().endsWith('.apk') &&
              entity.path != filePath) {
            await entity.delete();
          }
        }
      } catch (e) {
        debugPrint('清理旧安装包失败: $e');
      }

      // 如果文件已存在，先删除
      if (await file.exists()) {
        await file.delete();
      }

      // 下载文件
      debugPrint('开始下载APK: $downloadUrl');
      unawaited(_logUpdateContext(downloadUrl));
      final dio = Dio();
      Response<dynamic>? resp;
      try {
        resp = await dio.download(
          downloadUrl,
          filePath,
          onReceiveProgress: (received, total) {
            if (total > 0 && onProgress != null) {
              onProgress(received / total);
            }
          },
          options: Options(
            followRedirects: true,
            validateStatus: (status) => status != null && status < 500,
          ),
        );
      } on DioException catch (e) {
        try {
          if (await file.exists()) await file.delete();
        } catch (_) {}
        return _fail('下载失败：${_describeDioError(e)}');
      }

      final statusCode = resp.statusCode ?? 0;
      if (statusCode != 200 && statusCode != 206) {
        try {
          if (await file.exists()) await file.delete();
        } catch (_) {}
        return _fail('下载失败：服务器返回 HTTP $statusCode');
      }

      if (!await file.exists()) {
        return _fail('下载完成后文件不存在');
      }

      final downloadedSize = await file.length();
      if (expectedFileSize != null &&
          expectedFileSize > 0 &&
          downloadedSize != expectedFileSize) {
        try {
          await file.delete();
        } catch (_) {}
        return _fail(
            'APK 大小不匹配：已下载 $downloadedSize 字节，期望 $expectedFileSize 字节');
      }

      // 文件头校验：CDN 维护页/错误页也可能凑巧同样大小，必须确认是 ZIP(APK)
      if (!await _looksLikeApk(file)) {
        try {
          await file.delete();
        } catch (_) {}
        return _fail('下载内容不是有效的 APK（可能被网络劫持或服务端返回了错误页），请重试');
      }

      debugPrint('APK下载完成: $filePath');

      // 安装：优先走原生通道（自带「安装未知应用」检查与明确错误码）
      final nativeInstall = await _installViaNative(filePath);
      if (nativeInstall == true) {
        debugPrint('APK安装已启动（原生通道）');
        return true;
      }
      if (nativeInstall == false) return false;

      // 当前安装包还没有原生通道：回退 open_file
      final installPermission = await _requestInstallPermission();
      if (!installPermission) {
        return _fail('未获得安装未知应用权限');
      }
      try {
        final result = await OpenFile.open(filePath);
        if (result.type == ResultType.done) {
          debugPrint('APK安装已启动（open_file）');
          return true;
        }
        return _fail('拉起安装器失败：${result.message}');
      } catch (e) {
        return _fail('拉起安装器异常：$e');
      }
    } catch (e) {
      return _fail('下载或安装异常：$e');
    }
  }

  /// 记录本次更新的设备上下文（ABI / SDK / 机型 / 链接）。
  ///
  /// 现场只报「下载或安装失败」时，这条事件能直接区分「32 位机器下了 arm64 包」
  /// 这类问题，用户走「工具-问题反馈」时日志里就能看到。
  Future<void> _logUpdateContext(String url) async {
    try {
      final info = await DeviceInfoPlugin().androidInfo;
      final detail =
          'abi=${info.supportedAbis.join(",")} sdk=${info.version.sdkInt} '
          'model=${info.brand}/${info.model} url=$url';
      debugPrint('📱 [更新] $detail');
      CrashLogService.instance.recordEvent('app_update_start', detail);
    } catch (e) {
      debugPrint('记录更新上下文失败: $e');
    }
  }

  /// 文件头是否为 ZIP（APK 本质是 ZIP：PK\x03\x04 等）。
  Future<bool> _looksLikeApk(File file) async {
    try {
      final head = await file.openRead(0, 4).first;
      if (head.length < 2) return false;
      return head[0] == 0x50 && head[1] == 0x4B;
    } catch (e) {
      debugPrint('读取 APK 文件头失败: $e');
      return false;
    }
  }

  /// APK 是否落在应用私有目录（Android 10 / API 29 起无需任何存储权限）。
  ///
  /// 必须在请求权限前判断：`Permission.storage` 在 Android 13+ 恒为 denied，
  /// 旧逻辑会接着去申请 `MANAGE_EXTERNAL_STORAGE`（普通用户不会给），
  /// 于是更新流程在下载开始前就直接失败，界面只显示「下载或安装失败，请稍后重试」。
  Future<bool> _usesAppScopedStorage() async {
    try {
      final info = await DeviceInfoPlugin().androidInfo;
      return info.version.sdkInt >= 29;
    } catch (e) {
      // 拿不到版本按新系统处理：宁可少要一次权限，也别把更新流程掐死
      debugPrint('读取 Android SDK 版本失败，按无权限需求处理: $e');
      return true;
    }
  }

  /// 请求存储权限（Android 10+ 直接放行，旧系统仍需申请）
  Future<bool> _requestStoragePermission() async {
    try {
      if (!Platform.isAndroid) return true;

      // Android 10+：下载目录走 getExternalStorageDirectory()（应用私有），无需权限
      if (await _usesAppScopedStorage()) {
        return true;
      }

      // Android 9 及以下：仍需 WRITE_EXTERNAL_STORAGE
      final status = await Permission.storage.status;
      if (status.isGranted) {
        return true;
      }
      final requested = await Permission.storage.request();
      return requested.isGranted;
    } catch (e) {
      debugPrint('请求存储权限失败: $e');
      return false;
    }
  }

  /// 请求安装权限
  Future<bool> _requestInstallPermission() async {
    try {
      // Android 8.0+需要安装未知来源Apply的权限
      final status = await Permission.requestInstallPackages.status;
      if (status.isGranted) {
        debugPrint('安装权限已授予');
        return true;
      }

      // 尝试请求权限
      debugPrint('请求安装权限...');
      final requestStatus = await Permission.requestInstallPackages.request();
      if (requestStatus.isGranted) {
        debugPrint('安装权限已授予');
        return true;
      }

      // 如果权限被拒绝，仍然尝试安装（open_file可能会处理）
      // 某些设备可能不需要这个权限，或者系统会自动提示用户
      debugPrint('安装权限被拒绝，但继续尝试安装（系统可能会提示用户）');
      return true; // 改为返回true，让系统尝试安装
    } catch (e) {
      debugPrint('请求安装权限失败: $e');
      // 如果权限请求失败，仍然尝试安装（某些设备可能不需要）
      return true;
    }
  }
}
