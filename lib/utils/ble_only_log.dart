import 'package:flutter/foundation.dart';

import 'agc_log.dart';
import 'ble_param_diag.dart';
import '../utils/app_text.dart';

/// BLE 专用日志：仅收集/打印 BLE 接收、发送、解析、参数相关日志，便于排查丢包。
/// - 开启「仅 BLE 日志」后，会替换 debugPrint 为空操作，控制台只显示 BLE 相关行。
/// - 所有 BLE 日志包含：原始数据(hex)、分包、解析、参数回调等，可通过 getLogText() 复制。
/// - Release 下全部静默。
class BleOnlyLog {
  BleOnlyLog._();

  static final List<String> _lines = [];
  static const int _maxLines = 15000;

  /// Debug 下是否默认开启「仅 BLE 日志」（main 启动时若为 true 会屏蔽其他控制台输出）
  static const bool kDefaultBleOnlyInDebug = true;

  /// 为 true 时，已通过 [enableBleOnlyMode] 替换 debugPrint，控制台只打 BLE 日志
  static bool get bleOnlyMode => _bleOnlyMode;
  static bool _bleOnlyMode = false;

  static void Function(String?, {int? wrapWidth})? _savedDebugPrint;

  /// 开启「仅 BLE 日志」：屏蔽其他 debugPrint，BLE 日志用 print() 直接打到 Xcode 控制台
  static void enableBleOnlyMode() {
    if (!kDebugMode || _bleOnlyMode) return;
    _bleOnlyMode = true;
    _savedDebugPrint ??= debugPrint;
    // 屏蔽普通 debugPrint，但放行参数排查专用行（见 [BleParamDiag.tag]）
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null && message.contains(BleParamDiag.tag)) {
        AgcLog.d(message);
      }
    };
    AgcLog.d(AppText.ui('[BLE仅日志] 已开启：以下仅 BLE 收发/分包/解析/参数，请从 Xcode 控制台复制'));
  }

  /// 关闭「仅 BLE 日志」，恢复默认 debugPrint
  static void disableBleOnlyMode() {
    if (!_bleOnlyMode) return;
    _bleOnlyMode = false;
    if (_savedDebugPrint != null) {
      debugPrint = _savedDebugPrint!;
    }
  }

  /// 记录一条 BLE 相关日志：Debug 下输出到控制台，便于直接复制
  static void log(String message) {
    if (!kDebugMode) return;
    final line = '${DateTime.now().toIso8601String()} $message';
    _lines.add(line);
    if (_lines.length > _maxLines) _lines.removeAt(0);
    AgcLog.d(message);
  }

  /// 返回当前收集到的全部 BLE 日志（可复制给开发者）
  static String getLogText() => _lines.join('\n');

  /// 清空已收集的日志
  static void clear() => _lines.clear();

  static int get lineCount => _lines.length;
}
