import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'orientation_policy.dart';
import 'agc_system_ui.dart';
import '../services/storage_service.dart';

/// 手机端与地站横屏之间的方向切换（平板/桌面不处理）。
class MobileOrientationHelper {
  MobileOrientationHelper._();

  static bool get isMobilePlatform {
    if (kIsWeb) return false;
    try {
      return Platform.isAndroid || Platform.isIOS;
    } catch (_) {
      return false;
    }
  }

  static bool isMobilePhone(BuildContext context) {
    if (!isMobilePlatform) return false;
    return MediaQuery.sizeOf(context).shortestSide < 600;
  }

  /// 默认延迟：pop 转场刚开始时恢复方向，让旋转与页面退出动画同步完成。
  /// 太早（0ms）会与转场首帧打架，太晚（等 dispose）会先看到横屏首页再转竖。
  static const Duration _restoreDelay = Duration(milliseconds: 120);

  /// 是否正在离开地图/遥测页。
  ///
  /// 退出过程中系统开始旋转，WidgetsBindingObserver.didChangeMetrics 会被回调；
  /// 若此时仍执行 ensureLandscapeIfPortrait()，会把方向又锁回横屏，
  /// 于是出现「横 → 竖 → 横 → 竖」的两次旋转。
  static bool _leavingGroundStation = false;
  static bool get isLeavingGroundStation => _leavingGroundStation;

  static Future<void>? _pendingOrientationRestore;
  static bool _restoreDone = false;

  /// 进入离开流程：只标记一次，同时重置「已恢复」标记。
  static void beginLeavingGroundStation() {
    if (!_leavingGroundStation) {
      _restoreDone = false;
    }
    _leavingGroundStation = true;
  }

  /// 手机端锁定竖屏（表单类界面用）。
  static Future<void> lockPortraitOnMobilePhone(BuildContext context) async {
    if (!isMobilePhone(context)) return;
    await OrientationPolicy.applyOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
  }

  /// 恢复应用默认方向策略（当前默认四向自动旋转）。
  static Future<void> restoreAppLandscape() async {
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    final logicalShortestSide =
        view.physicalSize.shortestSide / view.devicePixelRatio;
    final storage = StorageService();
    if (!storage.isInitialized) {
      await storage.init();
    }
    final orientationMode = storage.getInterfaceOrientationMode();
    await OrientationPolicy.restoreDefaultForCurrentDevice(
      logicalShortestSide: logicalShortestSide,
      orientationMode: orientationMode,
    );
  }

  /// 合并的恢复任务：route dispose / 页面 dispose / PopScope 可能同时请求，
  /// 这里保证只排队一次、只下发一次方向切换，避免来回旋转。
  static Future<void> scheduleOrientationRestore({
    Duration delay = _restoreDelay,
  }) {
    if (!isMobilePlatform) return Future<void>.value();
    beginLeavingGroundStation();
    if (_restoreDone) return Future<void>.value();
    final pending = _pendingOrientationRestore;
    if (pending != null) return pending;
    final task = Future<void>.delayed(delay, () async {
      await restoreAppLandscape();
      await AgcSystemUi.applyImmersiveFullscreen();
    }).whenComplete(() {
      _pendingOrientationRestore = null;
      _restoreDone = true;
    });
    _pendingOrientationRestore = task;
    return task;
  }

  /// 遥测全屏 / 地图主界面：仅允许横屏（左右可切换）。
  static Future<void> lockLandscapeForTelemetry() async {
    await lockLandscapeForGroundStation();
  }

  /// 地图主界面（地面站）：强制横屏，不受界面设置里「自动旋转/仅竖屏」影响。
  static Future<void> lockLandscapeForGroundStation() async {
    if (!isMobilePlatform) return;
    _leavingGroundStation = false;
    _restoreDone = false;
    await OrientationPolicy.applyOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  /// 若当前为竖屏则重新锁定横屏（子流程可能临时恢复了用户方向策略）。
  /// 正在退出地图时不执行，否则会把已经转竖的屏幕又拉回横屏。
  static Future<void> ensureLandscapeIfPortrait() async {
    if (!isMobilePlatform || _leavingGroundStation) return;
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    final w = view.physicalSize.width / view.devicePixelRatio;
    final h = view.physicalSize.height / view.devicePixelRatio;
    if (h > w) {
      await lockLandscapeForGroundStation();
    }
  }

  /// 手机遥测页：强制横屏（兼容旧调用）。
  static Future<void> lockLandscapeOnMobilePhone(BuildContext context) async {
    await lockLandscapeForTelemetry();
  }

  /// 从遥测返回 Hub：与 PopScope / route dispose 共用同一个合并恢复任务。
  static Future<void> restoreAfterPhoneTelemetry([BuildContext? context]) {
    return scheduleOrientationRestore();
  }

  static void restoreAfterPhoneTelemetryDeferred({
    Duration delay = _restoreDelay,
  }) {
    scheduleOrientationRestore(delay: delay);
  }
}
