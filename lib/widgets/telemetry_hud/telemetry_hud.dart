export 'telemetry_hud_attitude.dart';
export 'telemetry_hud_map_tools.dart';
export 'telemetry_hud_models.dart';
export 'telemetry_hud_right_rail.dart';
export 'telemetry_hud_settings_sheet.dart';
export 'telemetry_hud_side_panel.dart';
export 'telemetry_hud_theme.dart';
export 'telemetry_hud_top_bar.dart';

import 'telemetry_hud_top_bar.dart';
import 'telemetry_hud_side_panel.dart';
import 'telemetry_hud_theme.dart';

/// 兼容旧代码。
const double kPhoneTelemetrySidePanelWidth = TelemetryHudTheme.sidePanelWidthCompact;
const double kPhoneTelemetryTopBarHeight = TelemetryHudTheme.topBarHeight;

@Deprecated('Use TelemetryHudTopBar')
typedef PhoneTelemetryTopBar = TelemetryHudTopBar;

@Deprecated('Use TelemetryHudSidePanel')
typedef PhoneTelemetrySidePanel = TelemetryHudSidePanel;
