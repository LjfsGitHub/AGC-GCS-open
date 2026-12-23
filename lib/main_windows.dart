import 'package:agc_flutter/features/rtk/rtk_windows_binding.dart';
import 'package:agc_flutter/main.dart' show agcSharedApplicationEntry;
import 'package:agc_flutter/utils/release_log_policy.dart';
import 'package:flutter/widgets.dart';

/// Windows 桌面构建请使用：
/// `flutter run -d windows --target=lib/main_windows.dart`
/// `flutter build windows --target=lib/main_windows.dart`
///
/// 以便在 import 图中包含 RTK/NTRIP（[RtkWindowsInit.register]），移动端默认 [lib/main.dart] 不包含。
void main() async {
  await runWithReleaseLogPolicy(() async {
    WidgetsFlutterBinding.ensureInitialized();
    RtkWindowsInit.register();
    // GStreamer / 存储 / 登录等均在 [agcSharedApplicationEntry] 内首帧之后异步完成，勿在此阻塞。
    await agcSharedApplicationEntry();
  });
}
