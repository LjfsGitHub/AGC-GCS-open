import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'agc_user_interaction_gate.dart';

/// 移动端全屏策略：隐藏系统状态栏与导航栏（沉浸式），页面切换/回前台后自动恢复。
class AgcSystemUi {
  AgcSystemUi._();

  static bool get _isMobile {
    if (kIsWeb) return false;
    try {
      return Platform.isAndroid || Platform.isIOS;
    } catch (_) {
      return false;
    }
  }

  /// 隐藏系统状态栏与导航栏；桌面端无操作。
  static Future<void> applyImmersiveFullscreen() async {
    if (!_isMobile) return;
    try {
      await SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.immersiveSticky,
        overlays: [],
      );
      SystemChrome.setSystemUIOverlayStyle(
        const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
      );
    } catch (e) {
      debugPrint('AgcSystemUi.applyImmersiveFullscreen failed: $e');
    }
  }
}

/// 监听生命周期，在 [AppLifecycleState.resumed] 时重新应用沉浸式全屏。
class AgcImmersiveHost extends StatefulWidget {
  const AgcImmersiveHost({super.key, required this.child});

  final Widget child;

  @override
  State<AgcImmersiveHost> createState() => _AgcImmersiveHostState();
}

class _AgcImmersiveHostState extends State<AgcImmersiveHost>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AgcSystemUi.applyImmersiveFullscreen();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      AgcSystemUi.applyImmersiveFullscreen();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => AgcUserInteractionGate.markUserInteraction(),
      onPointerSignal: (event) {
        if (event is PointerScrollEvent) {
          AgcUserInteractionGate.markUserInteraction();
        }
      },
      child: widget.child,
    );
  }
}
