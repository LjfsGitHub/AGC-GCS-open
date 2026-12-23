import 'dart:async';

import 'package:flutter/foundation.dart';

/// 排查专用开关：`--dart-define=AGC_VERBOSE_LOG=true` 时 release 也保留日志。
/// 现场问题（如 BLE 拉参失败）没有日志就只能靠猜，这个开关让诊断包可复现。
const bool kAgcVerboseLog = bool.fromEnvironment('AGC_VERBOSE_LOG');

/// Release 构建下关闭 Dart 侧 [debugPrint] / [print] 输出。
void applyReleaseLogPolicy() {
  if (!kReleaseMode) return;
  if (kAgcVerboseLog) return;
  debugPrint = (String? message, {int? wrapWidth}) {};
}

/// Debug/Profile 直接执行 [body]；Release 在静默 Zone 中执行以吞掉 [print]。
Future<T> runWithReleaseLogPolicy<T>(Future<T> Function() body) {
  if (!kReleaseMode || kAgcVerboseLog) {
    return body();
  }
  applyReleaseLogPolicy();
  return runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      print: (self, parent, zone, line) {},
    ),
  );
}
