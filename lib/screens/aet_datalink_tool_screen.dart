import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../providers/telemetry_provider.dart';
import '../services/aet_datalink_service.dart';
import '../theme/agc_tokens.dart';
import 'aet_datalink_screen.dart';

/// 工具 Tab「飞蛋数传」独立页（HubToolPageShell 内嵌）。
class AetDatalinkToolScreen extends StatefulWidget {
  const AetDatalinkToolScreen({super.key});

  @override
  State<AetDatalinkToolScreen> createState() => _AetDatalinkToolScreenState();
}

class _AetDatalinkToolScreenState extends State<AetDatalinkToolScreen> {
  AetDatalinkService? _service;

  @override
  void dispose() {
    _service?.dispose();
    _service = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    // connectionService 是稳定引用，用 read 即可；只订阅 isConnected 变化。
    final tp = context.read<TelemetryProvider>();
    _service ??= AetDatalinkService(tp.connectionService);
    final connected = context.select<TelemetryProvider, bool>(
        (provider) => provider.connectionService.isConnected);

    return ChangeNotifierProvider<AetDatalinkService>.value(
      value: _service!,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!connected)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Text(
                loc.aetDatalinkRequiresConnection,
                style: const TextStyle(
                  color: AgcStatus.warning,
                  fontSize: AgcType.bodySmall,
                ),
              ),
            ),
          const Expanded(child: AetDatalinkScreen()),
        ],
      ),
    );
  }
}
