import 'package:flutter/material.dart';

import 'package:agc_flutter/l10n/app_localizations.dart';
import '../config/app_breakpoints.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';
import 'analyze_tools_screen.dart';
import 'flight_record_screen.dart';

/// 数据分析索引：宫格列出各分析工具（离线可用，实时工具内部提示连接）。
class DataAnalysisScreen extends StatelessWidget {
  const DataAnalysisScreen({super.key, this.onBack});

  final VoidCallback? onBack;

  void _push(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final crossAxisCount = AppBreakpoints.isPhone(context) ? 2 : 3;

    final tiles = <Widget>[
      AgcFeatureTile(
        title: l10n.flightRecord,
        subtitle: l10n.hubDataSubtitle,
        icon: Icons.history,
        gradient: AgcPalette.hubTileGradients[4],
        onTap: () => _push(
          context,
          FlightRecordScreen(onBack: () => Navigator.of(context).pop()),
        ),
      ),
      AgcFeatureTile(
        title: l10n.mavlinkInspectorTitle,
        icon: Icons.travel_explore,
        gradient: AgcPalette.hubTileGradients[0],
        onTap: () => _push(
          context,
          AnalyzeToolsScreen(onBack: () => Navigator.of(context).pop()),
        ),
      ),
      AgcFeatureTile(
        title: l10n.vibrationAnalyzeTitle,
        icon: Icons.vibration,
        gradient: AgcPalette.hubTileGradients[1],
        onTap: () => _push(
          context,
          AnalyzeToolsScreen(onBack: () => Navigator.of(context).pop()),
        ),
      ),
    ];

    return AgcPageScaffold(
      title: l10n.dataAnalysis,
      onBack: onBack,
      accentColor: AgcPalette.data,
      body: GridView.count(
        padding: const EdgeInsets.symmetric(vertical: AgcSpacing.sm),
        crossAxisCount: crossAxisCount,
        mainAxisSpacing: AgcSpacing.md,
        crossAxisSpacing: AgcSpacing.md,
        childAspectRatio: 1.3,
        children: tiles,
      ),
    );
  }
}
