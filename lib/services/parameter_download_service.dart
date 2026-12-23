import 'dart:io';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;

/// 参数文件下载服务
/// 支持从服务器下载ArduPilot和PX4的参数元数据文件
class ParameterDownloadService {
  static ParameterDownloadService? _instance;
  static ParameterDownloadService get instance {
    _instance ??= ParameterDownloadService._();
    return _instance!;
  }

  ParameterDownloadService._();

  final Dio _dio = Dio();

  // ArduPilot参数文件下载源
  static const String _ardupilotPdefBaseUrl =
      'https://raw.githubusercontent.com/ArduPilot/ardupilot/master/Tools/autotest/pysim/vehicle_parameters';

  // PX4参数文件下载源（JSON格式）
  static const String _px4MetadataBaseUrl =
      'https://raw.githubusercontent.com/PX4/PX4-Autopilot/master/src/lib/parameters';

  // 本地缓存目录
  Directory? _cacheDir;

  /// 获取缓存目录
  Future<Directory> _getCacheDirectory() async {
    if (_cacheDir != null) {
      return _cacheDir!;
    }

    final appDir = await getApplicationDocumentsDirectory();
    _cacheDir = Directory(path.join(appDir.path, 'parameter_metadata'));

    if (!await _cacheDir!.exists()) {
      await _cacheDir!.create(recursive: true);
    }

    return _cacheDir!;
  }

  /// 下载ArduPilot参数文件（apm.pdef.xml格式）
  /// [vehicleType] 固件类型：ArduCopter, ArduPlane, Rover等
  /// [onProgress] 进度回调 (0.0-100.0)
  /// 返回下载后的文件路径
  Future<String?> downloadArduPilotParameterFile({
    required String vehicleType,
    Function(double progress)? onProgress,
  }) async {
    try {
      // ArduPilot的pdef文件命名：apm.pdef_ArduCopter.xml等
      final fileName = 'apm.pdef_$vehicleType.xml';
      final url = '$_ardupilotPdefBaseUrl/$fileName';

      debugPrint('📥 [参数下载] 开始下载ArduPilot参数文件: $vehicleType');
      debugPrint('📥 [参数下载] URL: $url');

      final cacheDir = await _getCacheDirectory();
      final outputFile = File(path.join(cacheDir.path, fileName));

      // 如果文件已存在，先删除
      if (await outputFile.exists()) {
        await outputFile.delete();
      }

      // 下载文件
      await _dio.download(
        url,
        outputFile.path,
        onReceiveProgress: (received, total) {
          if (total > 0 && onProgress != null) {
            final progress = (received / total) * 100.0;
            onProgress(progress);
          }
        },
        options: Options(
          receiveTimeout: const Duration(minutes: 5),
        ),
      );

      debugPrint('✅ [参数下载] ArduPilot参数文件下载完成: ${outputFile.path}');
      return outputFile.path;
    } catch (e) {
      debugPrint('❌ [参数下载] 下载ArduPilot参数文件失败: $e');
      return null;
    }
  }

  /// 下载PX4参数元数据文件（JSON格式）
  /// [vehicleType] 车辆类型：Quad, Plane, Rover等（可选，默认下载通用参数）
  /// [onProgress] 进度回调 (0.0-100.0)
  /// 返回下载后的文件路径
  Future<String?> downloadPX4ParameterFile({
    String? vehicleType,
    Function(double progress)? onProgress,
  }) async {
    try {
      // PX4的参数文件命名：parameters.json（通用）或parameters_Quad.json等
      final fileName = vehicleType != null
          ? 'parameters_$vehicleType.json'
          : 'parameters.json';

      // 注意：PX4的参数文件实际位置可能不同，这里使用示例URL
      // 实际使用时需要根据PX4官方仓库的实际路径调整
      final url = '$_px4MetadataBaseUrl/$fileName';

      debugPrint('📥 [参数下载] 开始下载PX4参数文件: ${vehicleType ?? "通用"}');
      debugPrint('📥 [参数下载] URL: $url');

      final cacheDir = await _getCacheDirectory();
      final outputFile = File(path.join(cacheDir.path, fileName));

      // 如果文件已存在，先删除
      if (await outputFile.exists()) {
        await outputFile.delete();
      }

      // 下载文件
      await _dio.download(
        url,
        outputFile.path,
        onReceiveProgress: (received, total) {
          if (total > 0 && onProgress != null) {
            final progress = (received / total) * 100.0;
            onProgress(progress);
          }
        },
        options: Options(
          receiveTimeout: const Duration(minutes: 5),
        ),
      );

      debugPrint('✅ [参数下载] PX4参数文件下载完成: ${outputFile.path}');
      return outputFile.path;
    } catch (e) {
      debugPrint('❌ [参数下载] 下载PX4参数文件失败: $e');
      return null;
    }
  }

  /// 检查参数文件是否存在
  /// [vehicleType] 固件类型
  /// [isPX4] 是否为PX4固件
  Future<bool> hasParameterFile(String vehicleType,
      {bool isPX4 = false}) async {
    try {
      final cacheDir = await _getCacheDirectory();

      if (isPX4) {
        final fileName = 'parameters_$vehicleType.json';
        final file = File(path.join(cacheDir.path, fileName));
        return await file.exists();
      } else {
        final fileName = 'apm.pdef_$vehicleType.xml';
        final file = File(path.join(cacheDir.path, fileName));
        return await file.exists();
      }
    } catch (e) {
      debugPrint('⚠️ [参数下载] 检查参数文件失败: $e');
      return false;
    }
  }

  /// 获取参数文件路径
  /// [vehicleType] 固件类型
  /// [isPX4] 是否为PX4固件
  Future<String?> getParameterFilePath(String vehicleType,
      {bool isPX4 = false}) async {
    try {
      final cacheDir = await _getCacheDirectory();

      if (isPX4) {
        final fileName = 'parameters_$vehicleType.json';
        final file = File(path.join(cacheDir.path, fileName));
        if (await file.exists()) {
          return file.path;
        }
      } else {
        final fileName = 'apm.pdef_$vehicleType.xml';
        final file = File(path.join(cacheDir.path, fileName));
        if (await file.exists()) {
          return file.path;
        }
      }

      return null;
    } catch (e) {
      debugPrint('⚠️ [参数下载] 获取参数文件路径失败: $e');
      return null;
    }
  }

  /// 清除所有缓存的参数文件
  Future<void> clearCache() async {
    try {
      final cacheDir = await _getCacheDirectory();
      if (await cacheDir.exists()) {
        await cacheDir.delete(recursive: true);
        await cacheDir.create(recursive: true);
        debugPrint('✅ [参数下载] 已清除参数文件缓存');
      }
    } catch (e) {
      debugPrint('❌ [参数下载] 清除缓存失败: $e');
    }
  }
}
