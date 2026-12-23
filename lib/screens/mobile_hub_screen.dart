import 'dart:ui' show ImageFilter;

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../config/app_breakpoints.dart';
import '../features/rtk/rtk_platform_binding.dart';
import '../providers/auth_provider.dart';
import '../providers/connection_status_provider.dart';
import '../providers/forum_provider.dart';
import '../providers/telemetry_provider.dart';
import '../services/connection_service.dart';
import '../theme/agc_tokens.dart';
import '../services/fc_settings_param_manifest.dart';
import '../models/frame_parameter_config.dart';
import '../features/am32/screens/am32_configurator_screen.dart';
import '../widgets/hub/hub_tool_page_shell.dart';
import '../widgets/agc/agc.dart';
import '../widgets/agc/agc_glyph.dart';
import '../widgets/frosted_glass.dart';
import 'after_sales_screen.dart';
import 'feedback_screen.dart';
import 'forum_home_screen.dart';
import 'dtu_4g_settings_screen.dart';
import 'dtu_remote_assist_screen.dart';
import 'elrs_transmitter_settings_screen.dart';
import 'aet_datalink_tool_screen.dart';
import 'offline_map_download_screen.dart';
import 'remote_id_screen.dart';
import 'rid_scanner_screen.dart';
import 'system_settings_screen.dart';
import 'tutorial_screen.dart';
import 'uom_registration_screen.dart';
import 'flight_controller_manual_screen.dart';
import 'wiring_diagram_screen.dart';
import '../utils/app_update_checker.dart';
import '../utils/agc_startup_task_queue.dart';
import '../widgets/broadcast_marquee_bar.dart';
import '../providers/broadcast_ticker_provider.dart';

void _hubRequireConnection(BuildContext context, VoidCallback ifConnected) {
  final connected = context.read<ConnectionStatusProvider>().isConnected;
  if (connected) {
    ifConnected();
  } else {
    final l10n = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.connectDeviceFirst)),
    );
    context.push('/settings/connection');
  }
}

void _hubPushPage(BuildContext context, Widget page) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
}

void _hubPushTool(
  BuildContext context, {
  required String title,
  required Widget child,
  Color? accentColor,
}) {
  HubToolPageShell.push(
    context,
    title: title,
    accentColor: accentColor,
    child: child,
  );
}

void _hubOpenWiringDiagramPicker(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
  showAgcCenterSheet<void>(
    context: context,
    builder: (sheetContext) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(
              l10n.hubSelectFcModel,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          for (final model in FlightControllerModel.values)
            ListTile(
              title: Text(model.displayName),
              trailing: const Icon(Icons.chevron_right, size: 20),
              onTap: () {
                final url = model.wiringDiagramUrl;
                Navigator.of(sheetContext).pop();
                if (url == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content: Text(l10n.flightControllerManualNotAvailable)),
                  );
                  return;
                }
                _hubPushPage(
                  context,
                  WiringDiagramScreen(
                    flightControllerModel: model,
                    url: url,
                  ),
                );
              },
            ),
        ],
      );
    },
  );
}

class _HubToolsSection {
  const _HubToolsSection({required this.title, required this.tiles});

  final String title;
  final List<_HubFeatureSpec> tiles;
}

void _hubOpenAiTune(BuildContext context) {
  context.push('/ai-assistant');
}

List<_HubToolsSection> _buildHubToolsSections(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;

  return [
    _HubToolsSection(
      title: l10n.hubCommonTools,
      tiles: [
        _HubFeatureSpec(
          title: l10n.upgradeFirmware,
          subtitle: l10n.firmwareUpgradeDescription,
          icon: Icons.system_update,
          accent: AgcPalette.flightControl,
          onTap: () => context.push('/settings/firmware-update'),
        ),
        _HubFeatureSpec(
          title: l10n.hubAm32Configurator,
          subtitle: l10n.hubAm32ConfiguratorSubtitle,
          icon: Icons.settings_input_component_outlined,
          accent: AgcPalette.flightControl,
          onTap: () => _hubRequireConnection(context, () {
            _hubPushTool(
              context,
              title: l10n.hubAm32Configurator,
              accentColor: AgcPalette.flightControl,
              child: const Am32ConfiguratorScreen(),
            );
          }),
        ),
        _HubFeatureSpec(
          title: l10n.hubFindAircraft,
          subtitle: l10n.hubFindAircraftSubtitle,
          icon: Icons.my_location,
          accent: AgcPalette.data,
          onTap: () => context.push('/find-aircraft'),
        ),
        _HubFeatureSpec(
          title: l10n.dataAnalysis,
          subtitle: l10n.hubDataSubtitle,
          icon: Icons.analytics_outlined,
          accent: AgcPalette.data,
          onTap: () => context.push('/analysis'),
        ),
        _HubFeatureSpec(
          title: l10n.hubFlightSimulation,
          subtitle: l10n.hubFlightSimulationSubtitle,
          icon: Icons.flight_takeoff,
          accent: AgcPalette.mission,
          onTap: () => context.push('/telemetry?mission=1&sitl=1'),
        ),
        _HubFeatureSpec(
          title: l10n.dtuRemoteAssistTitle,
          subtitle: l10n.remoteAssistMenuSubtitle,
          icon: Icons.screen_share_outlined,
          accent: AgcPalette.system,
          onTap: () => _hubPushTool(
            context,
            title: l10n.dtuRemoteAssistTitle,
            accentColor: AgcPalette.system,
            child: const DtuRemoteAssistScreen(
              embedded: true,
              initialMode: RemoteAssistMode.mavlink,
            ),
          ),
        ),
      ],
    ),
    _HubToolsSection(
      title: l10n.hubDevicesSection,
      tiles: [
        _HubFeatureSpec(
          title: l10n.elrsTransmitterSettings,
          subtitle: l10n.elrsTransmitterSettingsSubtitle,
          icon: Icons.settings_input_antenna,
          accent: AgcPalette.video,
          onTap: () => _hubPushTool(
            context,
            title: l10n.elrsTransmitterSettings,
            accentColor: AgcPalette.video,
            child: const ElrsTransmitterSettingsScreen(standalone: true),
          ),
        ),
        _HubFeatureSpec(
          title: l10n.dtu4gSettingsTitle,
          subtitle: l10n.hubDtu4gSubtitle,
          icon: Icons.cell_tower,
          accent: AgcPalette.connection,
          onTap: () => _hubPushPage(context, const Dtu4gSettingsScreen()),
        ),
        _HubFeatureSpec(
          title: l10n.aetDatalinkTabTitle,
          subtitle: l10n.hubAetDatalinkSubtitle,
          icon: Icons.settings_input_antenna_outlined,
          accent: AgcPalette.connection,
          onTap: () => _hubRequireConnection(context, () {
            _hubPushTool(
              context,
              title: l10n.aetDatalinkTabTitle,
              accentColor: AgcPalette.connection,
              child: const AetDatalinkToolScreen(),
            );
          }),
        ),
        _HubFeatureSpec(
          title: l10n.rtkNtripMenu,
          subtitle: l10n.hubRtkSubtitle,
          icon: Icons.satellite_alt,
          accent: AgcPalette.connection,
          onTap: () {
            if (!RtkPlatformBinding.instance.showInSystemSettings) return;
            _hubPushTool(
              context,
              title: l10n.rtkNtripMenu,
              accentColor: AgcPalette.connection,
              child: RtkPlatformBinding.instance.buildSettingsPanel(
                onBack: () => Navigator.of(context).pop(),
                standalone: true,
              ),
            );
          },
        ),
      ],
    ),
    _HubToolsSection(
      title: l10n.hubComplianceSection,
      tiles: [
        _HubFeatureSpec(
          title: l10n.remoteId,
          subtitle: l10n.hubRemoteIdSubtitle,
          icon: Icons.broadcast_on_personal,
          accent: AgcPalette.system,
          onTap: () => _hubPushTool(
            context,
            title: l10n.remoteId,
            accentColor: AgcPalette.system,
            child: const RemoteIdScreen(
              showInternalBack: false,
              standalone: true,
            ),
          ),
        ),
        _HubFeatureSpec(
          title: l10n.ridScannerTitle,
          subtitle: l10n.hubRidScannerSubtitle,
          icon: Icons.sensors,
          accent: AgcPalette.data,
          onTap: () => _hubPushPage(context, const RidScannerScreen()),
        ),
        _HubFeatureSpec(
          title: l10n.uomRegistrationTitle,
          subtitle: l10n.hubUomSubtitle,
          icon: Icons.fact_check_outlined,
          accent: AgcPalette.mission,
          onTap: () => _hubPushTool(
            context,
            title: l10n.uomRegistrationTitle,
            accentColor: AgcPalette.mission,
            child: const UomRegistrationScreen(
              showInternalBack: false,
              standalone: true,
            ),
          ),
        ),
      ],
    ),
    _HubToolsSection(
      title: l10n.hubMissionPrepSection,
      tiles: [
        _HubFeatureSpec(
          title: l10n.offlineMapDownload,
          subtitle: l10n.hubOfflineMapSubtitle,
          icon: Icons.download_for_offline_outlined,
          accent: AgcPalette.mission,
          onTap: () => _hubPushPage(context, const OfflineMapDownloadScreen()),
        ),
        _HubFeatureSpec(
          title: l10n.flightControllerManual,
          subtitle: l10n.hubFcManualSubtitle,
          icon: Icons.menu_book_outlined,
          accent: AgcPalette.flightControl,
          onTap: () => _hubPushPage(
            context,
            FlightControllerManualScreen(
              onBack: () => Navigator.of(context).pop(),
            ),
          ),
        ),
        _HubFeatureSpec(
          title: l10n.hubWiringDiagram,
          subtitle: l10n.hubWiringDiagramSubtitle,
          icon: Icons.cable_outlined,
          accent: AgcPalette.flightControl,
          onTap: () => _hubOpenWiringDiagramPicker(context),
        ),
      ],
    ),
    _HubToolsSection(
      title: l10n.hubSupportSection,
      tiles: [
        _HubFeatureSpec(
          title: l10n.afterSales,
          subtitle: l10n.hubAfterSalesSubtitle,
          icon: Icons.support_agent_outlined,
          accent: AgcPalette.secondary,
          onTap: () => _hubPushTool(
            context,
            title: l10n.afterSales,
            accentColor: AgcPalette.secondary,
            child: const AfterSalesScreen(
              fullWidth: true,
              standalone: true,
            ),
          ),
        ),
        _HubFeatureSpec(
          title: l10n.hubFeedback,
          subtitle: l10n.hubFeedbackSubtitle,
          icon: Icons.feedback_outlined,
          accent: AgcPalette.mission,
          onTap: () => _hubPushTool(
            context,
            title: l10n.hubFeedback,
            accentColor: AgcPalette.mission,
            child: const FeedbackScreen(
              fullWidth: true,
              standalone: true,
            ),
          ),
        ),
      ],
    ),
  ];
}

/// 首页 Hub 内容（轻量欢迎卡 + 教程目录）。
class HubHomeView extends StatelessWidget {
  const HubHomeView({super.key, this.onOpenSettings});

  /// 由 AppShell 提供：切换到「设置」Tab。
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    final status = context.select<ConnectionStatusProvider, ConnectionStatus>(
      (p) => p.status,
    );
    final connected = status == ConnectionStatus.connected;
    final connecting = status == ConnectionStatus.connecting;
    final statusLabel = connected
        ? l10n.connected
        : (connecting ? l10n.connecting : l10n.notConnected);

    final isPhone = AppBreakpoints.isPhone(context);
    final quickActions = [
      _QuickActionSpec(
        glyph: AgcGlyph.connect,
        label: l10n.hubConnectQuick,
        onTap: () => context.push('/settings/connection'),
      ),
      _QuickActionSpec(
        glyph: AgcGlyph.importConfig,
        label: l10n.hubImportConfig,
        onTap: () => _hubRequireConnection(
          context,
          () => context.push(
            '/settings/flight-control?screen=${FcSettingsScreenId.quickSettings}',
          ),
        ),
      ),
      _QuickActionSpec(
        glyph: AgcGlyph.sparkle,
        label: l10n.hubAiLogAnalysis,
        onTap: () => context.push('/analysis/flight-record'),
      ),
      _QuickActionSpec(
        // 原来这里是 Icons.tune：2px 笔画夹在三个 1.5px 自绘图标中间，
        // 同一排里重一档，单看就"不像是同一套画的"。换成自绘 tune。
        glyph: AgcGlyph.tune,
        label: l10n.aiTuning,
        onTap: () => _hubOpenAiTune(context),
      ),
    ];

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Stack(
          children: [
            CustomScrollView(
              slivers: [
                SliverPadding(
                  // 设计稿的左右留白是 20，不是 24：卡片能宽 8pt，
                  // 副标题和 CTA 才有地方一行放下。
                  padding: const EdgeInsets.fromLTRB(20, AgcSpacing.lg, 20, 0),
                  sliver: SliverToBoxAdapter(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: isPhone ? double.infinity : 920,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _SoftWelcomeCard(
                              title: l10n.hubWelcomeTitle,
                              tagline: l10n.hubWelcomeBody,
                              subtitle: l10n.hubOpenMap,
                              ctaLabel: l10n.hubConnectFlightController,
                              onSubtitleTap: () => context.push('/telemetry'),
                              quickActions: quickActions,
                              statusLabel: statusLabel,
                              connected: connected,
                              connecting: connecting,
                            ),
                            const SizedBox(height: AgcSpacing.xl),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                // 方案 B：教程区收成入口形态，标题层级由面板内部统一，
                // 首页不再复用工具页的 AgcSectionHeader（灰色小字方块）。
                const TutorialCatalogPanel(),
                // 悬浮标签栏压在内容上，末尾留出让路
                const SliverToBoxAdapter(child: SizedBox(height: 96)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 工具 Tab：按分区展示任务、配件、合规等入口。
class HubToolsView extends StatelessWidget {
  const HubToolsView({super.key});

  @override
  Widget build(BuildContext context) {
    final isPhone = AppBreakpoints.isPhone(context);
    final sections = _buildHubToolsSections(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Stack(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(
                  AgcSpacing.xl, AgcSpacing.lg, AgcSpacing.xl, AgcSpacing.xxl + 72),
              children: [
                Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: isPhone ? double.infinity : 920,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < sections.length; i++) ...[
                          if (i > 0) const SizedBox(height: AgcSpacing.xl),
                          AgcSectionHeader(
                            title: sections[i].title,
                            accentColor: AgcSurface.textSecondary(context),
                          ),
                          const SizedBox(height: AgcSpacing.sm),
                          _HubFeatureGrid(
                            tiles: sections[i].tiles,
                            isPhone: isPhone,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HubFeatureGrid extends StatelessWidget {
  const _HubFeatureGrid({
    required this.tiles,
    required this.isPhone,
  });

  final List<_HubFeatureSpec> tiles;
  final bool isPhone;

  static const _desktopRowHeight = 68.0;
  static const _desktopMaxTileWidth = 448.0;
  // 手机端竖排卡片固定高度：内边距(8×2) + 图标(36) + 间距(10)
  // + 标题(22) + 副标题两行(约 30) + 余量 ≈ 124。
  // 旧的 childAspectRatio 会按卡片宽度撑高，图标与文字之间被 Spacer 拉开大片空白；
  // 现在固定行高，但比 108 多一行的位置 —— 副标题允许两行，不再以「…」收尾。
  static const _phoneRowHeight = 124.0;

  /// 行高随系统字号放大：124 是 1.0 倍下的基准，200% 字号时
  /// 「图标 + 标题 + 两行副标题」需要更多空间。
  double _phoneRowHeightFor(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    return (_phoneRowHeight + (scale - 1) * 64).clamp(124.0, 240.0);
  }

  @override
  Widget build(BuildContext context) {
    if (isPhone) {
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: tiles.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisExtent: _phoneRowHeightFor(context),
          mainAxisSpacing: AgcSpacing.md,
          crossAxisSpacing: AgcSpacing.md,
        ),
        itemBuilder: (context, index) =>
            _buildTile(tiles[index], vertical: true),
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: tiles.length,
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: _desktopMaxTileWidth,
        mainAxisExtent: _desktopRowHeight,
        crossAxisSpacing: AgcSpacing.md,
        mainAxisSpacing: AgcSpacing.sm,
      ),
      itemBuilder: (context, index) =>
          _buildTile(tiles[index], vertical: false),
    );
  }

  Widget _buildTile(_HubFeatureSpec tile, {required bool vertical}) {
    return AgcFeatureTile(
      style: AgcFeatureTileStyle.premium,
      layout: vertical
          ? AgcFeatureTileLayout.vertical
          : AgcFeatureTileLayout.horizontal,
      // 手机竖排同样用紧凑内边距/图标，配合固定行高压掉卡片内部空隙。
      dense: true,
      title: tile.title,
      subtitle: tile.subtitle,
      icon: tile.icon,
      gradient: AgcPalette.gradientFor(tile.accent),
      onTap: tile.onTap,
    );
  }
}

class _HubFeatureSpec {
  const _HubFeatureSpec({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;
}

class _QuickActionSpec {
  const _QuickActionSpec({
    required this.glyph,
    required this.label,
    required this.onTap,
  });

  /// 自绘图标（与标签栏同一套 1.5px 笔画）。
  ///
  /// 只保留这一个入口：Material 图标在 24 盒里是 2px 笔画，和自绘的放在
  /// 同一排会重一档 —— 之前四格里有一格是 Icons.tune，单看就"不像同一套画的"。
  final AgcGlyph glyph;
  final String label;
  final VoidCallback onTap;
}

class _SoftWelcomeCard extends StatelessWidget {
  const _SoftWelcomeCard({
    required this.title,
    this.tagline,
    required this.subtitle,
    required this.quickActions,
    required this.statusLabel,
    required this.connected,
    required this.connecting,
    this.onSubtitleTap,
    this.ctaLabel,
  });

  final String title;

  /// 标题下的一行能力说明
  final String? tagline;
  final String subtitle;
  final List<_QuickActionSpec> quickActions;
  final String statusLabel;
  final bool connected;
  final bool connecting;
  final VoidCallback? onSubtitleTap;

  /// 主按钮文案（留空则用第一个快捷入口的标题）
  final String? ctaLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final accent = AgcSurface.accent(context);
    // 容器统一用 AgcRadius.lg(16)：页面上原来 20/22/32 混着来，
    // 圆角失控会让整页发"软"。
    final radius = BorderRadius.circular(AgcRadius.lg);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── 欢迎卡：实心强调色，全页唯一的"重色块" ──────────
        // 竞品的首屏逻辑是「一张高饱和主卡打头 + 下面全是玻璃」。
        // 我们之前通篇玻璃，没有任何视觉锚点，所以读起来像后台。
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              // 两端色都按 WCAG 校过：卡上最小字号 11px，属正文级，
              // 需要 4.5:1。原来的 #2A83EC→#11A6C6 在右半段只有 2.4~2.9，
              // 副文案和眉栏实际上读不清。现在最亮端配白字 4.7:1。
              colors: isLight ? AgcBrand.heroLight : AgcBrand.heroDark,
            ),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: isLight ? 0.30 : 0.36),
                blurRadius: 32,
                spreadRadius: -10,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: Stack(
              children: [
                // 右上角高光：原来放的是 logo 水印，但 logo.webp 是整图带底，
                // srcIn 刷白后变成一块白板。改成纯渐变柔光——不会失败，也更像玻璃。
                // 第二层光：左下的冷光，和右上的一起把卡片做成"有厚度的玻璃"
                Positioned(
                  left: -70,
                  bottom: -90,
                  child: IgnorePointer(
                    child: Container(
                      width: 240,
                      height: 240,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            Colors.white.withValues(alpha: 0.10),
                            Colors.white.withValues(alpha: 0),
                          ],
                          stops: const [0.0, 1.0],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: -50,
                  top: -70,
                  child: IgnorePointer(
                    child: Container(
                      width: 230,
                      height: 230,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            // 柔光压到 0.12：0.20 会在右下角叠出一块更亮的区域，
                            // 白字压上去就掉到 3:1 以下。
                            Colors.white.withValues(alpha: 0.12),
                            Colors.white.withValues(alpha: 0.03),
                            Colors.white.withValues(alpha: 0),
                          ],
                          stops: const [0.0, 0.45, 1.0],
                        ),
                      ),
                    ),
                  ),
                ),
                // 右半留白太大：补一条抽象航迹 + 三个航点，
                // 不依赖连接状态，纯装饰，透明度压得很低不抢文字。
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _HeroRoutePainter()),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          // 必须可收缩：这行里还有一个固定宽的连接状态胶囊，
                          // 320pt 老设备上原来会横向溢出 72pt。
                          Flexible(
                            child: Text(
                              l10n.hubAgcGroundControl,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.92),
                                fontSize: AgcType.caption,
                                fontWeight: AgcType.semibold,
                                letterSpacing: 0,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              // 胶囊底要「压暗」而不是提亮：白色底会把背景亮度抬上去，
                              // 11px 白字只剩 3.3:1。黑 18% 之后是 5.9:1。
                              color: Colors.black.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(AgcRadius.pill),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.34),
                              ),
                            ),
                            child: Text(
                              statusLabel,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: AgcType.caption,
                                fontWeight: AgcType.semibold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: AgcType.display,
                          height: 1.16,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          letterSpacing: -0.4,
                        ),
                      ),
                      if (tagline != null && tagline!.isNotEmpty) ...[
                        const SizedBox(height: 9),
                        Text(
                          tagline!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            // 14 → 13：390pt 下 14 会让「…或飞行」的「行」孤零零掉到第二行
                            fontSize: AgcType.label,
                            height: 1.45,
                            color: Colors.white.withValues(alpha: 0.94),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          _HeroPrimaryCta(
                            text: ctaLabel ??
                                (quickActions.isEmpty
                                    ? subtitle
                                    : quickActions.first.label),
                            onTap: quickActions.isEmpty
                                ? onSubtitleTap
                                : quickActions.first.onTap,
                          ),
                          if (onSubtitleTap != null) ...[
                            const SizedBox(width: 4),
                            TextButton(
                              onPressed: onSubtitleTap,
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.white,
                                // 10 → 7：次级按钮字号到 13 后，这一行正好差
                                // 0.23pt 溢出（debug 下能看到黄黑条）。
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 10),
                                minimumSize: Size.zero,
                                tapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    subtitle,
                                    style: const TextStyle(
                                      fontSize: AgcType.label,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(width: 3),
                                  const Icon(Icons.chevron_right,
                                      size: 15, color: Colors.white),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (connected || connecting) ...[
                        const SizedBox(height: 16),
                        const _HeroMetrics(),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        // ── 快捷命令格：玻璃 ──────────────────────────
        Container(
          padding: const EdgeInsets.all(12),
          decoration: agcGlassCard(context, radius: AgcRadius.lg),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 420 ? 4 : 2;
              final rows = (quickActions.length + cols - 1) ~/ cols;
              return Column(
                children: [
                  for (var row = 0; row < rows; row++) ...[
                    if (row > 0) const SizedBox(height: AgcSpacing.sm),
                    Row(
                      children: [
                        for (var col = 0; col < cols; col++) ...[
                          if (col > 0) const SizedBox(width: AgcSpacing.sm),
                          Expanded(
                            child: row * cols + col < quickActions.length
                                ? _CommandCell(
                                    spec: quickActions[row * cols + col],
                                    dense: cols == 4,
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// 欢迎卡的主按钮：白色实心胶囊 + 深色字 + 箭头
class _HeroPrimaryCta extends StatelessWidget {
  const _HeroPrimaryCta({required this.text, this.onTap});

  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return _PressScale(
      child: Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AgcRadius.pill),
      child: InkWell(
        borderRadius: BorderRadius.circular(AgcRadius.pill),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 11, 13, 11),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                text,
                style: const TextStyle(
                  fontSize: AgcType.label,
                  fontWeight: FontWeight.w700,
                  color: AgcBrand.ctaInk,
                ),
              ),
              const SizedBox(width: 5),
              const Icon(Icons.arrow_forward_rounded,
                  size: 15, color: AgcBrand.ctaInk),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class _CommandCell extends StatelessWidget {
  const _CommandCell({required this.spec, this.dense = false});

  final _QuickActionSpec spec;

  /// 4 列布局时收窄内边距与图标，保证 5 个字的标签仍然放得下
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final accent = AgcSurface.accent(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    // 两只 AI 入口用紫色区分，和设计稿一致：四个格子里有一组是「另一类能力」
    final isAi =
        spec.glyph == AgcGlyph.sparkle || spec.glyph == AgcGlyph.tune;
    final tintColor = isAi ? AgcPalette.ai : accent;
    return _PressScale(
      child: Material(
      // 半透明而不是实色 carbon：让卡片的顶亮渐变透上来，
      // 四格才不会像在卡片上贴了四块补丁
      // 填充略提一点，把"格子的边界"从描边交给明度差来承担
      color: (isLight ? Colors.black : Colors.white)
          .withValues(alpha: isLight ? 0.045 : 0.07),
      borderRadius: BorderRadius.circular(AgcRadius.md),
      child: InkWell(
        onTap: spec.onTap,
        borderRadius: BorderRadius.circular(AgcRadius.md),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: dense ? 8 : AgcSpacing.sm + 2,
            vertical: AgcSpacing.sm + 2,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AgcRadius.md),
            // 亮边而不是分隔线色：四个格子和主卡是同一套玻璃，
            // 边缘必须是「反光」，用 line 色只会得到一条灰描边。
            // 白边从 0.85 降到 0.45：原来格子比外层容器还亮，层级是反的；
            // 相邻两格之间只隔 8px，两道 1px 白边并排就成了"护栏"。
            border: Border.all(
              color: isLight
                  ? Colors.white.withValues(alpha: 0.45)
                  : Colors.white.withValues(alpha: 0.10),
            ),
          ),
          // 2 列用「图标在上、文字在下」的磁贴，4 列（宽屏）用横排。
          //
          // 横排在 390pt 下留给文字只剩约 80pt，「连接设备」会被拆成
          // 「连接设 / 备」。竖排时文字有整格宽度，一行放得下，也更像
          // 首页的快捷入口而不是列表项。
          child: dense
              ? Row(
                  children: [
                    _iconBox(tintColor, dense),
                    const SizedBox(width: 8),
                    Expanded(child: _label(context, dense)),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _iconBox(tintColor, dense),
                    const SizedBox(height: 10),
                    _label(context, dense),
                  ],
                ),
        ),
      ),
      ),
    );
  }

  Widget _iconBox(Color tintColor, bool dense) => Container(
        width: dense ? 26 : 32,
        height: dense ? 26 : 32,
        decoration: BoxDecoration(
          color: tintColor.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(color: tintColor.withValues(alpha: 0.34)),
        ),
        child: Center(
          child: AgcGlyphIcon(
            glyph: spec.glyph,
            color: tintColor,
            size: dense ? 18 : 21,
          ),
        ),
      );

  Widget _label(BuildContext context, bool dense) => Text(
        spec.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: AgcSurface.textPrimary(context),
          fontSize: dense ? 12 : AgcType.label,
          fontWeight: AgcType.medium,
          height: 1.25,
        ),
      );
}

class _AgcSideNavItem {
  const _AgcSideNavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.hasBadge = false,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool hasBadge;
}

class _AgcSideNav extends StatelessWidget {
  const _AgcSideNav({
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.items,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<_AgcSideNavItem> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 74,
      decoration: BoxDecoration(
        // 透明 + 一条亮边：侧栏下面就是背景光斑，才会和内容区连成一片。
        // 原来是 deepSpace 实色，宽屏下左边整条是黑的，像被裁掉了一块。
        // 浅色下 35% 白 + 75% 白右边，会在蓝底上拉出一条发亮的白带，
        // 像贴了条胶带。压到 14%，右边改用统一的深色发丝边。
        color: Theme.of(context).brightness == Brightness.light
            ? Colors.white.withValues(alpha: 0.14)
            : Colors.white.withValues(alpha: 0.045),
        border: Border(
          right: BorderSide(color: agcGlassEdge(context)),
        ),
      ),
      child: SafeArea(
        // 矮屏（比如 1280×720 在 200% 缩放下只有 360 逻辑高）时
        // 这一列放不下 4 个导航项，曾整屏报 "overflowed by 96 pixels"。
        // 允许滚动比压缩图标安全：真放不下时用户还能滚到最后一个。
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: Column(
            children: [
              const SizedBox(height: 8),
              for (var i = 0; i < items.length; i++)
                _AgcSideNavButton(
                  item: items[i],
                  selected: selectedIndex == i,
                  onTap: () => onDestinationSelected(i),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AgcSideNavButton extends StatelessWidget {
  const _AgcSideNavButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _AgcSideNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color =
        selected ? AgcSurface.cyan(context) : AgcSurface.textSecondary(context);
    final highlight = selected
        ? AgcSurface.accent(context).withValues(alpha: 0.12)
        : Colors.transparent;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AgcRadius.card),
          onTap: onTap,
          child: SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                decoration: BoxDecoration(
                  color: highlight,
                  borderRadius: BorderRadius.circular(AgcRadius.card),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ForumUnreadBadge(
                      show: item.hasBadge,
                      child: Icon(
                        selected ? item.selectedIcon : item.icon,
                        color: color,
                        size: 23,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: color,
                        fontSize: AgcType.caption,
                        fontWeight: selected ? AgcType.medium : AgcType.regular,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 自适应应用骨架：窄屏底部导航 / 宽屏侧栏，4 区（首页/工具/论坛/设置）。
class AgcAppShell extends StatefulWidget {
  const AgcAppShell({super.key});

  @override
  State<AgcAppShell> createState() => _AgcAppShellState();
}

class _AgcAppShellState extends State<AgcAppShell> {
  int _index = 0;
  final Set<int> _visitedTabs = {0};
  bool _forumNotificationRefreshRequested = false;

  /// 四个 Tab 做成可左右滑动的一页（iOS 那种），点标签也要带动画
  ///
  /// keepPage: false —— 默认会从 PageStorage 恢复"上次页码"，窗口尺寸变化
  /// （桌面端拉宽/缩窄）时曾因此让底部高亮跳到「论坛」而内容还停在首页。
  late final PageController _pageController =
      PageController(initialPage: 0, keepPage: false);

  /// 长按标签栏拖动时，高亮胶囊的中心 X（null = 没在拖）
  double? _navDragX;

  /// 四个页面只构造一次。
  ///
  /// build 里每次 new 一个 PageView，拖动时每个指针事件都会 setState，
  /// PageView 和四个页面就被重建一次（首页里有教程面板、Provider 订阅、
  /// 一堆 ListView）——60~120 次/秒的重建就是"不丝滑"的来源。
  /// 缓存成同一个 Widget 实例后，Flutter 会直接跳过这棵子树。
  late final Widget _pages = PageView(
    controller: _pageController,
    onPageChanged: _onPageChanged,
    physics: const ClampingScrollPhysics(),
    children: [
      _KeepAlivePage(child: HubHomeView(onOpenSettings: _openSettingsTab)),
      const _KeepAlivePage(child: HubToolsView()),
      const _KeepAlivePage(child: ForumHomeScreen()),
      const _KeepAlivePage(child: SystemSettingsScreen(showAppBar: false)),
    ],
  );

  void _openSettingsTab() => _selectTab(3);

  void _selectTab(int index) {
    if (_index == index && _visitedTabs.contains(index)) {
      // 已经在这一页了：如果用户是滑动到一半（比如停在第 2 页又点「首页」），
      // 这里把页面拉回正确位置。
      if (_pageController.hasClients && _pageController.page?.round() != index) {
        _pageController.animateToPage(
          index,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      }
      return;
    }
    setState(() {
      _index = index;
      _visitedTabs.add(index);
    });
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  /// 滑动结束/停在某页：同步底部标签的选中态
  void _onPageChanged(int index) {
    if (_index == index) return;
    setState(() {
      _index = index;
      _visitedTabs.add(index);
    });
  }

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ticker = context.read<BroadcastTickerProvider>();
      AgcStartupTaskQueue.enqueue(
        'app_update_check',
        () => checkAndShowAppUpdateIfNeeded(context),
        timeout: const Duration(seconds: 14),
        delay: const Duration(seconds: 2),
      );
      AgcStartupTaskQueue.enqueue(
        'broadcast_ticker_start',
        ticker.start,
        timeout: const Duration(seconds: 8),
        delay: const Duration(seconds: 1),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isWide = !AppBreakpoints.isPhone(context);
    final auth = context.watch<AuthProvider>();
    final hasForumUnread = auth.isLoggedIn &&
        context.select<ForumProvider, bool>(
            (forum) => forum.hasUnreadNotifications);

    if (auth.isLoggedIn && !_forumNotificationRefreshRequested) {
      _forumNotificationRefreshRequested = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final forum = context.read<ForumProvider>();
        AgcStartupTaskQueue.enqueue(
          'forum_notification_summary',
          forum.refreshNotificationSummary,
          timeout: const Duration(seconds: 8),
          delay: const Duration(seconds: 3),
        );
      });
    } else if (!auth.isLoggedIn && _forumNotificationRefreshRequested) {
      _forumNotificationRefreshRequested = false;
    }

    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    // 标签栏不走 bottomNavigationBar 槽位，也不用 extendBody 让内容穿过去。
    //
    // 走槽位时，Scaffold 会在 body 下面切出一条独立区域，底色和页面不同，
    // 标签栏下面会多出一条横贯全宽的灰带；让内容穿过去时，最后一个按钮
    // （「查看全部文档」）会从标签栏下面露出一截，看着又像"底下压着一层"。
    // 所以：内容区在标签栏上方就截止，标签栏自己浮在这块留白里。
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 内容铺满整屏，直接穿到标签栏底下；标签栏只是浮在上面的一层。
          // 之前在这里加了 bottom: navGap 的留白，结果底部露出一条没有内容的
          // 背景带，看起来就像"多垫了一层底"。
          Column(
            children: [
              const BroadcastMarqueeBar(),
              Expanded(child: _buildShellBody(l10n, isWide, hasForumUnread)),
            ],
          ),
          if (!isWide)
            Positioned(
              left: 16,
              right: 16,
              bottom: bottomInset > 0 ? bottomInset : 14,
              child: _buildGlassNavBar(l10n, hasForumUnread),
            ),
        ],
      ),
    );
  }

  /// iOS 26 风格悬浮玻璃标签栏。
  ///
  /// 只换材质不换结构：仍是 [NavigationBar]，保留水波纹、无障碍语义与
  /// 选中动画，只是把它的底板换成透明、外面套一层玻璃。
  Widget _buildGlassNavBar(AppLocalizations l10n, bool hasForumUnread) {
    final primary = Theme.of(context).colorScheme.primary;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final scheme = Theme.of(context).colorScheme;

    final items = <_NavSpec>[
      _NavSpec(AgcGlyph.home, l10n.navHome),
      _NavSpec(AgcGlyph.tools, l10n.navTools),
      _NavSpec(AgcGlyph.forum, l10n.navForum),
      _NavSpec(AgcGlyph.settings, l10n.settings, badge: hasForumUnread),
    ];

    // 左右与底部的留白已经由外层 Positioned 提供，这里不再套 Padding，
    // 否则内外两层叠加，标签栏会比内容卡窄一档。
    return LayoutBuilder(
      builder: (context, constraints) {
        final itemW = constraints.maxWidth / items.length;
          // 减 16 而不是 8：减 8 时第一格胶囊左缘距标签栏只剩 4pt，看着贴边
          final thumbW = itemW - 16;
          final selectedCenter = itemW * (_index + 0.5);

          // 长按拖动时，高亮胶囊跟手；松手后才吸附回格子中心。
          final dragging = _navDragX != null;
          final center = (_navDragX ?? selectedCenter)
              .clamp(thumbW / 2 + 8, constraints.maxWidth - thumbW / 2 - 8);

          // 拖动时不做"切页 + 播动画"，而是把胶囊位置直接换算成 PageView 的
          // 滚动偏移（jumpTo），页面就跟着手指 1:1 移动——两个页面同时在场、
          // 平分屏幕，这才是"流转"而不是"切换"。
          void seek(double dx) {
            final c =
                dx.clamp(thumbW / 2 + 8, constraints.maxWidth - thumbW / 2 - 8);
            // 胶囊中心落在第 i 格中心 → 页位置正好是 i
            final page =
                (c / itemW - 0.5).clamp(0.0, (items.length - 1).toDouble());
            final idx = page.round();
            setState(() {
              _navDragX = dx;
              if (_index != idx) {
                _index = idx;
                _visitedTabs.add(idx);
              }
            });
            if (_pageController.hasClients) {
              _pageController.jumpTo(
                page * _pageController.position.viewportDimension,
              );
            }
          }

          // 松手：页面和胶囊一起吸附到最近一格
          void endSeek() {
            if (_navDragX == null) return;
            setState(() => _navDragX = null);
            if (_pageController.hasClients) {
              final current = _pageController.page ?? _index.toDouble();
              final target = current.round().clamp(0, items.length - 1);
              _pageController.animateToPage(
                target,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
              );
              if (_index != target) {
                setState(() {
                  _index = target;
                  _visitedTabs.add(target);
                });
              }
            }
          }

          return FrostedGlassContainer(
            // 大圆角 + 去掉整圈描边：原来那圈亮边把整条框成一个"盒子"，
            // 竞品是一块浮起来的玻璃托盘，边缘只在顶部有一道反光。
            borderRadius: BorderRadius.circular(32),
            showBorder: false,
            // 填充要够"实"：太透时下面穿过的白卡会和标签栏糊成一片，
            // 看着像底下垫了第二层板。浅色 88% / 深色 18%。
            backgroundColor: isLight
                ? const Color(0xE0FFFFFF)
                : const Color(0x2EFFFFFF),
            // 不投影：offset 14 + blur 28 会在浅色底上摊成一条比标签栏还宽的
            // 灰带，看着像下面还压着一层矩形。浮起来靠亮边和底色差就够了。
            shadow: const <BoxShadow>[],
            child: SizedBox(
              height: 64,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                // 单击仍然是「点哪去哪」；长按进入拖动，胶囊开始跟手
                // 两种进入方式：长按停住再拖（精确），或者直接横滑（顺手）。
                // 手势竞技场会自动区分——先动了就是拖动，按住不动就是长按。
                onLongPressStart: (d) => seek(d.localPosition.dx),
                onLongPressMoveUpdate: (d) => seek(d.localPosition.dx),
                onLongPressEnd: (_) => endSeek(),
                onLongPressCancel: endSeek,
                onHorizontalDragStart: (d) => seek(d.localPosition.dx),
                onHorizontalDragUpdate: (d) => seek(d.localPosition.dx),
                onHorizontalDragEnd: (_) => endSeek(),
                onHorizontalDragCancel: endSeek,
                child: Stack(
                  children: [
                    AnimatedPositioned(
                      duration: dragging
                          ? Duration.zero
                          : const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      left: center - thumbW / 2,
                      top: 9,
                      width: thumbW,
                      height: 48,
                      child: _NavThumb(
                        accent: primary,
                        isLight: isLight,
                        active: dragging,
                      ),
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < items.length; i++)
                          Expanded(
                            child: _NavItemView(
                              spec: items[i],
                              selected: _index == i,
                              accent: primary,
                              onTap: () => _selectTab(i),
                              selectedLabelColor: scheme.onSurface,
                              idleLabelColor: scheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
      },
    );
  }

  Widget _buildShellBody(
    AppLocalizations l10n,
    bool isWide,
    bool hasForumUnread,
  ) {
    final current = _pages;

    if (isWide) {
      // 宽屏时侧栏也要压在光斑背景上，否则那条发光带只存在于内容区，
      // 侧栏还是黑的。
      return Stack(
        children: [
          Row(
        // 必须 stretch：Row 默认竖直居中，侧栏高度会收缩成内容高度，
        // 宽屏下就成了中间一小块发光面板（Roll 改成可滚动后更明显）。
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _AgcSideNav(
            selectedIndex: _index,
            onDestinationSelected: _selectTab,
            items: [
              _AgcSideNavItem(
                icon: Icons.home_outlined,
                selectedIcon: Icons.home,
                label: l10n.navHome,
              ),
              _AgcSideNavItem(
                icon: Icons.build_outlined,
                selectedIcon: Icons.build,
                label: l10n.navTools,
              ),
              _AgcSideNavItem(
                icon: Icons.forum_outlined,
                selectedIcon: Icons.forum,
                label: l10n.navForum,
              ),
              _AgcSideNavItem(
                icon: Icons.settings_outlined,
                selectedIcon: Icons.settings,
                label: l10n.settings,
                hasBadge: hasForumUnread,
              ),
            ],
          ),
          Expanded(child: current),
        ],
          ),
        ],
      );
    }
    return current;
  }
}

class _ForumUnreadBadge extends StatelessWidget {
  const _ForumUnreadBadge({required this.show, required this.child});

  final bool show;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!show) return child;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          right: -2,
          top: -2,
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.error,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ],
    );
  }
}

/// 根入口：保留类名以兼容路由，内部委托给 [AgcAppShell]。
class AgcAdaptiveRootScreen extends StatelessWidget {
  const AgcAdaptiveRootScreen({super.key});

  @override
  Widget build(BuildContext context) => const AgcAppShell();
}

/// PageView 每一页的常驻包装：滑走再滑回来时不清空页面状态
/// （滚动位置、筛选条件、已加载的列表都保留）。
class _KeepAlivePage extends StatefulWidget {
  const _KeepAlivePage({required this.child});

  final Widget child;

  @override
  State<_KeepAlivePage> createState() => _KeepAlivePageState();
}

class _KeepAlivePageState extends State<_KeepAlivePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// 标签栏一项的数据
class _NavSpec {
  const _NavSpec(this.glyph, this.label, {this.badge = false});

  final AgcGlyph glyph;
  final String label;
  final bool badge;
}

class _NavItemView extends StatelessWidget {
  const _NavItemView({
    required this.spec,
    required this.selected,
    required this.accent,
    required this.onTap,
    required this.selectedLabelColor,
    required this.idleLabelColor,
  });

  final _NavSpec spec;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;
  final Color selectedLabelColor;
  final Color idleLabelColor;

  @override
  Widget build(BuildContext context) {
    final color = selected ? selectedLabelColor : idleLabelColor;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              // 选中时图标轻微放大：比换色更有"被选中"的体感
              AnimatedScale(
                scale: selected ? 1.08 : 1.0,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                child: AgcGlyphIcon(glyph: spec.glyph, color: color),
              ),
              if (spec.badge)
                Positioned(
                  right: -3,
                  top: -2,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.error,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            spec.label,
            style: TextStyle(
              fontSize: AgcType.caption,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// 选中高亮：一枚会跟手移动的玻璃胶囊。
///
/// 比标签栏本体更"实"一档：更大的模糊（拖动时 30）、更高的饱和度、
/// 白色亮边 + 顶部高光 + 强调色投影。动起来才有"液态玻璃"的感觉。
class _NavThumb extends StatelessWidget {
  const _NavThumb({
    required this.accent,
    required this.isLight,
    required this.active,
  });

  final Color accent;
  final bool isLight;
  final bool active;

  @override
  Widget build(BuildContext context) {
    // 高度 48 → 半径 24 = 完整胶囊，和标签栏（64 高、半径 32）是同一形状语言。
    // 之前用 16，在胶囊里套了个圆角矩形，形状打架
    final radius = BorderRadius.circular(24);
    return AnimatedScale(
      scale: active ? 1.08 : 1.0,
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: isLight ? 0.26 : 0.34),
              blurRadius: active ? 24 : 14,
              spreadRadius: -2,
              offset: const Offset(0, 6),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: isLight ? 0.06 : 0.34),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            filter: ImageFilter.compose(
              outer: _saturationFilter(active ? 2.0 : 1.7),
              inner: ImageFilter.blur(
                sigmaX: active ? 30 : 20,
                sigmaY: active ? 30 : 20,
              ),
            ),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  // 一块"抬起来的霜面"，而不是一颗蓝按钮：
                  // 蓝色只做 10~16% 的染色，靠亮边和投影立住
                  colors: [
                    Color.alphaBlend(
                      accent.withValues(alpha: isLight ? 0.14 : 0.14),
                      Colors.white.withValues(alpha: isLight ? 0.86 : 0.30),
                    ),
                    Color.alphaBlend(
                      accent.withValues(alpha: isLight ? 0.08 : 0.09),
                      Colors.white.withValues(alpha: isLight ? 0.70 : 0.16),
                    ),
                  ],
                ),
                border: Border.all(
                  color: Colors.white
                      .withValues(alpha: isLight ? 0.92 : 0.42),
                  width: 1,
                ),
              ),
              child: Align(
                alignment: Alignment.topCenter,
                child: Container(
                  height: 1.2,
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(2),
                    gradient: LinearGradient(
                      colors: [
                        Colors.white.withValues(alpha: 0),
                        Colors.white
                            .withValues(alpha: isLight ? 1.0 : 0.6),
                        Colors.white.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 亮度加权饱和度矩阵（Rec.709），供各处滤镜复用
ImageFilter _saturationFilter(double sat) {
  final inv = 1.0 - sat;
  final r = 0.213 * inv;
  final g = 0.715 * inv;
  final b = 0.072 * inv;
  return ColorFilter.matrix(<double>[
    r + sat, g, b, 0, 0, //
    r, g + sat, b, 0, 0, //
    r, g, b + sat, 0, 0, //
    0, 0, 0, 1, 0, //
  ]);
}

/// 首屏状态条：电压 / 卫星 / 链路。
///
/// 地面站的信任感来自"起飞前一眼看到链路状态"，所以这三项放在欢迎卡里，
/// 而不是藏进二级页。用 select 只订阅三个原始值，遥测高频刷新不会带动
/// 整页重建。
class _HeroMetrics extends StatelessWidget {
  const _HeroMetrics();

  @override
  Widget build(BuildContext context) {
    final m = context.select<TelemetryProvider, (double, int, int, int)>(
      (p) => (
        p.telemetryData.voltage,
        p.telemetryData.batteryRemaining,
        p.telemetryData.satellitesVisible,
        p.telemetryData.linkQualityGcs,
      ),
    );
    final (voltage, pct, sats, lq) = m;

    // 电池 <20% 警告、卫星 <6 颗警告、链路 <40% 错误——语义色的最小可用集
    // 语义色走 AgcStatus，再和白混合提亮——饱和的警告红/橙直接压在蓝底上会发脏
    Color tone(double value, double warn, double bad) {
      if (value <= 0) return Colors.white.withValues(alpha: 0.72);
      final semantic = value <= bad
          ? AgcStatus.danger
          : (value <= warn ? AgcStatus.warning : Colors.white);
      return semantic == Colors.white
          ? semantic
          : Color.lerp(semantic, Colors.white, 0.35)!;
    }

    return Row(
      children: [
        _metric(
          label: '电压',
          value: voltage > 1 ? voltage.toStringAsFixed(1) : '--',
          unit: 'V',
          color: tone(voltage, 14.0, 13.2),
        ),
        _gap(),
        _metric(
          label: '电量',
          value: pct > 0 ? pct.toString() : '--',
          unit: '%',
          color: tone(pct.toDouble(), 30, 15),
        ),
        _gap(),
        _metric(
          label: '卫星',
          value: sats > 0 ? sats.toString() : '--',
          unit: '颗',
          color: tone(sats.toDouble(), 8, 5),
        ),
        _gap(),
        _metric(
          label: '链路',
          value: lq > 0 ? lq.toString() : '--',
          unit: '%',
          color: tone(lq.toDouble(), 50, 25),
        ),
      ],
    );
  }

  Widget _gap() => Container(
        width: 1,
        height: 22,
        margin: const EdgeInsets.symmetric(horizontal: 12),
        color: Colors.white.withValues(alpha: 0.16),
      );

  Widget _metric({
    required String label,
    required String value,
    required String unit,
    required Color color,
  }) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: AgcType.subtitle,
                  fontWeight: FontWeight.w700,
                  color: color,
                  height: 1.1,
                ),
              ),
              const SizedBox(width: 2),
              Text(
                unit,
                style: TextStyle(
                  fontSize: AgcType.caption,
                  color: Colors.white.withValues(alpha: 0.60),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: AgcType.caption,
              color: Colors.white.withValues(alpha: 0.62),
            ),
          ),
        ],
      ),
    );
  }
}

/// 按压缩放：0.97 的轻微收缩，比水波纹更贴手
class _PressScale extends StatefulWidget {
  const _PressScale({required this.child});

  final Widget child;

  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => setState(() => _down = true),
      onPointerUp: (_) => setState(() => _down = false),
      onPointerCancel: (_) => setState(() => _down = false),
      child: AnimatedScale(
        scale: _down ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}


/// 主卡右侧的抽象航迹：一条平滑航线 + 三个航点。
///
/// 纯装饰，不读任何业务数据——这样"未连接"时也有视觉内容，
/// 不会出现右侧一大片死区。透明度刻意压在 0.10~0.18，
/// 保证白字仍满足对比度要求。
class _HeroRoutePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    // 窄屏（竖屏手机）：只留一层 6% 细网格当材质。
    // 试过加航迹，但卡片排版太密——副标题与按钮之间只有约 20px 的空档，
    // 线不是压字就是贴按钮，怎么摆都别扭，所以不做线。
    if (w < 520) {
      final grid = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.5
        ..color = Colors.white.withValues(alpha: 0.06);
      const gap = 40.0;
      for (var x = 0.0; x < w; x += gap) {
        canvas.drawLine(Offset(x, 0), Offset(x, h), grid);
      }
      for (var y = 0.0; y < h; y += gap) {
        canvas.drawLine(Offset(0, y), Offset(w, y), grid);
      }
      return;
    }

    // 只占右侧，避免压到文案区
    final left = w * 0.58;

    // ── 地图底纹：网格 + 道路 ──
    // 压在航迹下面，只在右侧铺开；左侧用 dstIn 遮罩朝文案渐隐，
    // 边缘不硬切，避免和文字抢边界。
    final layerRect = Rect.fromLTWH(0, 0, w, h);
    canvas.saveLayer(layerRect, Paint());

    final gridPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5
      ..color = Colors.white.withValues(alpha: 0.10);
    const gap = 46.0;
    // 起点从 0.52 提前到 0.40：文案结束在 0.34，原来 0.34~0.52 是全空的
    final gridLeft = w * 0.40;
    for (var x = gridLeft; x < w; x += gap) {
      canvas.drawLine(Offset(x, 0), Offset(x, h), gridPaint);
    }
    for (var y = 0.0; y < h; y += gap) {
      canvas.drawLine(Offset(gridLeft, y), Offset(w, y), gridPaint);
    }

    final roadPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.12);
    // 只留一条缓弯：原来两条道路 + 航迹三线交叉，读起来像随手涂的。
    canvas.drawPath(
      Path()
        ..moveTo(gridLeft, h * 0.92)
        ..cubicTo(w * 0.70, h * 0.74, w * 0.74, h * 0.40, w * 0.86, h * 0.30)
        ..cubicTo(w * 0.92, h * 0.25, w * 0.96, h * 0.14, w, h * 0.08),
      roadPaint,
    );

    // 左侧渐隐：从 x=0.50w 全透明 → 0.74w 完全不透明
    final mask = Paint()
      ..blendMode = BlendMode.dstIn
      ..shader = ui.Gradient.linear(
        Offset(w * 0.36, 0),
        Offset(w * 0.60, 0),
        <Color>[const Color(0x00000000), const Color(0xFFFFFFFF)],
      );
    canvas.drawRect(layerRect, mask);
    canvas.restore();

    final path = Path()
      ..moveTo(left, h * 0.78)
      ..cubicTo(w * 0.66, h * 0.18, w * 0.76, h * 0.92, w * 0.86, h * 0.32)
      ..cubicTo(w * 0.90, h * 0.10, w * 0.92, h * 0.50, w * 0.94, h * 0.26);

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.22);
    canvas.drawPath(path, line);

    // 航点：一个实心点 + 一圈淡环
    final points = <Offset>[
      Offset(left, h * 0.78),
      Offset(w * 0.86, h * 0.32),
      Offset(w * 0.94, h * 0.26),
    ];
    for (final p in points) {
      canvas.drawCircle(p, 9, Paint()..color = Colors.white.withValues(alpha: 0.10));
      canvas.drawCircle(
        p,
        3.2,
        Paint()..color = Colors.white.withValues(alpha: 0.55),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HeroRoutePainter oldDelegate) => false;
}
