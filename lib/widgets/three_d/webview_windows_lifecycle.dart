import 'package:flutter/widgets.dart';
import 'package:webview_windows/webview_windows.dart' as wvw;

/// 延后释放 `webview_windows` 控制器，避免窗口过程访问已释放的原生对象。
///
/// 崩溃取证（2026-11-19，WER / CrashDumps）：
/// 应用在 Flutter 3.41.9 + Windows 上偶发闪退，事件日志记录为
///   出错模块 `flutter_windows.dll`，异常代码 `0xc0000005`，偏移 `0x391c6`，
///   同一进程随后再报 `0xc000041d`（用户回调内未处理异常）。
/// 两次崩溃（19:08 / 21:12）偏移完全一致，属确定性缺陷，落点在引擎窗口过程的
/// 消息派发一侧。
///
/// 触发路径：`WebviewController.dispose()` 与 Flutter 树里 `wvw.Webview` 的
/// unmount 竞争。webview_windows 的 dispose 会同步销毁 WebView2 控制器并撤销
/// 宿主 HWND 的子类化，而此刻 `Webview` element 往往还没 detach；下一条窗口消息
/// 到达时引擎仍按旧 HWND 派发，访问已释放对象即 AV。`_retryLoad()` 这类
/// 「先 dispose 再 setState 重建」的写法命中最频繁。
///
/// 这里把真正的释放推迟两帧：第一帧等 `Webview` element unmount，第二帧等其
/// detach 的原生回调走完。进程退出等极端场景下回调可能不执行，表现为一次
/// 控制器泄漏 —— 代价远小于崩溃。
void disposeWinWebviewDeferred(wvw.WebviewController? controller) {
  if (controller == null) return;
  final binding = WidgetsBinding.instance;

  void release() {
    try {
      controller.dispose();
    } catch (_) {
      // 原生宿主窗口已销毁时 dispose 会抛，属预期路径，忽略。
    }
  }

  binding.addPostFrameCallback((_) {
    binding.addPostFrameCallback((_) => release());
    binding.scheduleFrame();
  });
  binding.scheduleFrame();
}
