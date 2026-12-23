import '../utils/app_text.dart';
import 'dart:io';

class WebView2CheckResult {
  final bool installed;
  final String? version;
  final String? installHint;

  const WebView2CheckResult({
    required this.installed,
    this.version,
    this.installHint,
  });
}

/// Best-effort check for Microsoft Edge WebView2 Runtime on Windows.
///
/// We avoid registry dependencies by checking common installation paths.
Future<WebView2CheckResult> checkWebView2Runtime() async {
  if (!Platform.isWindows) {
    return const WebView2CheckResult(installed: true);
  }

  const candidates = <String>[
    r'C:\Program Files (x86)\Microsoft\EdgeWebView\Application',
    r'C:\Program Files\Microsoft\EdgeWebView\Application',
  ];

  for (final base in candidates) {
    final dir = Directory(base);
    if (!await dir.exists()) continue;
    try {
      final versions = <String>[];
      await for (final ent in dir.list(followLinks: false)) {
        if (ent is! Directory) continue;
        final name = ent.path.split(Platform.pathSeparator).last;
        // Version folder looks like: 121.0.2277.128
        final ok = RegExp(r'^\d+\.\d+\.\d+\.\d+$').hasMatch(name);
        if (ok) versions.add(name);
      }
      if (versions.isNotEmpty) {
        versions.sort((a, b) => b.compareTo(a));
        return WebView2CheckResult(installed: true, version: versions.first);
      }
      // Directory exists but no version folders - treat as not installed.
    } catch (_) {
      // ignore and continue
    }
  }

  return WebView2CheckResult(
    installed: false,
    installHint: AppText.ui('需要安装 Microsoft Edge WebView2 Runtime。\n') +
        AppText.ui('下载：https://developer.microsoft.com/microsoft-edge/webview2/'),
  );
}
