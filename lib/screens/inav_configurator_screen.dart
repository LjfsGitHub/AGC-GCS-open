import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/inav_capabilities_provider.dart';
import '../providers/inav/inav_topbar_provider.dart';
import '../providers/inav_settings_provider.dart';
import '../providers/msp_provider.dart';
import '../providers/inav/ports_provider.dart';
import '../providers/inav/receiver_provider.dart';
import '../providers/inav/modes_provider.dart';
import '../providers/inav/adjustments_provider.dart';
import '../providers/inav/setup_provider.dart';
import '../providers/inav/failsafe_provider.dart';
import '../providers/inav/blackbox_provider.dart';
import '../providers/inav/gcs_logging_provider.dart';
import '../providers/inav/mission_provider.dart';
import '../providers/inav/calibration_provider.dart';
import '../providers/inav/osd_provider.dart';
import '../providers/inav/led_strip_provider.dart';
import '../providers/inav/configuration_provider.dart';
import '../providers/inav/gps_provider.dart';
import '../providers/inav/magnetometer_provider.dart';
import '../providers/inav/sensors_provider.dart';
import '../providers/inav/pid_tuning_provider.dart';
import '../providers/inav/advanced_tuning_provider.dart';
import '../providers/inav/programming_provider.dart';
import '../services/connection_service.dart';
import '../utils/app_text.dart';
import 'inav/widgets/inav_log_bar.dart';
import '../widgets/agc/agc.dart';
import 'inav/pages/ports_page.dart';
import 'inav/pages/receiver_page.dart';
import 'inav/pages/modes_page.dart';
import 'inav/pages/adjustments_page.dart';
import 'inav/pages/setup_page.dart';
import 'inav/pages/calibration_page.dart';
import 'inav/pages/failsafe_page.dart';
import 'inav/pages/pid_page.dart';
import 'inav/pages/mixer_page.dart';
import 'inav/pages/outputs_page.dart';
import 'inav/pages/osd_page.dart';
import 'inav/pages/led_page.dart';
import 'inav/pages/blackbox_page.dart';
import 'inav/pages/mission_page.dart';
import 'inav/pages/cli_page.dart';
import 'inav/pages/configuration_page.dart';
import 'inav/pages/gps_page.dart';
import 'inav/pages/magnetometer_page.dart';
import 'inav/pages/sensors_page.dart';
import 'inav/pages/logging_page.dart';
import 'inav/pages/advanced_tuning_page.dart';
import 'inav/pages/placeholder_page.dart';
import 'inav/pages/programming_page.dart';
import 'inav/pages/search_page.dart';
import '../providers/inav/search_provider.dart';
import 'inav/pages/javascript_programming_page.dart';
import 'inav/widgets/inav_capability_banner.dart';
import 'inav/widgets/inav_topbar.dart';
import 'inav/widgets/inav_status_bar.dart';
import 'inav/widgets/inav_web_widgets.dart';
import 'inav/widgets/inav_web_theme.dart';
import '../l10n/app_localizations.dart';
import '../services/inav/inav_page_activity.dart';
import '../theme/agc_tokens.dart';

class InavConfiguratorScreen extends StatefulWidget {
  final VoidCallback? onBack;

  /// 全部 tab id（顺序即菜单顺序）。公开一份给搜索索引的守门测试用：
  /// 新增页面却忘了加进 `inavSearchIndex` 时，测试会直接报出来。
  static const List<String> tabIds = _InavConfiguratorScreenState._menuIds;

  const InavConfiguratorScreen({super.key, this.onBack});

  @override
  State<InavConfiguratorScreen> createState() => _InavConfiguratorScreenState();
}

class _InavMenuItem {
  final String id;
  final IconData icon;
  final String title;

  const _InavMenuItem(
      {required this.id, required this.icon, required this.title});
}

class _InavConfiguratorScreenState extends State<InavConfiguratorScreen> {
  int _selectedIndex = 0;
  Timer? _refreshTimer;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  late final MspProvider _mspProvider = MspProvider();
  late final InavSettingsProvider _settingsProvider =
      InavSettingsProvider(mspProvider: _mspProvider);
  late final InavCapabilitiesProvider _capProvider =
      InavCapabilitiesProvider(mspProvider: _mspProvider);
  late final InavTopBarProvider _topBarProvider =
      InavTopBarProvider(mspProvider: _mspProvider);
  late final InavPortsProvider _portsProvider =
      InavPortsProvider(mspProvider: _mspProvider);

  /// 当前可见页 id，供各页 provider 决定要不要继续轮询。
  final InavPageActivity _activity = InavPageActivity();

  /// 切页保活缓存：**访问过的页面**留下它的 widget 实例。
  ///
  /// 以前切页会重建整棵树 → 页面 `initState` 重新拉一遍 → 每次换页都白屏
  /// 一两秒。现在页面留在 `IndexedStack` 里（不可见只是不绘制），provider
  /// 状态、滚动位置、表格里的输入都保留。
  ///
  /// 注意是**懒构建**：没访问过的 id 放 `SizedBox.shrink()`，不会触发它们的
  /// `load()`，否则一进配置器就会同时向飞控发二十多个页面的请求。
  final Map<String, Widget> _pageCache = <String, Widget>{};

  /// 飞控设置界面：只显示“已连接后”的 INAV 左侧项。
  /// 未连接前那组（sitl/help 等）不在飞控设置里展示。
  /// 2026-11-20：按产品要求去掉四个入口——「欢迎页（landing）」「固件刷写
  /// （firmware_flasher）」「仿真（sitl）」「应用选项（options）」。
  /// 页面文件与测试全部保留在盘上，需要时把 id 加回本表与 [_menuIds] 即可复活。
  List<_InavMenuItem> _buildMenuItems(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final items = [
      _InavMenuItem(
          id: 'setup', icon: Icons.settings_input_component, title: l10n.inavTabSetup),
      _InavMenuItem(
          id: 'calibration', icon: Icons.straighten, title: l10n.inavTabCalibration),
      _InavMenuItem(
          id: 'magnetometer', icon: Icons.explore, title: l10n.inavTabMagnetometer),
      _InavMenuItem(
          id: 'configuration', icon: Icons.settings, title: l10n.inavTabConfiguration),
      _InavMenuItem(
          id: 'ports', icon: Icons.usb, title: l10n.inavTabPorts),
      _InavMenuItem(
          id: 'mixer', icon: Icons.merge_type, title: l10n.inavTabMixer),
      _InavMenuItem(
          id: 'outputs', icon: Icons.electrical_services, title: l10n.inavTabOutputs),
      _InavMenuItem(
          id: 'receiver', icon: Icons.sensors, title: l10n.inavTabReceiver),
      _InavMenuItem(
          id: 'auxiliary', icon: Icons.layers, title: l10n.inavTabModes),
      _InavMenuItem(
          id: 'failsafe', icon: Icons.warning_amber, title: l10n.inavTabFailsafe),
      _InavMenuItem(
          id: 'pid_tuning', icon: Icons.tune, title: l10n.inavTabPidTuning),
      _InavMenuItem(
          id: 'advanced_tuning', icon: Icons.insights, title: l10n.inavTabAdvancedTuning),
      _InavMenuItem(
          id: 'adjustments', icon: Icons.tune, title: l10n.inavTabAdjustments),
      _InavMenuItem(
          id: 'gps', icon: Icons.gps_fixed, title: l10n.inavTabGps),
      _InavMenuItem(
          id: 'mission_control', icon: Icons.map, title: l10n.inavTabMissionControl),
      _InavMenuItem(
          id: 'sensors', icon: Icons.sensors_outlined, title: l10n.inavTabSensors),
      _InavMenuItem(
          id: 'osd', icon: Icons.view_in_ar, title: l10n.inavTabOsd),
      _InavMenuItem(
          id: 'led_strip', icon: Icons.lightbulb_outline, title: l10n.inavTabLedStrip),
      _InavMenuItem(
          id: 'onboard_logging', icon: Icons.sd_storage, title: l10n.inavTabOnboardLogging),
      _InavMenuItem(
          id: 'logging', icon: Icons.list_alt, title: l10n.inavTabLogging),
      _InavMenuItem(
          id: 'programming', icon: Icons.code, title: l10n.inavTabProgramming),
      _InavMenuItem(
          id: 'javascript_programming', icon: Icons.javascript, title: l10n.inavTabJavaScriptProgramming),
      _InavMenuItem(
          id: 'cli', icon: Icons.terminal, title: l10n.inavTabCli),
      _InavMenuItem(
          id: 'search', icon: Icons.search, title: l10n.inavTabSearch),
    ];
    assert(items.length == _menuIds.length,
        '菜单项数(${items.length})与 _menuIds(${_menuIds.length})不一致');
    assert(
        [for (final e in items) e.id].join(',') == _menuIds.join(','),
        '菜单顺序与 _menuIds 不一致：${[for (final e in items) e.id]} vs $_menuIds');
    return items;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final cs = ConnectionService();
      if (cs.currentType == ConnectionType.usb && !cs.usbMspProbeFinished) {
        for (var i = 0; i < 40 && !cs.usbMspProbeFinished; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          if (!mounted) return;
        }
      }
      if (cs.isConnected &&
          cs.detectedProtocol != ProtocolType.msp &&
          cs.currentType == ConnectionType.usb) {
        await cs.probeMspProtocol();
      }
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (!mounted) return;
      await _mspProvider.refreshBasicInfo();
      await _capProvider.refresh();
      if (cs.isConnected && cs.detectedProtocol == ProtocolType.msp) {
        // 顶栏对齐官方 periodicStatusUpdater：300ms（原来 5s，电压/传感器方块明显滞后）
        _topBarProvider.startPolling();
      }
    });
  }

  /// 菜单页 id，**顺序必须与 [_buildMenuItems] 完全一致**。
  ///
  /// 这两张表以前不同步：这里少了 `sitl`/`javascript_programming`/`options` 三项，
  /// 而 `_selectedIndex` 索引的是
  /// `_buildMenuItems` 的返回值——于是 `_selectTabById('ports')` 实际跳到
  /// 「输出」页，`_activity` 也会被写成隔壁页的 id（该页的轮询判定随之失效）。
  /// 搜索页的「点结果跳页」同样走这里，所以必须一一对应。
  static const List<String> _menuIds = [
    // ① Setup & Configuration
    'setup', 'calibration', 'magnetometer', 'configuration', 'ports',
    // ② Flight
    'mixer', 'outputs', 'receiver', 'auxiliary', 'failsafe',
    // ③ Tuning
    'pid_tuning', 'advanced_tuning', 'adjustments',
    // ④ Navigation
    'gps', 'mission_control',
    // ⑤ Sensors
    'sensors', 'osd', 'led_strip',
    // ⑥ Logging
    'onboard_logging', 'logging',
    // ⑦ Programming
    'programming', 'javascript_programming',
    // ⑧ Tools
    'cli', 'search',
  ];

  /// 侧栏分组，与官方 `index.html:246+` 的 8 个可折叠组一一对应。
  ///
  /// 官方是「8 组 + 组标题」；我方之前 24 项平铺，磁力计排第 16、
  /// 接收机排第 12，习惯官方菜单的人找不到页面。
  static const List<(String, String, List<String>)> _menuGroups = [
    ('Setup & Configuration', '设置与配置',
        ['setup', 'calibration', 'magnetometer', 'configuration', 'ports']),
    ('Flight', '飞行',
        ['mixer', 'outputs', 'receiver', 'auxiliary', 'failsafe']),
    ('Tuning', '调参', ['pid_tuning', 'advanced_tuning', 'adjustments']),
    ('Navigation', '导航', ['gps', 'mission_control']),
    ('Sensors', '传感器', ['sensors', 'osd', 'led_strip']),
    ('Logging', '日志', ['onboard_logging', 'logging']),
    ('Programming', '编程', ['programming', 'javascript_programming']),
    ('Tools', '工具', ['cli', 'search']),
  ];

  void _selectTabById(String id) {
    final idx = _menuIds.indexOf(id);
    if (idx >= 0 && idx != _selectedIndex) {
      _setSelected(idx);
    }
  }

  /// 切页统一入口：除了切索引，还要告诉后台 provider「现在哪一页可见」，
  /// 不可见的页面就停止轮询 MSP（否则多页同时轮询会把单队列链路堵死）。
  void _setSelected(int index) {
    setState(() => _selectedIndex = index);
    final idx = index.clamp(0, _menuIds.length - 1);
    if (_activity.value != _menuIds[idx]) _activity.value = _menuIds[idx];
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _activity.dispose();
    _topBarProvider.dispose();
    _capProvider.dispose();
    _portsProvider.dispose();
    _settingsProvider.dispose();
    _mspProvider.dispose();
    super.dispose();
  }

  bool _isMobile(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return w < InavWebBreakpoints.phone;
  }

  bool _isTablet(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return w >= InavWebBreakpoints.phone && w < InavWebBreakpoints.tablet;
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<MspProvider>.value(value: _mspProvider),
        ChangeNotifierProvider<InavSettingsProvider>.value(
            value: _settingsProvider),
        ChangeNotifierProvider<InavCapabilitiesProvider>.value(
            value: _capProvider),
        ChangeNotifierProvider<InavTopBarProvider>.value(
            value: _topBarProvider),
      ],
      child: Builder(
        builder: (context) {
          final bg = Theme.of(context).scaffoldBackgroundColor;
          final mobile = _isMobile(context);
          return AgcFlatContainer(
            borderRadius: BorderRadius.zero,
            backgroundColor: bg.withValues(alpha: 0.92),
            child: SafeArea(
              child: mobile
                  ? _buildMobileLayout(context)
                  : _buildDesktopLayout(context),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMobileLayout(BuildContext context) {
    // 手机竖屏给底部四宫格导航，横屏（矮屏）去掉——高度本来就只剩 390。
    final bool showBottomNav =
        !InavWebBreakpoints.isCompactHeight(MediaQuery.sizeOf(context).height);
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: Colors.transparent,
      resizeToAvoidBottomInset: true,
      drawer: Drawer(
        width: 280,
        backgroundColor: Colors.transparent,
        child: _buildSideBar(
          context,
          onItemTap: () => Navigator.of(context).pop(),
          width: double.infinity,
        ),
      ),
      body: SafeArea(
        bottom: !showBottomNav,
        child: Column(
          children: [
            InavTopBar(
              onClose: widget.onBack,
              onMenu: () => _scaffoldKey.currentState?.openDrawer(),
              // 顶栏的解锁前检查徽标点进来 → 直接落到 setup 页的清单。
              onOpenPrearm: () => _selectTabById('setup'),
            ),
            Expanded(child: _buildThemedContent(context)),
            // 手机/窄屏同样给一条日志（官方也是全局一块）。
            const InavLogBar(),
            if (showBottomNav)
              SafeArea(top: false, child: _buildPhoneNav(context)),
          ],
        ),
      ),
    );
  }

  /// 手机底部四宫格：菜单（抽屉）+ 设置 + 调参 + GPS。
  ///
  /// 只放最高频的四个入口，其余 19 项仍在抽屉里，避免底栏被挤成十几个图标。
  Widget _buildPhoneNav(BuildContext context) {
    final items = _buildMenuItems(context);
    int idxOf(String id) => items.indexWhere((e) => e.id == id);

    final targets = <({String? id, IconData icon, String label})>[
      (id: null, icon: Icons.menu, label: AppText.ui('菜单')),
      for (final id in const ['setup', 'pid_tuning', 'gps'])
        if (idxOf(id) >= 0)
          (
            id: id,
            icon: items[idxOf(id)].icon,
            label: items[idxOf(id)].title,
          ),
    ];

    // 当前页不在三个快捷入口里时，高亮「菜单」表示内容来自抽屉。
    final bool onMenuOnly =
        !targets.skip(1).any((t) => idxOf(t.id!) == _selectedIndex);

    return Container(
      height: 56,
      decoration: const BoxDecoration(
        color: _sideBg,
        border: Border(top: BorderSide(color: _sideBorder)),
      ),
      child: Row(
        children: [
          for (final t in targets)
            Expanded(
              child: InkWell(
                onTap: () {
                  if (t.id == null) {
                    _scaffoldKey.currentState?.openDrawer();
                    return;
                  }
                  _setSelected(idxOf(t.id!));
                },
                child: Builder(
                  builder: (context) {
                    final bool selected = t.id == null
                        ? onMenuOnly
                        : idxOf(t.id!) == _selectedIndex;
                    final Color fg = selected ? _sideTextSelected : _sideText;
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(t.icon, size: 20, color: fg),
                        const SizedBox(height: 2),
                        Text(
                          t.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: AgcType.micro,
                            color: fg,
                            fontWeight:
                                selected ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }


  /// INAV 内容区的紧凑浅色主题（官方 12px 排版密度）。
  ///
  /// 只包内容区：顶栏 / 侧栏 / 状态栏仍是深色，不受影响。
  /// 主题实例与「默认深色正文」一起收敛在 [InavContentTheme] 里（含缓存）。
  Widget _buildThemedContent(BuildContext context) {
    // 内容区：紧凑浅色主题 + 默认深色正文。只套 Theme 不够 —— 裸 Text 继承的是
    // 上层 Material 的 DefaultTextStyle（全局主题，深色模式下是白字），会白底白字
    // 看不见。详见 InavContentTheme 注释。
    return InavContentTheme(child: _buildContent(context));
  }

  Widget _buildDesktopLayout(BuildContext context) {
    // 平板（600~1024）把侧栏收成图标 Rail，给内容区让出横向空间。
    final rail = _isTablet(context);
    return Row(
      children: [
        _buildSideBar(context, rail: rail),
        Expanded(
          child: Column(
            children: [
              InavTopBar(onClose: widget.onBack),
              Expanded(child: _buildThemedContent(context)),
              // 官方左下角日志面板（`index.html:174-180`）。
              const InavLogBar(),
              // 状态栏（CPU / 数据错误 / I2C / 解锁标志）：
              // 手机上整条不渲染会让这些数彻底不可见，但 390 宽塞 10 项
              // 会挤成一坨，所以手机端只保留顶栏信息条那一份摘要。
              if (!InavWebBreakpoints.isCompactHeight(
                  MediaQuery.sizeOf(context).height))
                const InavStatusBar(),
            ],
          ),
        ),
      ],
    );
  }

  /// 桌面侧栏宽度（深色宽栏，图标 + 文字横排，对齐官方配置器）。
  static const double _sidebarWidthDesktop = 196;

  /// 平板侧栏宽度（仅图标 Rail）。
  static const double _sidebarWidthTablet = 64;

  // 官方配置器左侧菜单配色（固定深色，不跟随 AGC 主题）。
  static const Color _sideBg = Color(0xFF333333);
  static const Color _sideBorder = Color(0xFF262626);
  static const Color _sideText = Color(0xFFC8C8C8);
  static const Color _sideTextSelected = Color(0xFF4CC2E8);
  static const Color _sideSelectedBg = Color(0xFF1F5A6E);

  Widget _buildSideBar(
    BuildContext context, {
    VoidCallback? onItemTap,
    bool rail = false,
    double? width,
  }) {
    final menuItems = _buildMenuItems(context);
    // 组标题 + 页面项展平成一个列表，供 ListView.builder 按行渲染。
    // Rail（平板/窄栏）下不渲染组标题，只列图标。
    final sideEntries = <Object>[];
    final byId = <String, _InavMenuItem>{for (final e in menuItems) e.id: e};
    for (final g in _menuGroups) {
      if (!rail) {
        sideEntries.add((
          zh: g.$2,
          en: g.$1,
        ));
      }
      for (final id in g.$3) {
        final it = byId[id];
        if (it != null) sideEntries.add(it);
      }
    }
    // 平板横屏空间充足，Rail 加宽到 72，图标更好点（设计稿规则）。
    final double railWidth =
        InavLayout.of(context).isLandscape ? 72 : _sidebarWidthTablet;
    final sideWidth =
        width ?? (rail ? railWidth : _sidebarWidthDesktop);
    return Container(
      width: sideWidth,
      decoration: const BoxDecoration(
        color: _sideBg,
        border: Border(right: BorderSide(color: _sideBorder)),
      ),
      child: Column(
        children: [
          Container(
            height: 48,
            padding: EdgeInsets.symmetric(horizontal: rail ? 0 : 10),
            child: Row(
              mainAxisAlignment:
                  rail ? MainAxisAlignment.center : MainAxisAlignment.start,
              children: [
                if (!rail) ...[
                  const Icon(Icons.flight, size: 16, color: _sideTextSelected),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text(
                      'INAV',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _sideText,
                        fontSize: AgcType.bodySmall,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                ],
                if (widget.onBack != null)
                  InkWell(
                    onTap: widget.onBack,
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.close, size: 15, color: _sideText),
                    ),
                  ),
              ],
            ),
          ),
          Container(height: 1, color: _sideBorder),
          Consumer<InavCapabilitiesProvider>(
            builder: (context, cap, _) {
              if (cap.error == null) return const SizedBox.shrink();
              return Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Text(
                  cap.error!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Color(0xFFFF8A65), fontSize: AgcType.micro),
                ),
              );
            },
          ),
          Expanded(
            child: Builder(
              builder: (ctx) {
                return ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  itemCount: sideEntries.length,
                  itemBuilder: (context, index) {
                    final entry = sideEntries[index];
                    if (entry is ({String zh, String en})) {
                      // 官方组标题：11px、偏灰、不可点（`main.css` 的
                      // `.group-title`）。
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 3),
                        child: Text(
                          AppText.tr(entry.zh, entry.en),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: AgcType.micro,
                            letterSpacing: 0.4,
                            color: Color(0xFF8A8A8A),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      );
                    }
                    final item = entry as _InavMenuItem;
                    final menuIndex =
                        menuItems.indexWhere((e) => e.id == item.id);
                    final cap = context
                        .watch<InavCapabilitiesProvider>()
                        .stateOf(item.id);
                    // 官方从不按固件能力禁用 tab；能力不足只挂一把小锁，
                    // 具体原因交给页内横幅（InavCapabilityBanner）说明。
                    final limited = cap.reason.isNotEmpty &&
                        cap.visibility != CapabilityVisibility.supported;
                    final selected = menuIndex == _selectedIndex;
                    final Color fg = selected ? _sideTextSelected : _sideText;
                    return InkWell(
                      onTap: () {
                        _setSelected(menuIndex);
                        onItemTap?.call();
                      },
                      child: Tooltip(
                        message: limited ? '${item.title} — ${cap.reason}' : item.title,
                        waitDuration: const Duration(milliseconds: 400),
                        child: Container(
                          height: 38,
                          padding: EdgeInsets.symmetric(
                              horizontal: rail ? 0 : 12),
                          decoration: BoxDecoration(
                            color: selected
                                ? _sideSelectedBg.withValues(alpha: 0.45)
                                : Colors.transparent,
                            border: Border(
                              left: BorderSide(
                                color: selected
                                    ? _sideTextSelected
                                    : Colors.transparent,
                                width: 3,
                              ),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: rail
                                ? MainAxisAlignment.center
                                : MainAxisAlignment.start,
                            children: [
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Icon(item.icon,
                                      size: rail ? 19 : 17, color: fg),
                                  if (limited)
                                    Positioned(
                                      top: -3,
                                      right: -4,
                                      child: Icon(Icons.lock_outline,
                                          size: 8,
                                          color: fg.withValues(alpha: 0.85)),
                                    ),
                                ],
                              ),
                              if (!rail) ...[
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    item.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: AgcType.bodySmall,
                                      color: fg,
                                      height: 1.1,
                                      fontWeight: selected
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    final menuItems = _buildMenuItems(context);
    final activeIdx = _selectedIndex.clamp(0, menuItems.length - 1);
    final item = menuItems[activeIdx];
    // 旧实现在这里按 hidden 早退，整页被封禁。官方只按连接状态放行 tab
    // （`js/configurator_main.js:135-152`），能力不足改为页内横幅提示。

    // 懒构建 + 保活：只有真正访问过的页面才会创建 provider（也就不会在
    // 进配置器时同时向飞控发二十多个页面的请求），之后一直留在树里。
    _pageCache.putIfAbsent(item.id, () => _buildPageFor(context, item));

    return Column(
      children: [
        InavCapabilityBanner(pageId: item.id),
        Expanded(
          child: IndexedStack(
            index: activeIdx,
            sizing: StackFit.expand,
            children: [
              for (final mi in menuItems)
                if (mi.id == item.id)
                  _pageCache[item.id]!
                else
                  _pageCache[mi.id] ?? const SizedBox.shrink(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPageFor(BuildContext context, _InavMenuItem item) {
    if (item.id == 'setup') {
      return ChangeNotifierProvider(
        create: (_) =>
            InavSetupProvider(mspProvider: _mspProvider, activity: _activity),
        child: InavSetupPage(activity: _activity),
      );
    }

    if (item.id == 'calibration') {
      return ChangeNotifierProvider(
        create: (_) =>
            InavCalibrationProvider(mspProvider: _mspProvider)..load(),
        child: const InavCalibrationPage(),
      );
    }

    if (item.id == 'ports') {
      return ChangeNotifierProvider<InavPortsProvider>.value(
        value: _portsProvider,
        child: const InavPortsPage(),
      );
    }

    if (item.id == 'receiver') {
      return ChangeNotifierProvider(
        create: (_) => InavReceiverProvider(
            mspProvider: _mspProvider, activity: _activity),
        child: const InavReceiverPage(),
      );
    }

    // Auxiliary (modes)
    if (item.id == 'auxiliary') {
      return ChangeNotifierProvider(
        create: (_) => InavModesProvider(
            mspProvider: _mspProvider, activity: _activity),
        child: const InavModesPage(),
      );
    }

    if (item.id == 'adjustments') {
      return ChangeNotifierProvider(
        create: (_) => InavAdjustmentsProvider(
            mspProvider: _mspProvider, activity: _activity),
        child: const InavAdjustmentsPage(),
      );
    }

    if (item.id == 'failsafe') {
      return ChangeNotifierProvider(
        create: (_) => InavFailsafeProvider(mspProvider: _mspProvider),
        child: const InavFailsafePage(),
      );
    }

    if (item.id == 'pid_tuning') {
      return ChangeNotifierProvider(
        create: (_) => InavPidTuningProvider(mspProvider: _mspProvider),
        child: const InavPidPage(),
      );
    }

    if (item.id == 'advanced_tuning') {
      return ChangeNotifierProvider(
        create: (_) => InavAdvancedTuningProvider(mspProvider: _mspProvider),
        child: const InavAdvancedTuningPage(),
      );
    }

    if (item.id == 'mixer') {
      return InavMixerPage(activity: _activity);
    }

    if (item.id == 'outputs') {
      return InavOutputsPage(activity: _activity);
    }

    if (item.id == 'configuration') {
      return ChangeNotifierProvider(
        create: (_) => InavConfigurationProvider(
            mspProvider: _mspProvider, activity: _activity),
        child: const InavConfigurationPage(),
      );
    }

    if (item.id == 'osd') {
      return ChangeNotifierProvider(
        create: (_) => InavOsdProvider(mspProvider: _mspProvider)..load(),
        child: const InavOsdPage(),
      );
    }

    if (item.id == 'led_strip') {
      return ChangeNotifierProvider(
        create: (_) => InavLedStripProvider(mspProvider: _mspProvider)..load(),
        child: const InavLedPage(),
      );
    }

    if (item.id == 'onboard_logging') {
      return ChangeNotifierProvider(
        create: (_) => InavBlackboxProvider(
            mspProvider: _mspProvider, activity: _activity),
        child: const InavBlackboxPage(),
      );
    }

    if (item.id == 'mission_control') {
      return ChangeNotifierProvider(
        create: (_) => InavMissionProvider(mspProvider: _mspProvider),
        child: const InavMissionPage(),
      );
    }

    if (item.id == 'cli') {
      return InavCliPage(activity: _activity);
    }

    if (item.id == 'gps') {
      return ChangeNotifierProvider(
        create: (_) => InavGpsProvider(
            mspProvider: _mspProvider, activity: _activity),
        child: InavGpsPage(onNavigateToPorts: () => _selectTabById('ports')),
      );
    }

    if (item.id == 'magnetometer') {
      return ChangeNotifierProvider(
        create: (_) => InavMagnetometerProvider(
            mspProvider: _mspProvider, activity: _activity),
        child: InavMagnetometerPage(activity: _activity),
      );
    }

    if (item.id == 'sensors') {
      return ChangeNotifierProvider(
        create: (_) => InavSensorsProvider(
            mspProvider: _mspProvider, activity: _activity),
        child: const InavSensorsPage(),
      );
    }

    if (item.id == 'logging') {
      return ChangeNotifierProvider(
        // 传 activity：官方 note 写明「离开此页面会取消记录」，页面保活后
        // 只能靠可见性句柄来复现这个行为。
        create: (_) => GcsLoggingProvider(
            mspProvider: _mspProvider, activity: _activity),
        child: const InavLoggingPage(),
      );
    }

    if (item.id == 'programming') {
      return ChangeNotifierProvider(
        create: (_) => InavProgrammingProvider(
            mspProvider: _mspProvider, activity: _activity),
        child: const InavProgrammingPage(),
      );
    }

    if (item.id == 'javascript_programming') {
      return ChangeNotifierProvider(
        create: (_) => InavProgrammingProvider(mspProvider: _mspProvider),
        child: const InavJsProgrammingPage(),
      );
    }

    if (item.id == 'search') {
      // 官方搜索是纯前端静态索引（`tabs/search.js`），不需要 MSP；
      // 点击结果按 tabName 直接切页（`search.js:32-37` 的 simClick）。
      return ChangeNotifierProvider(
        create: (_) => InavSearchProvider(),
        child: InavSearchPage(onNavigate: _selectTabById),
      );
    }

    // 未实现 tab：统一占位
    return Padding(
      padding: const EdgeInsets.all(16),
      child: InavPlaceholderPage(tabId: item.id, title: item.title),
    );
  }
}
