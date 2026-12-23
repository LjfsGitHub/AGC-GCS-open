import 'agc_log.dart';

/// BLE 参数加载排查专用日志标签，便于 `grep '[BLE_PARAM_DIAG]'` 与仅 BLE 日志模式共存。
class BleParamDiag {
  BleParamDiag._();

  static const String tag = '[BLE_PARAM_DIAG]';

  static void line(String message) {
    AgcLog.d('$tag $message');
  }
}
