import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

import '../providers/auth_provider.dart';
import '../services/automation/agc_automation_bridge_stub.dart'
    if (dart.library.io) '../services/automation/agc_automation_bridge_io.dart'
    as agc_automation;
import '../services/api_service.dart';
import '../services/rc_input_auto_start_service.dart';
import '../services/storage_service.dart';
import 'agc_user_interaction_gate.dart';
import 'orientation_policy.dart';

/// Runs non-critical startup tasks after the first frame.
class AgcStartupScheduler {
  AgcStartupScheduler._();

  static Future<void> runDeferred(AuthProvider authProvider) async {
    Timer.run(() {
      unawaited(_runEarlyStartup(authProvider));
    });

    AgcUserInteractionGate.runAfterFirstInteraction(
      () {
        Timer(const Duration(seconds: 8), () {
          unawaited(() async {
            try {
              await authProvider
                  .refreshSessionFromServer()
                  .timeout(const Duration(seconds: 8));
            } catch (e) {
              debugPrint('[Auth] refresh session failed: $e');
            }
          }());
        });
      },
      fallbackDelay: const Duration(seconds: 25),
    );

    if (Platform.isWindows) {
      // 自动化实测：设 AGC_AUTOMATION_BRIDGE=1 时立刻开桥，不等用户交互。
      final forceBridge =
          (const String.fromEnvironment('AGC_AUTOMATION_BRIDGE', defaultValue: '') ==
              '1') ||
          ((Platform.environment['AGC_AUTOMATION_BRIDGE'] ?? '') == '1');
      if (forceBridge) {
        unawaited(agc_automation.agcStartAutomationBridgeIfNeeded());
      } else {
        AgcUserInteractionGate.runAfterFirstInteraction(
          () => unawaited(agc_automation.agcStartAutomationBridgeIfNeeded()),
          fallbackDelay: const Duration(seconds: 15),
        );
      }
    }
  }

  static Future<void> _runEarlyStartup(AuthProvider authProvider) async {
    final storage = StorageService();
    try {
      await storage.init().timeout(const Duration(seconds: 4));
    } catch (e) {
      debugPrint('[Startup] storage init failed: $e');
    }

    try {
      await authProvider.restoreLocalSession().timeout(const Duration(seconds: 1));
    } catch (e) {
      debugPrint('[Startup] local auth restore failed: $e');
    }

    try {
      await RcInputAutoStartService.resetEnabledOnLaunch()
          .timeout(const Duration(seconds: 2));
    } catch (e) {
      debugPrint('[Startup] RC auto-start reset failed: $e');
    }

    try {
      final view = PlatformDispatcher.instance.views.first;
      final logicalShortestSide =
          view.physicalSize.shortestSide / view.devicePixelRatio;
      final orientationMode = storage.getInterfaceOrientationMode();
      await OrientationPolicy.applyStartupPolicy(
        logicalShortestSide: logicalShortestSide,
        orientationMode: orientationMode,
      ).timeout(const Duration(seconds: 3));
    } catch (e) {
      debugPrint('[Startup] orientation policy failed: $e');
    }

    try {
      ApiService().init();
    } catch (e) {
      debugPrint('[Startup] api init failed: $e');
    }
  }
}
