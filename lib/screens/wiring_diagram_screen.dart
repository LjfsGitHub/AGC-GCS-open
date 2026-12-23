import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../models/frame_parameter_config.dart';
import '../providers/telemetry_provider.dart';
import '../protocol/mavlink_command_builder.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';
import 'doc_webview_screen.dart';

/// 接线示意图页面（委托 [DocWebViewScreen] 加载飞蛋文档中心）。
class WiringDiagramScreen extends StatelessWidget {
  final FlightControllerModel flightControllerModel;
  final String url;

  const WiringDiagramScreen({
    super.key,
    required this.flightControllerModel,
    required this.url,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ap = Provider.of<TelemetryProvider>(context, listen: false)
        .telemetryData
        .autopilotType;
    if (ap == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
      return AgcPageScaffold(
        title: l10n.wiringDiagramTitle,
        accentColor: AgcPalette.flightControl,
        body: AgcEmptyState(
          icon: Icons.cable_outlined,
          title: l10n.wiringDiagramTitle,
          message: l10n.wiringDiagramPx4Message,
        ),
      );
    }
    return DocWebViewScreen(url: url, showAppBar: true, title: flightControllerModel.displayName);
  }
}
