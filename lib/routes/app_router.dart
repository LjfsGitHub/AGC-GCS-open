import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'dart:async';

import '../providers/telemetry_provider.dart';

import '../screens/connection_settings_screen.dart';
import '../screens/data_analysis_screen.dart';
import '../screens/find_aircraft_screen.dart';
import '../screens/flight_record_screen.dart';
import '../widgets/ai_assistant_floating_window.dart';
import '../screens/doc_webview_screen.dart';
import '../screens/flight_control_settings_router_screen.dart';
import '../services/fc_settings_param_manifest.dart';
import '../screens/ground_station_screen.dart';
import '../utils/mobile_orientation_helper.dart';
import '../screens/interface_settings_screen.dart';
import '../screens/language_settings_screen.dart';
import '../screens/flight_control_settings/firmware_update_settings.dart';
import '../screens/mobile_hub_screen.dart';
import '../screens/forum_post_detail_screen.dart';
import '../screens/telemetry_settings_screen.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';
import '../utils/app_text.dart';

class AppRouter {
  AppRouter._();

  static GoRouter createRouter({
    required GlobalKey<NavigatorState> navigatorKey,
    List<NavigatorObserver> observers = const [],
  }) {
    return GoRouter(
      navigatorKey: navigatorKey,
      observers: observers,
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          name: 'root',
          builder: (context, state) => const AgcAdaptiveRootScreen(),
        ),
        GoRoute(
          path: '/telemetry',
          name: 'telemetry',
          builder: (context, state) {
            final qp = state.uri.queryParameters;
            return _PhoneTelemetryEntry(
              initialOpenMissionPlanning: _queryFlag(qp['mission']),
              initialShowSitlSheet: _queryFlag(qp['sitl']),
            );
          },
        ),
        GoRoute(
          path: '/ai-assistant',
          name: 'aiAssistant',
          builder: (context, state) => AIAssistantFloatingWindow(
            standalone: true,
            screenContext: null,
            onClose: () => context.pop(),
          ),
        ),
        GoRoute(
          path: '/find-aircraft',
          name: 'findAircraft',
          builder: (context, state) =>
              FindAircraftScreen(onBack: () => context.pop()),
        ),
        GoRoute(
          path: '/analysis',
          name: 'analysis',
          builder: (context, state) =>
              DataAnalysisScreen(onBack: () => context.pop()),
        ),
        GoRoute(
          path: '/analysis/flight-record',
          name: 'analysisFlightRecord',
          builder: (context, state) => _SettingsPushShell(
            title: AppText.tr('飞行记录', 'Flight log'),
            child: FlightRecordScreen(onBack: () => context.pop()),
          ),
        ),
        GoRoute(
          path: '/settings/connection',
          name: 'settingsConnection',
          builder: (context, state) => _SettingsPushShell(
            title: AppText.tr('连接设置', 'Connection settings'),
            child: ConnectionSettingsScreen(onBack: () => context.pop()),
          ),
        ),
        GoRoute(
          path: '/settings/interface',
          name: 'settingsInterface',
          builder: (context, state) => InterfaceSettingsScreen(
            embedded: false,
            onBack: () => context.pop(),
          ),
        ),
        GoRoute(
          path: '/settings/telemetry',
          name: 'settingsTelemetry',
          builder: (context, state) => TelemetrySettingsScreen(
            embedded: false,
            onBack: () => context.pop(),
          ),
        ),
        GoRoute(
          path: '/settings/language',
          name: 'settingsLanguage',
          builder: (context, state) => LanguageSettingsScreen(
            embedded: false,
            onBack: () => context.pop(),
          ),
        ),
        GoRoute(
          path: '/settings/flight-control',
          name: 'settingsFlightControl',
          builder: (context, state) {
            final screen = state.uri.queryParameters['screen'];
            final action = state.uri.queryParameters['action'];
            final preferMsp = state.uri.queryParameters['prefer'] == 'msp';
            return _SettingsPushShell(
              title: AppText.tr('飞控设置', 'Flight controller settings'),
              child: FlightControlSettingsRouterScreen(
                onBack: () => context.pop(),
                initialScreenId: screen == FcSettingsScreenId.quickSettings
                    ? FcSettingsScreenId.quickSettings
                    : null,
                initialAction: action == FcSettingsEntryAction.downloadConfig
                    ? FcSettingsEntryAction.downloadConfig
                    : null,
                preferMsp: preferMsp,
              ),
            );
          },
        ),
        GoRoute(
          path: '/settings/firmware-update',
          name: 'settingsFirmwareUpdate',
          builder: (context, state) => AgcPageScaffold(
            title: AppLocalizations.of(context)!.upgradeFirmware,
            accentColor: AgcPalette.flightControl,
            body: LayoutBuilder(
              builder: (context, constraints) => SizedBox(
                width: constraints.maxWidth,
                height: constraints.maxHeight,
                child: FirmwareUpdateSettings(onBack: () => context.pop()),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/doc',
          name: 'doc',
          builder: (context, state) {
            final rawUrl = state.uri.queryParameters['url'] ?? '';
            // 只接受文档站地址；否则 /doc?url=https://任意站点 会变成
            // 可加载任意页面的内置浏览器（Guideline 2.5.6 / 4.2）。
            final host = Uri.tryParse(rawUrl)?.host ?? '';
            final url = host == 'doc.example.com' ? rawUrl : '';
            final title = state.uri.queryParameters['title'];
            return DocWebViewScreen(url: url, title: title);
          },
        ),
        GoRoute(
          path: '/forum/post/:id',
          name: 'forumPost',
          builder: (context, state) {
            final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
            return ForumPostDetailScreen(postId: id);
          },
        ),
      ],
    );
  }
}

bool _queryFlag(String? value) {
  if (value == null) return false;
  final v = value.trim().toLowerCase();
  return v == '1' || v == 'true' || v == 'yes';
}

/// 进入遥测路由时立即锁横屏，再挂载地站页。
class _PhoneTelemetryEntry extends StatefulWidget {
  const _PhoneTelemetryEntry({
    this.initialOpenMissionPlanning = false,
    this.initialShowSitlSheet = false,
  });

  final bool initialOpenMissionPlanning;
  final bool initialShowSitlSheet;

  @override
  State<_PhoneTelemetryEntry> createState() => _PhoneTelemetryEntryState();
}

class _PhoneTelemetryEntryState extends State<_PhoneTelemetryEntry> {
  bool _depsInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_depsInitialized) return;
    _depsInitialized = true;
    context.read<TelemetryProvider>().ensureFullInit();
  }

  @override
  void initState() {
    super.initState();
    unawaited(MobileOrientationHelper.lockLandscapeForGroundStation());
  }

  @override
  void dispose() {
    // Route-level safety net: whenever the phone telemetry/map route leaves the
    // tree, restore the user's global orientation policy so the next page does
    // not inherit the map's forced landscape lock.
    unawaited(MobileOrientationHelper.restoreAfterPhoneTelemetry());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GroundStationScreen(
      phoneTelemetryMode: true,
      initialOpenMissionPlanning: widget.initialOpenMissionPlanning,
      initialShowSitlSheet: widget.initialShowSitlSheet,
    );
  }
}

/// 尚未扁平化的设置页：临时全屏壳，待后续迁移 AgcPageScaffold。
class _SettingsPushShell extends StatelessWidget {
  const _SettingsPushShell({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: child,
    );
  }
}
