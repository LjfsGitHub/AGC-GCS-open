import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Windows 原生层（如 WM_CLOSE MessageBox）使用的文案，与 [AppLocalizations] 同步。
const MethodChannel _kWindowsHostChannel =
    MethodChannel('com.agc.groundcontrol/windows_host');

Future<void> syncWindowsExitConfirmDialogStrings({
  required String title,
  required String message,
}) async {
  if (kIsWeb) return;
  if (defaultTargetPlatform != TargetPlatform.windows) return;
  try {
    await _kWindowsHostChannel.invokeMethod<void>(
      'setExitConfirmStrings',
      <String, dynamic>{
        'title': title,
        'message': message,
      },
    );
  } catch (e, st) {
    assert(() {
      debugPrint('syncWindowsExitConfirmDialogStrings: $e\n$st');
      return true;
    }());
  }
}

/// Windows 下强制结束进程，避免 WinRT/GStreamer 清理阻塞导致僵尸进程占用单实例锁。
Future<void> requestWindowsForceExit() async {
  if (kIsWeb) return;
  if (defaultTargetPlatform != TargetPlatform.windows) return;
  try {
    await _kWindowsHostChannel.invokeMethod<void>('forceExit');
  } catch (_) {
    // forceExit 调用 ExitProcess，通道可能等不到响应；忽略即可。
  }
}
