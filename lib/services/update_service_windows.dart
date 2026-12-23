import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

/// Windows平台更新服务
class UpdateServiceWindows {
  /// 将路径规范为 Windows 格式：统一反斜杠、去掉首尾多余斜杠，避免“找不到文件”及混合斜杠问题。
  static String _toWindowsPath(String p) {
    if (p.isEmpty) return p;
    String s = p.replaceAll('/', r'\');
    while (s.length > 1 && (s.endsWith(r'\') || s.endsWith('/'))) {
      s = s.substring(0, s.length - 1);
    }
    // 去掉开头的多余反斜杠（保留 C:\ 或 \\UNC 形式）
    if (s.length >= 2 && s.startsWith(r'\') && s[1] != r'\' && s[1] != ':') {
      s = s.substring(1);
    }
    return s;
  }

  /// 校验安装包是否完整（避免不完整下载被当作已完成而直接运行）。
  static Future<bool> _isValidInstallerFile(
    File file, {
    int? expectedFileSize,
  }) async {
    if (!await file.exists()) return false;

    final length = await file.length();
    if (length < 1024 * 1024) {
      debugPrint('安装包过小($length 字节)，可能不是有效 exe');
      return false;
    }

    if (expectedFileSize != null && expectedFileSize > 0) {
      if (length != expectedFileSize) {
        debugPrint(
          '安装包大小不匹配: 本地 $length 字节, 期望 $expectedFileSize 字节',
        );
        return false;
      }
    }

    return true;
  }

  static Future<void> _deleteFileIfExists(File file) async {
    if (!await file.exists()) return;
    try {
      await file.delete();
    } catch (e) {
      debugPrint('删除无效安装包失败: $e');
    }
  }

  /// 服务器 Content-Length 可能与实际文件不一致（如上传未完成时），
  /// 在已知 [expectedFileSize] 时用 Range 续传补齐剩余字节。
  static Future<bool> _resumeDownloadIfNeeded({
    required Dio dio,
    required String downloadUrl,
    required File file,
    required int expectedFileSize,
    Function(double progress)? onProgress,
  }) async {
    const maxAttempts = 5;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      final currentSize = await file.length();
      if (currentSize >= expectedFileSize) {
        return currentSize == expectedFileSize;
      }

      debugPrint(
        '安装包不完整($currentSize/$expectedFileSize)，断点续传 第$attempt次 '
        'Range: bytes=$currentSize-${expectedFileSize - 1}',
      );

      final response = await dio.get<ResponseBody>(
        downloadUrl,
        options: Options(
          responseType: ResponseType.stream,
          followRedirects: true,
          validateStatus: (status) => status != null && status < 500,
          headers: {'Range': 'bytes=$currentSize-${expectedFileSize - 1}'},
        ),
      );

      if (response.statusCode != 206 && response.statusCode != 200) {
        debugPrint('断点续传失败: HTTP ${response.statusCode}');
        return false;
      }

      final sink = file.openWrite(mode: FileMode.append);
      var received = currentSize;
      try {
        await for (final chunk in response.data!.stream) {
          sink.add(chunk);
          received += chunk.length;
          if (onProgress != null) {
            onProgress(received / expectedFileSize);
          }
        }
      } finally {
        await sink.flush();
        await sink.close();
      }

      final finalSize = await file.length();
      debugPrint('续传后大小: $finalSize / $expectedFileSize');
      if (finalSize == expectedFileSize) {
        return true;
      }
      if (finalSize <= currentSize) {
        debugPrint('续传无进展，停止重试');
        return false;
      }
    }
    return (await file.length()) == expectedFileSize;
  }

  static Future<bool> _downloadInstaller({
    required Dio dio,
    required String downloadUrl,
    required String filePath,
    int? expectedFileSize,
    Function(double progress)? onProgress,
  }) async {
    final file = File(filePath);

    await dio.download(
      downloadUrl,
      filePath,
      onReceiveProgress: (received, total) {
        // 不信任错误的 Content-Length：进度分母优先用 JSON 中的 fileSize
        final effectiveTotal = (expectedFileSize != null && expectedFileSize > 0)
            ? expectedFileSize
            : (total > 0 ? total : 0);
        if (effectiveTotal > 0 && onProgress != null) {
          final p = received / effectiveTotal;
          onProgress(p > 1.0 ? 1.0 : p);
        }
      },
      options: Options(
        followRedirects: true,
        validateStatus: (status) => status! < 500,
      ),
    );

    if (expectedFileSize != null &&
        expectedFileSize > 0 &&
        await file.length() < expectedFileSize) {
      return _resumeDownloadIfNeeded(
        dio: dio,
        downloadUrl: downloadUrl,
        file: file,
        expectedFileSize: expectedFileSize,
        onProgress: onProgress,
      );
    }

    return _isValidInstallerFile(file, expectedFileSize: expectedFileSize);
  }

  /// 下载并安装更新
  /// 使用 Process.start(mode: detached) 启动安装程序，避免与主进程关联导致
  /// 安装界面不弹出或主程序被关闭后安装进程异常。
  Future<bool> downloadAndInstall(
    String downloadUrl, {
    int? expectedFileSize,
    Function(double progress)? onProgress,
  }) async {
    try {
      // 获取下载目录；先规范化文档目录路径，再 join，避免 path_provider 返回的 / 导致混合斜杠
      final directory = await getApplicationDocumentsDirectory();
      final basePath = _toWindowsPath(path.normalize(directory.path));
      final downloadDir = Directory(path.join(basePath, 'downloads'));

      if (!await downloadDir.exists()) {
        await downloadDir.create(recursive: true);
      }

      // 从 URL 提取文件名（去掉查询参数，避免保存为 AGC_2.0.9.exe?token=xxx 导致无法运行）
      final pathOnly = downloadUrl.split('?').first;
      String fileName = pathOnly.split('/').last.trim();
      if (fileName.isEmpty || !fileName.toLowerCase().endsWith('.exe')) {
        fileName = 'AGC_Windows_Setup.exe';
      }
      final filePath = _toWindowsPath(path.join(downloadDir.path, fileName));
      final file = File(filePath);

      if (await _isValidInstallerFile(file, expectedFileSize: expectedFileSize)) {
        debugPrint('本地已存在完整安装包，跳过下载: $filePath');
        if (onProgress != null) onProgress(1.0);
      } else {
        await _deleteFileIfExists(file);

        debugPrint('开始下载安装包: $downloadUrl');
        if (expectedFileSize != null && expectedFileSize > 0) {
          debugPrint('期望文件大小: $expectedFileSize 字节');
        }

        final dio = Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 60),
            receiveTimeout: const Duration(minutes: 30),
          ),
        );
        final downloadOk = await _downloadInstaller(
          dio: dio,
          downloadUrl: downloadUrl,
          filePath: filePath,
          expectedFileSize: expectedFileSize,
          onProgress: onProgress,
        );

        if (!downloadOk ||
            !await _isValidInstallerFile(file,
                expectedFileSize: expectedFileSize)) {
          debugPrint('下载完成但安装包校验失败，可能下载不完整');
          await _deleteFileIfExists(file);
          return false;
        }
        debugPrint('安装包已下载并保存到本地: $filePath');
      }

      // 使用规范后的 Windows 路径，避免混合斜杠和末尾反斜杠导致“找不到文件”
      String fullPath = _toWindowsPath(file.absolute.path);

      // 启动前再次确认文件存在，避免“找不到文件”弹窗
      if (!await File(fullPath).exists()) {
        debugPrint('安装包不存在，无法启动: $fullPath');
        return false;
      }

      String workDir = _toWindowsPath(path.normalize(downloadDir.path));

      // 1) cmd start：按默认动词打开 exe，便于触发 UAC 并弹窗
      // 注意：不要对路径再包一层引号，否则 start 会把 \"C:\...\exe\" 当成文件名导致找不到文件
      bool launched = false;
      try {
        await Process.start(
          'cmd',
          ['/c', 'start', '""', fullPath],
          mode: ProcessStartMode.detached,
          workingDirectory: workDir,
        );
        debugPrint('安装程序已通过 start 启动: $fullPath');
        launched = true;
      } catch (e) {
        debugPrint('通过 start 启动失败: $e');
      }

      if (!launched) {
        // 2) 直接启动 + runInShell：交给 Shell 执行（相当于 ShellExecute），利于 UAC/前台
        try {
          await Process.start(
            fullPath,
            [],
            mode: ProcessStartMode.detached,
            workingDirectory: workDir,
            runInShell: true,
          );
          debugPrint('安装程序已通过 runInShell 启动: $fullPath');
          launched = true;
        } catch (e) {
          debugPrint('通过 runInShell 启动失败: $e');
        }
      }

      if (!launched) {
        // 3) explorer 打开 exe（备用）
        try {
          await Process.start(
            'explorer.exe',
            [fullPath],
            mode: ProcessStartMode.detached,
            workingDirectory: workDir,
          );
          debugPrint('安装程序已通过 explorer 启动: $fullPath');
          launched = true;
        } catch (e) {
          debugPrint('通过 explorer 启动失败: $e');
        }
      }

      // 保底：无论是否启动成功，都打开下载目录，方便用户手动双击安装包（解决旧版本启动失败时无法安装的问题）
      try {
        await Process.start(
          'explorer.exe',
          [workDir],
          mode: ProcessStartMode.detached,
        );
        debugPrint('已打开下载目录: $workDir');
        // 已打开目录即算“可继续安装”：返回 true 让 UI 提示用户在该目录双击安装包
        if (!launched) {
          debugPrint('安装程序未能自动启动，请在弹出的文件夹中双击安装包运行: $fullPath');
        }
        return true;
      } catch (e) {
        debugPrint('打开下载目录失败: $e');
      }

      if (!launched) {
        debugPrint('安装程序启动失败，可手动运行: $fullPath');
      }
      return launched;
    } catch (e) {
      debugPrint('下载和安装失败: $e');
      return false;
    }
  }
}
