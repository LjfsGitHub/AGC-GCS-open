import 'dart:async';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'tts_model_catalog.dart';

/// 离线语音包的本地安装管理：目录、下载、解压、校验、删除。
///
/// 模型体积大（~114MB），不进安装包。下载源见 [TtsModelSpec.url]，
/// 客户端只负责搬运 + 解压，不做任何格式转换。
class TtsModelManager {
  TtsModelManager._();

  static final TtsModelManager instance = TtsModelManager._();

  /// 下载/解压进度（0..1），null 表示正在进行但总长度未知。
  final StreamController<TtsModelInstallProgress> _progress =
      StreamController<TtsModelInstallProgress>.broadcast();

  Stream<TtsModelInstallProgress> get progress => _progress.stream;

  Directory? _rootDir;
  bool _busy = false;

  bool get isBusy => _busy;

  Future<Directory> rootDir() async {
    if (_rootDir != null) return _rootDir!;
    final base = await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'tts_models'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _rootDir = dir;
    return dir;
  }

  Future<Directory> modelDir(TtsModelSpec spec) async {
    final root = await rootDir();
    return Directory(p.join(root.path, spec.id));
  }

  /// 是否已安装（关键文件齐全）。
  Future<bool> isInstalled(TtsModelSpec spec) async {
    final dir = await modelDir(spec);
    if (!await dir.exists()) return false;
    final ok = await File(p.join(dir.path, spec.modelFile)).exists() &&
        await File(p.join(dir.path, spec.tokensFile)).exists();
    return ok;
  }

  /// 已安装模型占用的字节数（设置页展示）。
  Future<int> installedSize(TtsModelSpec spec) async {
    final dir = await modelDir(spec);
    if (!await dir.exists()) return 0;
    var total = 0;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        total += await entity.length();
      }
    }
    return total;
  }

  /// 下载并安装。返回是否成功。
  ///
  /// 失败时保留已完成的部分？这里选择清理临时文件重来：模型是整包校验，
  /// 半包无法使用，留着只会占空间。
  Future<bool> install(TtsModelSpec spec) async {
    debugPrint('🔊 [离线语音包] install 开始 busy=$_busy url=${spec.url}');
    if (_busy) return false;
    _busy = true;
    final root = await rootDir();
    debugPrint('🔊 [离线语音包] 根目录: ${root.path}');
    final tmpDir = Directory(p.join(root.path, '.download'));
    final archivePath = p.join(tmpDir.path, spec.fileName);
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(minutes: 10),
    ));

    try {
      if (!await tmpDir.exists()) {
        await tmpDir.create(recursive: true);
      }
      final existing = File(archivePath);
      final downloaded = await existing.exists() ? await existing.length() : 0;

      _emit(TtsModelInstallProgress.download(0, spec.sizeBytes));

      final ok = await _downloadWithFallback(
        dio: dio,
        spec: spec,
        savePath: archivePath,
        alreadyDownloaded: downloaded,
      );
      if (!ok) {
        debugPrint('❌ [离线语音包] 所有下载源均失败');
        _emit(const TtsModelInstallProgress.failure('下载失败，请检查网络后重试'));
        return false;
      }

      _emit(const TtsModelInstallProgress.extracting());
      final extractedDir = await _extract(archivePath, tmpDir);
      if (extractedDir == null) {
        debugPrint('❌ [离线语音包] 解压失败或未找到 onnx 模型');
        _emit(const TtsModelInstallProgress.failure('语音包解压失败（文件可能损坏）'));
        return false;
      }

      final target = await modelDir(spec);
      if (await target.exists()) {
        await target.delete(recursive: true);
      }
      await extractedDir.rename(target.path);
      if (!await isInstalled(spec)) {
        _emit(const TtsModelInstallProgress.failure('语音包文件不完整'));
        return false;
      }

      debugPrint('🔊 [离线语音包] 安装完成: ${target.path}');
      _emit(const TtsModelInstallProgress.done());
      return true;
    } catch (e) {
      debugPrint('❌ [离线语音包] 安装失败: $e');
      _emit(TtsModelInstallProgress.failure('安装失败：$e'));
      return false;
    } finally {
      _busy = false;
      try {
        if (await tmpDir.exists()) {
          await tmpDir.delete(recursive: true);
        }
      } catch (_) {}
      dio.close();
    }
  }

  Future<bool> _downloadWithFallback({
    required Dio dio,
    required TtsModelSpec spec,
    required String savePath,
    required int alreadyDownloaded,
  }) async {
    final sources = <String>[
      spec.url,
      if (spec.mirrorUrl.isNotEmpty) spec.mirrorUrl,
    ];
    for (var i = 0; i < sources.length; i++) {
      final url = sources[i];
      try {
        final file = File(savePath);
        var start = 0;
        // 同一源重试时用 Range 续传；换源则从头下。
        if (await file.exists()) {
          start = await file.length();
        }
        if (start >= spec.sizeBytes && spec.sizeBytes > 0) {
          debugPrint('🔊 [离线语音包] 已有完整包，跳过下载 ($start 字节)');
          return true; // 已下完
        }
        debugPrint('🔊 [离线语音包] 下载源$i: $url (start=$start)');
        await dio.download(
          url,
          savePath,
          deleteOnError: false,
          options: Options(
            headers: start > 0 ? <String, String>{'range': 'bytes=$start-'} : null,
            followRedirects: true,
            receiveTimeout: const Duration(minutes: 10),
          ),
          onReceiveProgress: (received, total) {
            final totalBytes = total > 0 ? total + start : spec.sizeBytes;
            _emit(TtsModelInstallProgress.download(
              start + received,
              totalBytes,
            ));
          },
        );
        final length = await File(savePath).length();
        debugPrint('🔊 [离线语音包] 下载完成 length=$length '
            'expected=${spec.sizeBytes}');
        if (spec.sizeBytes > 0 && length < spec.sizeBytes * 0.95) {
          throw StateError('下载不完整: $length/${spec.sizeBytes}');
        }
        return true;
      } catch (e, st) {
        debugPrint('⚠️ [离线语音包] 源 $i 失败: $e');
        debugPrint('⚠️ [离线语音包] 堆栈: ${st.toString().split('\n').take(3).join(' | ')}');
        if (i == sources.length - 1) {
          return false;
        }        // 换源前清掉半包（不同源的 Range 语义不可靠）。
        try {
          await File(savePath).delete();
        } catch (_) {}
      }
    }
    return false;
  }

  /// 解压并返回包含 [TtsModelSpec.modelFile] 的目录。
  Future<Directory?> _extract(String archivePath, Directory workDir) async {
    final outDir = Directory(p.join(workDir.path, 'unpacked'));
    if (await outDir.exists()) {
      await outDir.delete(recursive: true);
    }
    await outDir.create(recursive: true);

    final lower = archivePath.toLowerCase();
    if (lower.endsWith('.zip')) {
      await extractFileToDisk(archivePath, outDir.path);
    } else if (lower.endsWith('.tar.bz2') || lower.endsWith('.tbz2')) {
      // tar.bz2 需要整包读入内存（压缩 ~114MB，解压峰值 ~250MB）。
      // 服务器上建议改放 zip，可流式解压。
      final compressed = await File(archivePath).readAsBytes();
      final tarBytes = BZip2Decoder().decodeBytes(compressed);
      final archive = TarDecoder().decodeBytes(tarBytes);
      for (final file in archive) {
        if (!file.isFile) continue;
        final outPath = p.join(outDir.path, file.name);
        final outFile = File(outPath);
        await outFile.parent.create(recursive: true);
        await outFile.writeAsBytes(file.content as List<int>, flush: false);
      }
    } else if (lower.endsWith('.tar.gz') || lower.endsWith('.tgz')) {
      await extractFileToDisk(archivePath, outDir.path);
    } else {
      debugPrint('❌ [离线语音包] 不支持的压缩格式: $archivePath');
      return null;
    }

    return _findModelDir(outDir);
  }

  /// 压缩包可能带顶层目录，递归找 onnx 所在目录。
  ///
  /// 不能写死 `model.onnx`：不同模型导出名不一样（如
  /// `vits-zh-hf-fanchen-C.onnx`），只要同目录下有 tokens.txt 即可用。
  Future<Directory?> _findModelDir(Directory root) async {
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is File && entity.path.toLowerCase().endsWith('.onnx')) {
        return entity.parent;
      }
    }
    return null;
  }

  Future<void> delete(TtsModelSpec spec) async {
    final dir = await modelDir(spec);
    if (await dir.exists()) {
      await dir.delete(recursive: true);
      debugPrint('🔊 [离线语音包] 已删除: ${dir.path}');
    }
  }

  /// 直接从本地压缩包安装（离线部署/U 盘拷贝场景）。
  Future<bool> installFromFile(TtsModelSpec spec, String archivePath) async {
    if (_busy) return false;
    _busy = true;
    final root = await rootDir();
    final workDir = Directory(p.join(root.path, '.import'));
    try {
      if (await workDir.exists()) await workDir.delete(recursive: true);
      await workDir.create(recursive: true);
      _emit(const TtsModelInstallProgress.extracting());
      final extractedDir = await _extract(archivePath, workDir);
      if (extractedDir == null) {
        _emit(const TtsModelInstallProgress.failure('语音包解压失败'));
        return false;
      }
      final target = await modelDir(spec);
      if (await target.exists()) await target.delete(recursive: true);
      await extractedDir.rename(target.path);
      final ok = await isInstalled(spec);
      _emit(ok
          ? const TtsModelInstallProgress.done()
          : const TtsModelInstallProgress.failure('语音包文件不完整'));
      return ok;
    } catch (e) {
      _emit(TtsModelInstallProgress.failure('导入失败：$e'));
      return false;
    } finally {
      _busy = false;
      try {
        if (await workDir.exists()) await workDir.delete(recursive: true);
      } catch (_) {}
    }
  }

  void _emit(TtsModelInstallProgress value) {
    if (!_progress.isClosed) _progress.add(value);
  }
}

/// 安装阶段 + 进度。
class TtsModelInstallProgress {
  const TtsModelInstallProgress._({
    required this.stage,
    this.received = 0,
    this.total = 0,
    this.message,
  });

  const TtsModelInstallProgress.download(int received, int total)
      : this._(stage: TtsModelInstallStage.downloading, received: received, total: total);

  const TtsModelInstallProgress.extracting()
      : this._(stage: TtsModelInstallStage.extracting);

  const TtsModelInstallProgress.done()
      : this._(stage: TtsModelInstallStage.done);

  const TtsModelInstallProgress.failure(String message)
      : this._(stage: TtsModelInstallStage.failed, message: message);

  final TtsModelInstallStage stage;
  final int received;
  final int total;
  final String? message;

  double? get ratio {
    if (stage != TtsModelInstallStage.downloading || total <= 0) return null;
    return (received / total).clamp(0.0, 1.0);
  }
}

enum TtsModelInstallStage { downloading, extracting, done, failed }
