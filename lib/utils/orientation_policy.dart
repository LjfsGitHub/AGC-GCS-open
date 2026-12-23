import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum AppOrientationClass {
  phone,
  tablet,
  desktop,
}

class OrientationPolicy {
  OrientationPolicy._();

  static const int modeAutoRotate = 0;
  static const int modePortraitOnly = 1;
  static const int modeLandscapeOnly = 2;

  static const bool forcePortraitDebug =
      bool.fromEnvironment('AGC_FORCE_PORTRAIT', defaultValue: false);

  /// 上次真正下发给平台的方向列表。
  ///
  /// 从地图返回首页时，route dispose、页面 dispose、PopScope 都会请求恢复
  /// 用户方向策略；重复调用 setPreferredOrientations 会让系统反复调整方向，
  /// 视觉上就是「横竖转了两次」。所有方向设置统一走 [applyOrientations] 去重。
  static List<DeviceOrientation>? _lastAppliedOrientations;

  static bool _sameOrientations(
    List<DeviceOrientation>? a,
    List<DeviceOrientation> b,
  ) {
    if (a == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// 方向设置的唯一入口：与当前生效方向相同则跳过平台调用。
  static Future<void> applyOrientations(
    List<DeviceOrientation> orientations,
  ) async {
    if (_sameOrientations(_lastAppliedOrientations, orientations)) return;
    _lastAppliedOrientations =
        List<DeviceOrientation>.unmodifiable(orientations);
    await SystemChrome.setPreferredOrientations(orientations);
  }

  static bool get _isMobilePlatform {
    if (kIsWeb) return false;
    try {
      return Platform.isAndroid || Platform.isIOS;
    } catch (_) {
      return false;
    }
  }

  static AppOrientationClass classifyByLogicalShortestSide(double shortestSide) {
    if (!_isMobilePlatform) return AppOrientationClass.desktop;
    if (shortestSide < 600) return AppOrientationClass.phone;
    return AppOrientationClass.tablet;
  }

  static Future<void> applyStartupPolicy({
    required double logicalShortestSide,
    int orientationMode = modeAutoRotate,
    bool? forcePortrait,
  }) async {
    final klass = classifyByLogicalShortestSide(logicalShortestSide);
    final portrait = forcePortrait ?? (kDebugMode && forcePortraitDebug);
    if (!_isMobilePlatform) {
      return;
    }
    if (portrait) {
      await applyOrientations(const [
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
      return;
    }

    if (orientationMode == modePortraitOnly) {
      await applyOrientations(const [
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
      return;
    }

    if (orientationMode == modeLandscapeOnly) {
      await applyOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      return;
    }

    // 默认自动旋转（手机/平板都允许横竖屏）。
    switch (klass) {
      case AppOrientationClass.phone:
      case AppOrientationClass.tablet:
        await applyOrientations(const [
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown,
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
        break;
      case AppOrientationClass.desktop:
        break;
    }
  }

  static Future<void> restoreDefaultForCurrentDevice({
    required double logicalShortestSide,
    int orientationMode = modeAutoRotate,
  }) {
    return applyStartupPolicy(
      logicalShortestSide: logicalShortestSide,
      orientationMode: orientationMode,
    );
  }
}
