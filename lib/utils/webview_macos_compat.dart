import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// macOS 的 webview_flutter_wkwebview 尚未实现 setBackgroundColor / setOpaque。
bool get webViewBackgroundColorSupported => kIsWeb || !Platform.isMacOS;

void applyWebViewBackgroundColor(WebViewController controller, Color color) {
  if (webViewBackgroundColorSupported) {
    controller.setBackgroundColor(color);
  }
}
