import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;

/// 桌面端（Windows / macOS / Linux），不含 Android / iOS / Web。
bool get isDesktopPlatform {
  if (kIsWeb) return false;
  try {
    return Platform.isWindows || Platform.isMacOS || Platform.isLinux;
  } catch (_) {
    return false;
  }
}
