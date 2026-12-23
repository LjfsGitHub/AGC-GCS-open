import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/crsf_usb_provider.dart';
import '../services/rc_overlay_settings_notifier.dart';
import '../services/storage_service.dart';
import 'elrs_transmitter_control_overlay.dart';

/// ELRS 高频头摇杆层：与 [VirtualJoystickOverlayManager] 二选一互斥（由 [rc_input_mode] 与开关控制）。
class ElrsTransmitterControlOverlayManager extends StatefulWidget {
  const ElrsTransmitterControlOverlayManager({
    super.key,
    this.navigatorKey,
    this.modalBarrierDepth,
  });

  final GlobalKey<NavigatorState>? navigatorKey;

  /// 非 [PageRoute] 的模态层（对话框等）数量；>0 时整层 [IgnorePointer]，避免盖住 Navigator 上的弹窗。
  final ValueListenable<int>? modalBarrierDepth;

  @override
  State<ElrsTransmitterControlOverlayManager> createState() =>
      _ElrsTransmitterControlOverlayManagerState();
}

class _ElrsTransmitterControlOverlayManagerState
    extends State<ElrsTransmitterControlOverlayManager> {
  final StorageService _storage = StorageService();
  bool _ready = false;
  double _offsetDx = 0.0;
  double _offsetDy = 0.0;

  void _onPositionChanged(double dx, double dy) {
    _offsetDx = dx;
    _offsetDy = dy;
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    if (!_storage.isInitialized) {
      await _storage.init();
    }
    if (mounted) {
      setState(() {
        _ready = true;
        _offsetDx = _storage.getDouble('elrs_overlay_offset_dx', 0.0);
        _offsetDy = _storage.getDouble('elrs_overlay_offset_dy', 0.0);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const SizedBox.shrink();
    }

    return ListenableBuilder(
      listenable: RcOverlaySettingsNotifier.instance,
      builder: (context, _) {
        return Consumer<CrsfUsbProvider>(
          builder: (context, crsf, _) {
            final mode =
                _storage.getString(StorageService.keyRcInputMode) ?? 'mavlink';
            final elrsOn = _storage.getBool(
                StorageService.keyElrsTransmitterControlEnabled, false);
            final show = mode == 'elrs' && elrsOn;

            if (!show) return const SizedBox.shrink();

            final screenHeight = MediaQuery.sizeOf(context).height;
            final joystickHeight = (screenHeight * 0.25).clamp(80.0, 160.0);
            final rawOverlayH = joystickHeight + 280;
            final overlayHeight = math
                .min(rawOverlayH, screenHeight * 0.58)
                .clamp(220.0, screenHeight);

            final stack = Stack(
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
                    child: ElrsTransmitterControlOverlay(
                      overlayHeight: overlayHeight,
                      joystickHeight: joystickHeight,
                      navigatorKey: widget.navigatorKey,
                      onPositionChanged: _onPositionChanged,
                    ),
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
