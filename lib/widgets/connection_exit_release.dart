import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/crsf_usb_provider.dart';
import '../services/connection_service.dart';

/// 应用退出（detached）时静默释放主连接、次要串口/网络与 CRSF USB。
class ConnectionExitRelease extends StatefulWidget {
  const ConnectionExitRelease({super.key, required this.child});

  final Widget child;

  @override
  State<ConnectionExitRelease> createState() => _ConnectionExitReleaseState();
}

class _ConnectionExitReleaseState extends State<ConnectionExitRelease>
    with WidgetsBindingObserver {
  bool _releasing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) {
      unawaited(_releaseAllConnections(reason: 'lifecycle_detached'));
    }
  }

  Future<void> _releaseAllConnections({required String reason}) async {
    if (_releasing) return;
    _releasing = true;
    debugPrint('🔌 [退出释放] 开始释放连接 ($reason)');
    try {
      final cs = ConnectionService();
      await cs.disconnectAllSecondaryTcp().timeout(
            const Duration(seconds: 2),
            onTimeout: () {},
          );
      await cs.disconnectSilently().timeout(
            const Duration(seconds: 2),
            onTimeout: () {},
          );
    } catch (e) {
      debugPrint('⚠️ [退出释放] ConnectionService: $e');
    }
    try {
      if (!mounted) return;
      final crsf = Provider.of<CrsfUsbProvider>(context, listen: false);
      await crsf.disconnect().timeout(
            const Duration(seconds: 2),
            onTimeout: () {},
          );
    } catch (e) {
      debugPrint('⚠️ [退出释放] CRSF USB: $e');
    }
    debugPrint('✅ [退出释放] 完成 ($reason)');
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
