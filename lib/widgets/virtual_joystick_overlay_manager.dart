import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/connection_status_provider.dart';
import '../providers/telemetry_provider.dart';
import '../services/connection_service.dart' show ConnectionService;
import '../services/rc_overlay_settings_notifier.dart';
import '../services/rc_input_auto_start_service.dart';
import '../services/storage_service.dart';
import 'virtual_joystick_overlay.dart';

/// 虚拟摇杆层：直接作为 Stack 子节点渲染，不使用 Overlay。
/// 使用 IgnorePointer 确保只有摇杆圆和拖动手柄接收触摸，其余区域穿透到底层。
class VirtualJoystickOverlayManager extends StatefulWidget {
  const VirtualJoystickOverlayManager({
    super.key,
    this.navigatorKey,
    this.modalBarrierDepth,
  });

  final GlobalKey<NavigatorState>? navigatorKey;

  /// 与 [ElrsTransmitterControlOverlayManager.modalBarrierDepth] 相同：有系统/Apply对话框时让出命中测试。
  final ValueListenable<int>? modalBarrierDepth;

  @override
  State<VirtualJoystickOverlayManager> createState() =>
      _VirtualJoystickOverlayManagerState();
}

class _VirtualJoystickOverlayManagerState
    extends State<VirtualJoystickOverlayManager> {
  final StorageService _storage = StorageService();
  double _offsetDx = 0.0;
  double _offsetDy = 0.0;
  bool _storageReady = false;

  void _onPositionChanged(double dx, double dy) {
    _offsetDx = dx;
    _offsetDy = dy;
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _initStorage();
  }

  bool _keyboardOnlyUiHidden() {
    try {
      if (!Platform.isWindows && !Platform.isMacOS && !Platform.isLinux) {
        return false;
      }
    } catch (_) {
      return false;
    }
    return _storage.getBool(StorageService.keyVirtualJoystickKeyboardEnabled,
            false) &&
        _storage.getVirtualJoystickKeyboardHideUi();
  }

  Future<void> _initStorage() async {
    await RcInputAutoStartService.ensureLaunchResetDone();
    if (!_storage.isInitialized) {
      await _storage.init();
    }
    if (mounted) {
      setState(() {
        _storageReady = true;
        _offsetDx = _storage.getDouble('virtual_joystick_offset_dx', 0.0);
        _offsetDy = _storage.getDouble('virtual_joystick_offset_dy', 0.0);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Selector<ConnectionStatusProvider, bool>(
      selector: (_, p) => p.isConnected,
      builder: (context, connected, _) {
        return ListenableBuilder(
          listenable: RcOverlaySettingsNotifier.instance,
          builder: (context, _) {
            if (!_storageReady) return const SizedBox.shrink();

            final rcMode =
                _storage.getString(StorageService.keyRcInputMode) ?? 'mavlink';
            final enabled = _storage.getVirtualJoystickEnabled();
            final connectionService = ConnectionService();
            final shouldShow =
                rcMode != 'elrs' && enabled && connected;

            if (!shouldShow) return const SizedBox.shrink();
            final telemetryProvider =
                Provider.of<TelemetryProvider>(context, listen: false);

            final keyboardOnlyUiHidden = _keyboardOnlyUiHidden();
            final screenHeight = MediaQuery.sizeOf(context).height;
            final joystickHeight = (screenHeight * 0.25).clamp(80.0, 160.0);
            final isRoverBoatMode =
                (_storage.getString('virtual_joystick_ui_mode') ?? 'pro') ==
                    'simple';
            final rawOverlayH = joystickHeight + (isRoverBoatMode ? 240 : 280);
            final overlayHeight = keyboardOnlyUiHidden
                ? 0.0
                : math
                    .min(rawOverlayH, screenHeight * 0.58)
                    .clamp(220.0, screenHeight);

            final overlay = VirtualJoystickOverlay(
              connectionService: connectionService,
              telemetryProvider: telemetryProvider,
              overlayHeight: overlayHeight,
              joystickHeight: keyboardOnlyUiHidden ? 0.0 : joystickHeight,
              onPositionChanged: _onPositionChanged,
            );

            final stack = keyboardOnlyUiHidden
                ? Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      const IgnorePointer(child: SizedBox.expand()),
                      IgnorePointer(child: overlay),
                    ],
                  )
                : Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      const IgnorePointer(
                        child: SizedBox.expand(),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: overlayHeight,
                        child: Transform.translate(
                          offset: Offset(_offsetDx, -_offsetDy),
                          child: overlay,
                        ),
                      ),
                    ],
                  );

            final depth = widget.modalBarrierDepth;
            if (depth == null) return stack;
            return ValueListenableBuilder<int>(
              valueListenable: depth,
              builder: (context, d, child) => IgnorePointer(
                ignoring: d > 0,
                child: child,
              ),
              child: stack,
            );
          },
        );
      },
    );
  }
}
