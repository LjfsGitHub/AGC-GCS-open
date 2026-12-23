import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../utils/platform_io_usb.dart';

/// DFU设备信息
class DfuDevice {
  final String deviceId;
  final String deviceName;
  final int vendorId;
  final int productId;
  final String? serialNumber;

  DfuDevice({
    required this.deviceId,
    required this.deviceName,
    required this.vendorId,
    required this.productId,
    this.serialNumber,
  });

  @override
  String toString() {
    return 'DfuDevice(id: $deviceId, name: $deviceName, vid: 0x${vendorId.toRadixString(16).toUpperCase().padLeft(4, '0')}, pid: 0x${productId.toRadixString(16).toUpperCase().padLeft(4, '0')})';
  }
}

/// DFU状态
enum DfuState {
  idle,
  erasing, // 擦除中
  downloading,
  downloadingIdle,
  manifest,
  manifestWaitReset,
  uploading,
  verifying, // 验证中
  flashing, // 刷写中
  error,
  unknown,
}

/// DFU状态信息
class DfuStatus {
  final DfuState state;
  final int status;
  final int? pollTimeout;
  final String? errorMessage;

  DfuStatus({
    required this.state,
    required this.status,
    this.pollTimeout,
    this.errorMessage,
  });

  bool get isError => state == DfuState.error || status != 0;
  bool get isDownloading =>
      state == DfuState.downloading || state == DfuState.downloadingIdle;
  bool get isComplete => state == DfuState.manifestWaitReset;
}

/// DFU服务
class DfuService {
  static const MethodChannel _channel = MethodChannel('com.agc.groundcontrol/dfu');

  static final DfuService _instance = DfuService._internal();
  factory DfuService() => _instance;
  DfuService._internal();

  // 记录最近一次 connect 的失败原因（用于 UI 更准确提示）
  static String? _lastConnectErrorCode;
  static String? _lastConnectErrorMessage;

  String? get lastConnectErrorCode => _lastConnectErrorCode;
  String? get lastConnectErrorMessage => _lastConnectErrorMessage;

  /// DFU设备连接回调
  Function()? onDeviceAttached;

  /// 初始化DFU服务（设置方法调用处理器）
  void initialize() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onDfuDeviceAttached') {
        // 通知监听器设备已连接
        onDeviceAttached?.call();
      }
    });
  }

  /// 扫描DFU设备
  /// 返回所有检测到的DFU模式设备列表
  Future<List<DfuDevice>> scanDfuDevices() async {
    // 支持Android和Windows平台
    if (!supportsDfuNative) {
      debugPrint('⚠️ [DFU] 当前平台不支持DFU功能');
      return [];
    }

    try {
      final result = await _channel.invokeMethod<List>('scanDfuDevices');
      if (result == null) {
        return [];
      }

      return result.map((item) {
        return DfuDevice(
          deviceId: item['deviceId'] as String,
          deviceName: item['deviceName'] as String? ?? 'Unknown DFU Device',
          vendorId: item['vendorId'] as int,
          productId: item['productId'] as int,
          serialNumber: item['serialNumber'] as String?,
        );
      }).toList();
    } catch (e, stackTrace) {
      debugPrint('❌ [DFU] 扫描DFU设备失败: $e');
      debugPrint('堆栈: $stackTrace');
      return [];
    }
  }

  /// 连接DFU设备
  /// [deviceId] 设备ID
  /// 返回是否Connection successful
  /// 如果返回false，可能是权限未授予，需要用户授权后重试
  Future<bool> connectDevice(String deviceId) async {
    // 支持Android和Windows平台
    if (!supportsDfuNative) {
      return false;
    }

    try {
      final result = await _channel.invokeMethod<bool>('connectDfuDevice', {
        'deviceId': deviceId,
      });
      final ok = result ?? false;
      if (ok) {
        _lastConnectErrorCode = null;
        _lastConnectErrorMessage = null;
      }
      return ok;
    } on PlatformException catch (e) {
      _lastConnectErrorCode = e.code;
      _lastConnectErrorMessage = e.message ?? e.details?.toString();
      // 处理平台异常（包括权限错误）
      if (e.code == 'PERMISSION_PENDING') {
        debugPrint('⚠️ [DFU] USB权限请求中，请授权后重试连接');
        // 返回false，让调用者知道需要等待权限授予
        return false;
      } else if (e.code == 'PERMISSION_DENIED') {
        debugPrint('❌ [DFU] USB权限被拒绝: ${e.message}');
        return false;
      } else if (e.code == 'DEVICE_NOT_FOUND') {
        debugPrint('❌ [DFU] 设备不存在: ${e.message}');
        return false;
      } else if (e.code == 'CONNECTION_FAILED') {
        debugPrint('❌ [DFU] 连接失败: ${e.message}');
        return false;
      } else {
        debugPrint('❌ [DFU] 连接DFU设备失败: ${e.code} - ${e.message}');
        return false;
      }
    } catch (e, stackTrace) {
      _lastConnectErrorCode = 'UNKNOWN';
      _lastConnectErrorMessage = e.toString();
      debugPrint('❌ [DFU] 连接DFU设备失败: $e');
      debugPrint('堆栈: $stackTrace');
      return false;
    }
  }

  /// 断开DFU设备连接
  Future<void> disconnectDevice() async {
    // 支持Android和Windows平台
    if (!supportsDfuNative) {
      return;
    }

    try {
      await _channel.invokeMethod('disconnectDfuDevice');
    } catch (e) {
      debugPrint('⚠️ [DFU] 断开DFU设备失败: $e');
    }
  }

  /// 上传固件
  /// [deviceId] 设备ID
  /// [firmwarePath] 固件文件路径
  /// [eraseAll] 是否清空所有资料（擦除整个Flash）
  /// [onProgress] 进度回调 (0.0-100.0，保留2位小数)
  /// [onStatus] 状态回调
  /// 返回是否上传成功
  Future<bool> uploadFirmware({
    required String deviceId,
    required String firmwarePath,
    bool eraseAll = false,
    required Function(double progress) onProgress,
    Function(DfuStatus? status)? onStatus,
  }) async {
    // 支持Android和Windows平台
    if (!supportsDfuNative) {
      return false;
    }

    // 检查固件文件是否存在
    final file = File(firmwarePath);
    if (!await file.exists()) {
      debugPrint('❌ [DFU] 固件文件不存在: $firmwarePath');
      return false;
    }

    try {
      // 设置进度回调（注意：这会覆盖之前的handler）
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'onProgress') {
          // onProgress的参数是double值（0.0-100.0）
          final progress = (call.arguments as num?)?.toDouble() ?? 0.0;
          // 减少日志输出，只在进度变化较大时输出（每5%输出一次）
          if ((progress % 5.0) < 0.01 || progress >= 100.0) {
            debugPrint('📊 [DFU] 收到进度更新: ${progress.toStringAsFixed(2)}%');
          }
          onProgress(progress);
        } else if (call.method == 'onStatus') {
          // onStatus的参数是Map
          final statusMap = call.arguments as Map?;
          if (statusMap != null && onStatus != null) {
            final status = DfuStatus(
              state: _parseDfuState(statusMap['state'] as String?),
              status: statusMap['status'] as int? ?? 0,
              pollTimeout: statusMap['pollTimeout'] as int?,
              errorMessage: statusMap['errorMessage'] as String?,
            );
            onStatus(status);
          }
        } else if (call.method == 'onDfuDeviceAttached') {
          // 保留设备连接回调
          onDeviceAttached?.call();
        }
      });

      final result = await _channel.invokeMethod<bool>('uploadFirmware', {
        'deviceId': deviceId,
        'firmwarePath': firmwarePath,
        'eraseAll': eraseAll,
      });

      return result ?? false;
    } catch (e, stackTrace) {
      debugPrint('❌ [DFU] 上传固件失败: $e');
      debugPrint('堆栈: $stackTrace');
      return false;
    } finally {
      // 恢复initialize中设置的handler，保留onDeviceAttached回调
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'onDfuDeviceAttached') {
          // 通知监听器设备已连接
          onDeviceAttached?.call();
        }
      });
    }
  }

  /// 获取DFU状态
  Future<DfuStatus?> getStatus() async {
    // 支持Android和Windows平台
    if (!supportsDfuNative) {
      return null;
    }

    try {
      final result = await _channel.invokeMethod<Map>('getDfuStatus');
      if (result == null) {
        return null;
      }

      return DfuStatus(
        state: _parseDfuState(result['state'] as String?),
        status: result['status'] as int? ?? 0,
        pollTimeout: result['pollTimeout'] as int?,
        errorMessage: result['errorMessage'] as String?,
      );
    } catch (e) {
      debugPrint('⚠️ [DFU] 获取状态失败: $e');
      return null;
    }
  }

  /// 清除错误状态
  Future<bool> clearStatus() async {
    // 支持Android和Windows平台
    if (!supportsDfuNative) {
      return false;
    }

    try {
      final result = await _channel.invokeMethod<bool>('clearDfuStatus');
      return result ?? false;
    } catch (e) {
      debugPrint('⚠️ [DFU] 清除状态失败: $e');
      return false;
    }
  }

  /// 解析DFU状态
  DfuState _parseDfuState(String? stateStr) {
    if (stateStr == null) return DfuState.unknown;

    switch (stateStr.toLowerCase()) {
      case 'idle':
        return DfuState.idle;
      case 'erasing':
      case 'erasing_complete':
        return DfuState.erasing;
      case 'downloading':
        return DfuState.downloading;
      case 'downloading_idle':
        return DfuState.downloadingIdle;
      case 'manifest':
        return DfuState.manifest;
      case 'manifest_wait_reset':
        return DfuState.manifestWaitReset;
      case 'uploading':
        return DfuState.uploading;
      case 'verifying':
      case 'verifying_complete':
      case 'verifying_skipped':
        return DfuState.verifying;
      case 'flashing':
        return DfuState.flashing;
      case 'error':
        return DfuState.error;
      default:
        return DfuState.unknown;
    }
  }
}
