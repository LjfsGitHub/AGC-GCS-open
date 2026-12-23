import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/inav/inav_topbar_provider.dart';
import '../../../providers/msp_provider.dart';
import '../../../services/storage_service.dart';
import '../../../utils/app_text.dart';
import 'inav_log_bar.dart';
import 'inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// INAV 顶栏配色：固定复刻官方 INAV Configurator 的深灰外观，
/// **不跟随 AGC 明暗主题**（官方本身就是深灰固定色）。
class InavTopBarColors {
  InavTopBarColors._();

  static const barBg = Color(0xFF3C3C3C);
  static const barBorder = Color(0xFF2B2B2B);

  static const cellBg = Color(0xFF4A4A4A);
  static const cellBorder = Color(0xFF5C5C5C);
  static const cellBgActive = Color(0xFF3F5A66);
  static const cellBorderActive = Color(0xFF4CC2E8);

  /// 未检测到的传感器格子：背景比普通格子更暗，让「没有的」在余光里退后，
  /// 而不是和正常格子一样亮（24px 下只靠图标颜色区分太弱）。
  static const cellBgOff = Color(0xFF3A3A3A);
  static const cellBorderOff = Color(0xFF4C4C4C);

  static const textPrimary = Color(0xFFF2F2F2);
  static const textSecondary = Color(0xFFBFBFBF);
  static const textMuted = Color(0xFF8C8C8C);

  static const sensorOn = Color(0xFF4CC2E8);
  static const sensorOff = Color(0xFF848484);

  /// 官方 `.accicon.error` 的红色（`src/css/main.css:335-337` 的 #d40000），
  /// 状态值 2 时格子整体转红（js/serial_backend.js:564-582）。
  static const sensorError = Color(0xFFD40000);
  static const cellBgError = Color(0xFF5A2A2A);
  static const cellBorderError = Color(0xFFD40000);

  /// 官方三态图标颜色（images/icons/cf_icon_*_active.svg）：
  /// ARM #FFCC00 / FAILSAFE #E60000 / LINK #39A9DC。
  static const armedActive = Color(0xFFFFCC00);
  static const failsafeActive = Color(0xFFE60000);
  static const linkActive = Color(0xFF39A9DC);

  /// 官方 periodicStatusUpdater.js:79-99 的电量条配色。
  static const batteryLow = Color(0xFFD42133);
  static const batteryOk = Color(0xFF59AA29);

  /// 窄屏第三行信息条的底色（比主行再暗一档，视觉上属于「附注」层）。
  static const stripBg = Color(0xFF333333);

  /// 解锁前检查未通过的徽标底色（与错误格同源的暗红）。
  static const prearmBg = Color(0xFF7A2020);
  static const prearmBorder = Color(0xFFD40000);

  static const accent = Color(0xFF2C8CCB);
  static const danger = Color(0xFFB33A3A);
}

/// INAV 顶部状态栏。
///
/// 宽屏（顶栏可用宽 ≥810）沿用官方 9.1 单行布局，与官方同样「一行装下全部」：
/// logo + 版本 | 电压 | ARM·FAILSAFE·LINK | 传感器方块（标签挂方块下沿）|
/// 解锁徽标 | 配置/混控/电池三个下拉 | 折叠 | 退出。
/// 官方 9.1.0 在 1024 窗口（顶栏 ~828）就是一行装完，右侧留空不拉伸
/// （逐像素实测：栏高 41，内容 ~x144..895，x896..1023 全空）。
///
/// 窄屏（手机竖屏 / 桌面窗口 <1006）改三段式（2026-12-06 对齐竞品
/// 移动端 INAV 8.0.1 布局，用户指定「完全对齐」）：
/// 1. 状态卡：左「电池图标 + 总压/串数·单片 + ARM·FAILSAFE·LINK」、
///    中「8 个传感器裸图标（状态色）+ 下方标签」、右「CPU / 存储两片」，
///    整卡带圆角边框；
/// 2. 标识条：菜单 / logo / 机型名 + 版本 / 解锁徽标 / 折叠 / 退出；
/// 3. 档位行：配置文件 / 电池配置 / 混控配置 三个全宽下拉。
///
/// 三段合计 99（手机）/ 105（平板），可用折叠按钮收成 27px 单行，
/// 并按键位记忆。
class InavTopBar extends StatefulWidget {
  /// 退出配置器（对应官方右上角按钮的位置）。
  /// 为空时不渲染该按钮，避免与 AGC 已有的连接管理入口打架。
  final VoidCallback? onClose;

  /// 手机端汉堡菜单入口（窄屏抽屉导航）。
  final VoidCallback? onMenu;

  /// 解锁前检查未通过时，点顶栏徽标跳到 setup 页的「解锁前检查」清单。
  final VoidCallback? onOpenPrearm;

  const InavTopBar({
    super.key,
    this.onClose,
    this.onMenu,
    this.onOpenPrearm,
  });

  @override
  State<InavTopBar> createState() => _InavTopBarState();
}

class _InavTopBarState extends State<InavTopBar> {
  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  /// 矮屏（手机横屏 / 高度不足 560）：顶栏压到 44px 单行。
  bool _isCompactHeight(BuildContext context) =>
      InavWebBreakpoints.isCompactHeight(MediaQuery.sizeOf(context).height);

  bool _hoverClose = false;

  /// 本次会话内的展开/收起覆盖值；null = 读持久化（按宽度形态分键）。
  bool? _expandedOverride;

  /// 折叠后的单行高度。
  static const double _collapsedHeight = 27;

  /// 堆叠布局传感器行高度（方块 + 下挂标签）。
  ///
  /// 三段式堆叠各段高度与总高（2026-12-06 改，对齐竞品移动端布局）：
  /// 状态卡（电池+三态灯 | 8 传感器裸图标 | CPU/存储）+ 机型标识条 +
  /// 三个全宽档位下拉。总高 = 3(上) + 卡 + 2 + 标识条 + 2 + 档位行 +
  /// 3(下) + 1(底边) = 手机 99 / 平板 105。
  double _stackedCardHeight(double w) =>
      w < InavWebBreakpoints.phone ? 42 : 44;

  double _stackedIdentityHeight(double w) =>
      w < InavWebBreakpoints.phone ? 22 : 24;

  double _stackedProfileHeight(double w) =>
      w < InavWebBreakpoints.phone ? 24 : 26;

  double _stackedTotalHeight(double w) =>
      _stackedCardHeight(w) +
      _stackedIdentityHeight(w) +
      _stackedProfileHeight(w) +
      11;

  /// 单行布局真正能放下的最小顶栏宽度。
  ///
  /// 官方 9.1 在 1024 窗口（顶栏 ~828）就把 logo+版本 / 电压 / 三态灯 /
  /// 8 个传感器 / 徽标 / 三个下拉 / 退出全部放进**一行**（内容 ~x144..895）。
  /// 我方按官方同款配置实测最小约 790：
  /// logo 图标 22（<1000 不排字形）+ 分隔 21 + 版本（无 target）~70 +
  /// 电压（单行总压）~68 + 三态灯 48 + 传感器 8×30+7×3 = 261 +
  /// 徽标 26 + 下拉 3×60+8 = 188 + 折叠 26 + 退出 60 + 内边距/缝 ~36。
  ///
  /// 因此阈值取 **810**：桌面窗口 ≥1006（顶栏 = 窗口宽 − 侧栏 196）即走单行，
  /// 与官方一致；低于此值走堆叠（主行 + 传感器行），
  /// 否则传感器区会被压到 0 宽（600~1000 宽时的老事故，
  /// 600 宽曾 RenderFlex 溢出 214px 画黄黑警示条）。
  static const double _singleRowMinWidth = 810;

  bool _isExpanded(double w) {
    final o = _expandedOverride;
    if (o != null) return o;
    // 持久值按「宽度形态」分键（手机 / 宽屏各自记忆），形态变了要重读。
    final form = w < InavWebBreakpoints.phone ? 'phone' : 'wide';
    if (_persistedForm != form) {
      _persistedForm = form;
      // SharedPreferences 在首页首次构建时可能还没 init 完；此时 getBool 会落回
      // 默认 true。等它好了（下一次重建，顶栏每 300ms 会因为 provider 通知重建）
      // 再读真实值，否则「上次收起」在重启后会失效。
      _persistedExpanded = StorageService().isInitialized
          ? StorageService().getInavTopBarExpanded(width: w)
          : null;
    }
    return _persistedExpanded ?? true;
  }

  bool? _persistedExpanded;
  String? _persistedForm;

  void _toggleExpanded(double w) {
    final next = !_isExpanded(w);
    setState(() => _expandedOverride = next);
    // 持久化失败（例如测试环境没有 SharedPreferences）不影响本次会话的显示。
    StorageService().setInavTopBarExpanded(next, width: w).ignore();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<MspProvider, InavTopBarProvider>(
      builder: (context, msp, topBar, _) {
        return LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth;
            // 矮屏（手机横屏）必须压缩顶栏，否则高度会被 chrome 吃掉。
            final compact = _isCompactHeight(context);
            // 单行 vs 堆叠，按**顶栏自身可用宽度**判断，不看窗口宽度：
            // 桌面布局里顶栏宽 = 窗口宽 − 侧栏 196，同一个窗口宽度在
            // 手机/桌面形态下可用宽度差 196+，按窗口宽判断必然错。
            //
            // `w < 600` 的老条件会让 600~1000 宽掉进单行分支：传感器视口被
            // 压成 0（0 格可见），600 宽还溢出 214px。堆叠布局在这些宽度
            // 下反而信息更全（8 格 + 标签 + 机型/CPU/存储），代价只是
            // 多 52px 高度，远好于「传感器全消失」。
            final useStacked = w < _singleRowMinWidth && !compact;
            final expanded = _isExpanded(w);
            final mainRowHeight =
                compact ? 44.0 : (useStacked ? 0.0 : _barHeight(w));

            final double height;
            if (!expanded) {
              height = _collapsedHeight;
            } else if (useStacked) {
              // 三段式：状态卡 + 标识条 + 档位行（对齐竞品移动端布局）。
              height = _stackedTotalHeight(w);
            } else {
              height = mainRowHeight;
            }

            return Container(
              // `decoration.border` 会额外占 1px，不显式加回来内容就溢出。
              height: height,
              decoration: const BoxDecoration(
                color: InavTopBarColors.barBg,
                border: Border(
                  bottom: BorderSide(color: InavTopBarColors.barBorder),
                ),
              ),
              child: !expanded
                  ? _buildCollapsedRow(context, msp, topBar, w)
                  : useStacked
                      ? _buildStackedLayout(context, msp, topBar, w)
                      : _buildMainRow(context, msp, topBar, w,
                          padding: EdgeInsets.symmetric(
                              horizontal: w < 1200 ? 8 : 12)),
            );
          },
        );
      },
    );
  }

  /// 折叠态：只留最关键的四样（连接、电压、异常条数、展开入口）。
  ///
  /// 手机竖屏三行占 97px，矮屏/小屏用户常常宁可看不到传感器也要多一点内容区，
  /// 所以给一个可逆的收起（官方桌面版也有这个 chevron）。
  Widget _buildCollapsedRow(
    BuildContext context,
    MspProvider msp,
    InavTopBarProvider topBar,
    double w,
  ) {
    final v = topBar.analog?.voltageV ?? 0.0;
    // 残压（<1V）视同「没有读数」，理由见 `_buildBattery`。
    final hasReading = v >= 1.0;
    final low =
        hasReading && (topBar.isBatteryLow || topBar.isCellVoltageLow);
    final fails = topBar.prearmFailCount ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          if (widget.onMenu != null)
            GestureDetector(
              onTap: widget.onMenu,
              behavior: HitTestBehavior.opaque,
              child: const Icon(Icons.menu,
                  size: 18, color: InavTopBarColors.textSecondary),
            ),
          if (widget.onMenu != null) const SizedBox(width: 8),
          SvgPicture.asset('assets/inav/inav_logo_mark.svg',
              width: 16, height: 16),
          const SizedBox(width: 8),
          Text(
            hasReading ? '${v.toStringAsFixed(2)}V' : '--',
            style: TextStyle(
              color: !hasReading
                  ? InavTopBarColors.textMuted
                  : (low
                      ? InavTopBarColors.batteryLow
                      : InavTopBarColors.textPrimary),
              fontSize: 11,
              fontWeight: FontWeight.w600,
              height: 1.0,
            ),
          ),
          const SizedBox(width: 8),
          if (fails > 0) ...[
            const Icon(Icons.warning_amber,
                size: 13, color: InavTopBarColors.sensorError),
            const SizedBox(width: 2),
            Text(
              '$fails',
              style: const TextStyle(
                color: InavTopBarColors.sensorError,
                fontSize: AgcType.micro,
                fontWeight: FontWeight.w700,
                height: 1.0,
              ),
            ),
          ],
          const Spacer(),
          if (!topBar.isLinkActive)
            const Padding(
              padding: EdgeInsets.only(right: 6),
              child: Text(
                'LINK',
                style: TextStyle(
                    color: InavTopBarColors.sensorOff,
                    fontSize: 9,
                    height: 1.0),
              ),
            ),
          GestureDetector(
            key: const Key('inav-topbar-collapse'),
            onTap: () => _toggleExpanded(w),
            behavior: HitTestBehavior.opaque,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Icon(Icons.expand_more,
                  size: 18, color: InavTopBarColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------- 三段式堆叠布局（窄屏，对齐竞品移动端） ----------------

  /// 三段式：状态卡（电池+三态灯 | 8 传感器 | CPU/存储）+ 机型标识条 +
  /// 三个全宽档位下拉。竞品移动端（附图）同款结构：三段左右边距一致、
  /// 上下等距，比「主行+传感器行」两段式更矮更整齐。
  Widget _buildStackedLayout(
    BuildContext context,
    MspProvider msp,
    InavTopBarProvider topBar,
    double w,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 3, 6, 3),
      child: Column(
        children: [
          _buildStatusCard(context, topBar, w),
          const SizedBox(height: 2),
          _buildIdentityBar(context, msp, topBar, w),
          const SizedBox(height: 2),
          _buildProfileRow(topBar, w),
        ],
      ),
    );
  }

  /// 第一段：状态卡。圆角边框内三栏 —— 电池块+三态灯 | 8 传感器裸图标 |
  /// CPU/存储两片。传感器在卡内**水平均分**，与卡的左右边距完全对齐。
  Widget _buildStatusCard(
      BuildContext context, InavTopBarProvider topBar, double w) {
    return Container(
      height: _stackedCardHeight(w),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      decoration: BoxDecoration(
        color: InavTopBarColors.cellBg,
        borderRadius: BorderRadius.circular(AgcRadius.xs),
        border: Border.all(color: InavTopBarColors.cellBorder),
      ),
      child: Row(
        children: [
          _buildBatteryNarrow(topBar),
          const SizedBox(width: 6),
          Expanded(child: _buildSensorStrip(context, topBar, w)),
          const SizedBox(width: 6),
          _buildResourceChips(topBar),
        ],
      ),
    );
  }

  /// 状态卡左栏：电池块（总压 + 串数·单片）+ 下方 ARM/FAILSAFE/LINK 三态灯。
  ///
  /// 保 `inav-battery-block` 的 key 与「残压 <1V 不算低压」语义（info_test 锁定），
  /// 文案与旧窄行一致：'14.3V' / '4S·3.6V' / '--'。
  Widget _buildBatteryNarrow(InavTopBarProvider topBar) {
    final v = topBar.analog?.voltageV ?? 0.0;
    final cells = topBar.batteryCells;
    final cellV = topBar.cellVoltageV;
    final hasReading = v >= 1.0;
    final low = hasReading && (topBar.isBatteryLow || topBar.isCellVoltageLow);
    final mainLabel = hasReading ? '${v.toStringAsFixed(1)}V' : '--';
    final subLabel =
        cells > 0 ? '${cells}S·${cellV.toStringAsFixed(1)}V' : null;
    final iconColor = !hasReading
        ? InavTopBarColors.sensorOff
        : (low ? InavTopBarColors.batteryLow : InavTopBarColors.batteryOk);

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          key: const Key('inav-battery-block'),
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
          decoration: BoxDecoration(
            color: low ? InavTopBarColors.cellBgError : InavTopBarColors.cellBg,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(
                color: low
                    ? InavTopBarColors.cellBorderError
                    : InavTopBarColors.cellBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.battery_std_outlined, size: 12, color: iconColor),
              const SizedBox(width: 3),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    mainLabel,
                    maxLines: 1,
                    style: TextStyle(
                      color: !hasReading
                          ? InavTopBarColors.textMuted
                          : (low
                              ? InavTopBarColors.batteryLow
                              : InavTopBarColors.textPrimary),
                      fontSize: AgcType.micro,
                      fontWeight: FontWeight.w600,
                      height: 1.0,
                    ),
                  ),
                  if (subLabel != null) ...[
                    const SizedBox(height: 1),
                    Text(
                      subLabel,
                      maxLines: 1,
                      style: TextStyle(
                        color: topBar.isCellVoltageLow
                            ? InavTopBarColors.batteryLow
                            : InavTopBarColors.textMuted,
                        fontSize: 8,
                        height: 1.0,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 1),
        _buildStatusIcons(topBar, 0, size: 10),
      ],
    );
  }

  /// 状态卡中栏：8 个传感器**裸图标**（无方框），图标按三态着色
  /// （激活蓝 / 未装灰 / 故障红），下方 8px 中文标签。整行在卡内均分，
  /// 与电池栏 / 资源栏的左右边距完全对齐（竞品移动端同款）。
  Widget _buildSensorStrip(
      BuildContext context, InavTopBarProvider topBar, double w) {
    final l10n = AppLocalizations.of(context)!;
    final defs = _sensorDefs(l10n, topBar);
    final iconSize = w < InavWebBreakpoints.phone ? 16.0 : 17.0;
    return Row(
      children: [
        for (final d in defs)
          Expanded(
            child: _sensorStripUnit(
              label: d.$1,
              icon: d.$2,
              active: topBar.isSensorActive(d.$3),
              state: topBar.sensorState(d.$4),
              iconSize: iconSize,
            ),
          ),
      ],
    );
  }

  Widget _sensorStripUnit({
    required String label,
    required IconData icon,
    required bool active,
    required int state,
    required double iconSize,
  }) {
    final error = state > 1;
    final on = !error && (state == 1 || active);
    final statusText =
        error ? AppText.tr('故障', 'error') : AppText.tr('正常', 'ok');
    final Color fg = error
        ? InavTopBarColors.sensorError
        : (on ? InavTopBarColors.sensorOn : InavTopBarColors.sensorOff);
    return Tooltip(
      message: '$label ($statusText)',
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: iconSize, color: fg),
          const SizedBox(height: 1),
          Text(
            label,
            key: Key('inav-sensor-label-$label'),
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.clip,
            style: TextStyle(
              fontSize: 8,
              height: 1.0,
              color: error
                  ? InavTopBarColors.sensorError
                  : InavTopBarColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  /// 状态卡右栏：CPU / 存储两片堆叠小片（竞品移动端同款）。
  /// 文案与旧内嵌信息一致（info_test 锁定）：
  /// 'CPU 6%' / '存储 3.0MB' / '无闪存' / '存储 -'。
  Widget _buildResourceChips(InavTopBarProvider topBar) {
    final cpu = topBar.cpuLoad;
    final free = topBar.freeStorageBytes;
    final storageText = free == null
        ? _t(zh: '存储 -', en: 'Storage -')
        : (free <= 0
            ? _t(zh: '无闪存', en: 'No flash')
            : _t(zh: '存储 ${_fmtMb(free)}', en: 'Storage ${_fmtMb(free)}'));
    Widget chip({required Key key, required String text, Color? color}) {
      return Container(
        key: key,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        decoration: BoxDecoration(
          color: InavTopBarColors.cellBg,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: InavTopBarColors.cellBorder),
        ),
        child: Text(
          text,
          maxLines: 1,
          style: TextStyle(
            color: color ?? InavTopBarColors.textMuted,
            fontSize: 8,
            height: 1.0,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        chip(
          key: const Key('inav-cpu-chip'),
          text: cpu == null ? 'CPU -' : 'CPU $cpu%',
          color: (cpu != null && cpu >= 80)
              ? InavTopBarColors.batteryLow
              : null,
        ),
        const SizedBox(height: 2),
        chip(key: const Key('inav-storage-chip'), text: storageText),
      ],
    );
  }

  /// 第二段：标识条。菜单 + logo + 「机型名 粗体 / 版本 灰」+ 解锁徽标 +
  /// 折叠钮 + 退出，全部垂直居中于同一行（竞品移动端同款）。
  Widget _buildIdentityBar(
    BuildContext context,
    MspProvider msp,
    InavTopBarProvider topBar,
    double w,
  ) {
    final variant = (msp.fcVariant?.trim().isNotEmpty == true)
        ? msp.fcVariant!.trim()
        : 'INAV';
    final version = msp.fcVersion ?? '-';
    final target = msp.target?.trim();
    final hasTarget = target != null && target.isNotEmpty;

    return SizedBox(
      height: _stackedIdentityHeight(w),
      child: Row(
        children: [
          if (widget.onMenu != null) ...[
            GestureDetector(
              onTap: widget.onMenu,
              behavior: HitTestBehavior.opaque,
              child: const Padding(
                padding: EdgeInsets.only(right: 5),
                child: Icon(Icons.menu,
                    size: 18, color: InavTopBarColors.textSecondary),
              ),
            ),
          ],
          SvgPicture.asset('assets/inav/inav_logo_mark.svg',
              width: 14, height: 14),
          const SizedBox(width: 5),
          Flexible(
            child: Text.rich(
              key: const Key('inav-info-model'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              TextSpan(
                children: [
                  if (hasTarget)
                    TextSpan(
                      text: target,
                      style: const TextStyle(
                        color: InavTopBarColors.textPrimary,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        height: 1.0,
                      ),
                    ),
                  TextSpan(
                    text: hasTarget
                        ? '  $variant $version'
                        : '$variant $version',
                    style: const TextStyle(
                      color: InavTopBarColors.textMuted,
                      fontSize: AgcType.micro,
                      height: 1.0,
                    ),
                  ),
                ],
              ),
            ),
          ),
          _buildPrearmBadge(topBar, compact: true),
          GestureDetector(
            key: const Key('inav-topbar-collapse'),
            onTap: () => _toggleExpanded(w),
            behavior: HitTestBehavior.opaque,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 3, vertical: 2),
              child: Icon(Icons.expand_less,
                  size: 16, color: InavTopBarColors.textSecondary),
            ),
          ),
          if (widget.onClose != null) _buildCloseButton(w, height: 18),
        ],
      ),
    );
  }

  /// 第三段：三个**全宽等分**档位下拉（竞品移动端同款：
  /// 配置文件 / 电池配置 / 混控配置），与状态卡、标识条左右完全对齐。
  Widget _buildProfileRow(InavTopBarProvider topBar, double w) {
    final status = topBar.status;
    final h = _stackedProfileHeight(w);
    return SizedBox(
      height: h,
      child: Row(
        children: [
          Expanded(
            child: _profileDropdownWide(
              label: _t(zh: '配置文件', en: 'Config'),
              currentIndex: status?.profile ?? 0,
              count: InavTopBarProvider.configProfileCount,
              height: h,
              onSelected: (i) => _applyConfigProfile(topBar, i),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _profileDropdownWide(
              label: _t(zh: '电池配置', en: 'Battery'),
              currentIndex: status?.batteryProfile ?? 0,
              count: InavTopBarProvider.batteryProfileCount,
              height: h,
              onSelected: (i) => _applyBatteryProfile(topBar, i),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _profileDropdownWide(
              label: _t(zh: '混控配置', en: 'Mixer'),
              currentIndex: status?.mixerProfile ?? 0,
              count: InavTopBarProvider.mixerProfileCount,
              height: h,
              onSelected: (i) => _applyMixerProfile(topBar, i),
            ),
          ),
        ],
      ),
    );
  }

  /// 三段式档位行用的全宽下拉：占满 Expanded 宽度，文本左对齐 + 右侧箭头。
  Widget _profileDropdownWide({
    required String label,
    required int currentIndex,
    required int count,
    required double height,
    required Future<void> Function(int index) onSelected,
  }) {
    return PopupMenuButton<int>(
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 1),
      offset: Offset(0, height + 2),
      color: InavTopBarColors.cellBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
      onSelected: onSelected,
      itemBuilder: (context) {
        return List.generate(count, (i) {
          return PopupMenuItem<int>(
            value: i,
            height: 36,
            child: Text(
              '$label ${i + 1}',
              style: const TextStyle(
                  fontSize: AgcType.bodySmall, color: InavTopBarColors.textPrimary),
            ),
          );
        });
      },
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: InavTopBarColors.cellBg,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: InavTopBarColors.cellBorder),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '$label ${currentIndex + 1}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: InavTopBarColors.textPrimary,
                  fontSize: AgcType.micro,
                  height: 1.0,
                ),
              ),
            ),
            const Icon(Icons.arrow_drop_down,
                size: 14, color: InavTopBarColors.textSecondary),
          ],
        ),
      ),
    );
  }

  /// 顶栏主行（单行布局 = 宽屏唯一一行；矮屏压成 44px 单行）。
  Widget _buildMainRow(
    BuildContext context,
    MspProvider msp,
    InavTopBarProvider topBar,
    double w, {
    required EdgeInsets padding,
  }) {
    return Padding(
      padding: padding,
      child: Row(
        key: const Key('inav-topbar-mainrow'),
        children: [
          if (widget.onMenu != null) ...[
            GestureDetector(
              onTap: widget.onMenu,
              behavior: HitTestBehavior.opaque,
              child: const Padding(
                padding: EdgeInsets.only(right: 8, top: 6, bottom: 6),
                child: Icon(Icons.menu,
                    size: 20, color: InavTopBarColors.textSecondary),
              ),
            ),
          ],
          // 极窄矮屏（<520，例如手机横屏又开着侧栏）连 logo 都放不下，
          // 只留菜单 + 电压 + 状态灯 + 档位 + 退出。
          // 单行 <1000 也不排 INAV 字形（45px）—— 版本串本身就以「INAV」开头，
          // 官方同宽度下这里也只有小字版本串，宽度让给 8 个传感器方块。
          if (!(_isCompactHeight(context) && w < 520))
            _buildLogo(w, showText: w >= 1000),
          _vDivider(w),
          // 版本号：单行布局在主行显示（<1180 不含 target）。
          if (w >= 900) ...[
            _buildVersion(context, msp, w),
            const SizedBox(width: 10),
          ],
          _buildBattery(topBar, w),
          // 极窄矮屏（<520）状态灯也省掉：主行还要留电压和档位入口，
          // ARM/FAILSAFE/LINK 在手机横屏本就看得见 OSD。
          if (!(_isCompactHeight(context) && w < 520)) ...[
            const SizedBox(width: 6),
            _buildStatusIcons(topBar, w),
          ],
          if (_isCompactHeight(context)) ...[
            // 矮屏（手机横屏）单行：宽度不足时按需降级，否则 600/700 宽
            // 会溢出 208px（实测）。矮屏本来就没有信息条兜底，
            // 所以先砍传感器格子数，把电压和状态灯保住。
            if (w >= 1000) ...[
              const SizedBox(width: 8),
              Flexible(
                  fit: FlexFit.loose,
                  child: _buildSensors(context, topBar, w)),
              const SizedBox(width: 8),
              _buildPrearmBadge(topBar),
              _buildProfileDropdowns(topBar, msp, w),
            ] else ...[
              const Spacer(),
            ],
          ] else ...[
            const SizedBox(width: 8),
            // `Expanded` 会把传感器区压到 0 宽而不报错（600~1000 宽实测
            // 0 格可见）。单行分支已由 `_singleRowMinWidth` 兜住宽度，
            // 这里仍用 `Flexible` 防止未来新增控件时静默消失。
            Flexible(fit: FlexFit.loose, child: _buildSensors(context, topBar, w)),
            const SizedBox(width: 8),
            _buildPrearmBadge(topBar),
            _buildProfileDropdowns(topBar, msp, w),
          ],
          if (_isCompactHeight(context)) ...[
            // 矮屏用紧凑档位按钮（宽度不足，三个并列下拉挤到无法点击，
            // 600/700 宽实测会溢出 208px）。解锁徽标放在按钮左边：
            // 「要动档位前先看能不能解锁」的动线。
            _buildPrearmBadge(topBar, compact: true),
            _buildProfileCompact(context, topBar, w),
            const SizedBox(width: 4),
          ],
          // 折叠按钮：宽屏与竖屏堆叠布局都有；**矮屏不显示** ——
          // 那里已经压到 44px，再折到 27 收益很小，而主行 390 宽塞不下。
          if (!_isCompactHeight(context))
            GestureDetector(
              key: const Key('inav-topbar-collapse'),
              onTap: () => _toggleExpanded(w),
              behavior: HitTestBehavior.opaque,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Icon(Icons.expand_less,
                    size: 18, color: InavTopBarColors.textSecondary),
              ),
            ),
          if (widget.onClose != null) ...[
            const SizedBox(width: 4),
            _buildCloseButton(w),
          ],
        ],
      ),
    );
  }

  double _barHeight(double w) {
    if (w < InavWebBreakpoints.phone) return 44;
    if (w < InavWebBreakpoints.tablet) return 48;
    return 56;
  }

  /// 堆叠布局主行高度（2026-12-06 三段式重构后已弃用，保留注释备查）：
  /// 实测主行内容最高 32px（菜单手势区），其余元素 14~26px。
  /// 行高取「最高内容 + 上下各 2」= 36；给到 40+ 上下各多出 4px+ 空白，
  /// 窄屏截图中表现为「图标浮在半空」。

  /// 行内所有格子（传感器方块 / 电压 / 三个下拉 / 退出）统一高度。
  ///
  /// 官方顶部是 110px 双行结构：`#sensor-status` 67px（`main.css:265-290`）、
  /// `#profiles_wrapper_global` 64px（`:1890-1901`），两者几乎等高 —— 视觉上
  /// 右侧就是「一排等高格子」。我方压成 56px 单行后，格子高度必须跟着统一，
  /// 否则传感器方块（32）会比电池/下拉（28）上下各多出 2px，边缘参差。
  ///
  /// 窄屏 26（原 24）：电压块要放「总压 + 串数·单片」两行，24 不够。
  ///
  /// 2026-12-05：28 / 32 是给「纯图标」定的。现在单行布局也要显示文字标签
  /// （图标 15~17 + 间距 1 + 文字 8.5 = 25~27），32 只剩 5px 余量，文字会
  /// 紧贴底边。所以平板提到 30、桌面提到 34（仍在 48/56 的行高之内）。
  double _cellHeight(double w) {
    if (w < InavWebBreakpoints.phone) return 26;
    if (w < InavWebBreakpoints.tablet) return 30;
    return 34;
  }

  Widget _vDivider(double w) => Container(
        width: 1,
        height: _barHeight(w) * 0.5,
        margin: EdgeInsets.symmetric(horizontal: w < 600 ? 6 : 10),
        color: InavTopBarColors.barBorder,
      );

  // ---------------- logo ----------------

  Widget _buildLogo(double w, {required bool showText}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 官方 `index.html:26-33` 的 #logo 是背景图 `images/light-wide-2.svg`：
        // 蓝色（#37A8DB）螺旋桨 + 白色 INAV 字形。这里按官方 SVG 原路径拆成两个
        // 资源（见 assets/inav/inav_logo_*.svg），不再用 Icons.toys 占位。
        SvgPicture.asset(
          'assets/inav/inav_logo_mark.svg',
          width: w < InavWebBreakpoints.phone ? 18 : 22,
          height: w < InavWebBreakpoints.phone ? 18 : 22,
        ),
        if (showText) ...[
          const SizedBox(width: 6),
          SvgPicture.asset(
            'assets/inav/inav_logo_word.svg',
            height: 16,
            // 官方 viewBox 157x56 → 16 高约 45 宽，与原来的手打 INAV 同宽。
          ),
        ],
      ],
    );
  }

  // ---------------- 版本 ----------------

  Widget _buildVersion(BuildContext context, MspProvider msp, double w) {
    final variant = (msp.fcVariant?.trim().isNotEmpty == true)
        ? msp.fcVariant!.trim()
        : 'INAV';
    final version = msp.fcVersion ?? '-';
    final target = msp.target?.trim();
    // 单行 <1180 不排 [target]（~70px）：官方同宽度段版本串也更短，
    // 宽度让给 8 个传感器方块；机型名在设置页「信息」表里仍可见。
    final targetSuffix =
        (w >= 1180 && target != null && target.isNotEmpty) ? ' [$target]' : '';
    return Text(
      '$variant $version$targetSuffix',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: InavTopBarColors.textSecondary,
        fontSize: 11,
        height: 1.0,
      ),
    );
  }

  // ---------------- 电压 ----------------

  /// 电压块（单行布局）。
  ///
  /// 竞品顶栏给的是三行 `14.34V / 4S / 3.58V`：总压只说明「大概还有多少」，
  /// **单片电压才是现场判断某一串拖后腿的依据**，串数则决定了 14.3V 到底是
  /// 3S 的满电还是 4S 的亏电。这三个数 `MSP_ANALOG` 里都有，以前只用了第一个。
  Widget _buildBattery(InavTopBarProvider topBar, double w) {
    final v = topBar.analog?.voltageV ?? 0.0;
    final cells = topBar.batteryCells;
    final cellV = topBar.cellVoltageV;
    // 「没有任何电压读数」和「电压偏低」必须分开：
    // 飞控没接电池时常报 0.0~0.3V 残压，除以串数必然 <3.5V，
    // 旧逻辑会画成红色告警框，每次进配置器都像电池坏了。
    // 真实电池最低 3S ≈ 9V，这里用 1V 作「确实有读数」的门槛。
    final hasReading = v >= 1.0;
    final low = hasReading && (topBar.isBatteryLow || topBar.isCellVoltageLow);
    // 单行 <1180 不排第二行（串数·单片）—— 官方电压块本来就是单行
    // 「-- V」，宽度要让给 8 个传感器方块；串数/单片在设置页信息表可见。
    final showSub = w >= 1180;
    final showIcon = w >= 340;

    final mainLabel =
        !hasReading ? '-- V' : '${v.toStringAsFixed(1)} V';
    final subLabel = cells > 0
        ? '${cells}S · ${cellV.toStringAsFixed(2)}V/cell'
        : null;

    return Container(
      key: const Key('inav-battery-block'),
      height: _cellHeight(w),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: low ? InavTopBarColors.cellBgError : InavTopBarColors.cellBg,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(
            color: low
                ? InavTopBarColors.cellBorderError
                : InavTopBarColors.cellBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showIcon) ...[
            Icon(Icons.battery_std_outlined,
                size: 14,
                color: !hasReading
                    ? InavTopBarColors.sensorOff
                    : (low
                        ? InavTopBarColors.batteryLow
                        : InavTopBarColors.textSecondary)),
            const SizedBox(width: 4),
          ],
          // 官方 `.battery-status` 宽度=battery_percentage%，低压转红
          // （js/periodicStatusUpdater.js:79-99）。只在 ≥1280 的宽单行排：
          // 1024~1280 段单行宽度刚够 8 个传感器，电量条（34px）让位。
          if (hasReading && w >= 1280) ...[
            _buildBatteryBar(topBar),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mainLabel,
                  maxLines: 1,
                  style: TextStyle(
                    color: !hasReading
                        ? InavTopBarColors.textMuted
                        : (low
                            ? InavTopBarColors.batteryLow
                            : InavTopBarColors.textPrimary),
                    fontSize: AgcType.bodySmall,
                    fontWeight: FontWeight.w600,
                    height: 1.0,
                  ),
                ),
                if (subLabel != null && showSub) ...[
                  const SizedBox(height: 1),
                  Text(
                    subLabel,
                    maxLines: 1,
                    style: TextStyle(
                      // 单片电压偏低时同色告警，否则用次级灰。
                      color: topBar.isCellVoltageLow
                          ? InavTopBarColors.batteryLow
                          : InavTopBarColors.textMuted,
                      fontSize: AgcType.micro,
                      height: 1.0,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBatteryBar(InavTopBarProvider topBar) {
    return Container(
      width: 30,
      height: 5,
      decoration: BoxDecoration(
        color: const Color(0xFF3A3A3A),
        borderRadius: BorderRadius.circular(2),
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          key: const Key('inav-battery-bar'),
          width: 30 * (topBar.batteryPercent.clamp(0, 100) / 100),
          height: 5,
          decoration: BoxDecoration(
            color: topBar.isBatteryLow
                ? InavTopBarColors.batteryLow
                : InavTopBarColors.batteryOk,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }

  Widget _statusIcon({
    required Key key,
    required IconData icon,
    required bool active,
    required Color activeColor,
    required String label,
    required double size,
  }) {
    return Tooltip(
      message: label,
      child: Container(
        key: key,
        width: size,
        height: size,
        alignment: Alignment.center,
        child: Icon(
          icon,
          size: size - 2,
          color: active ? activeColor : InavTopBarColors.sensorOff,
        ),
      ),
    );
  }

  /// 官方 index.html:165-168 的 ARM / FAILSAFE / LINK 三态图标。
  Widget _buildStatusIcons(InavTopBarProvider topBar, double w,
      {double? size}) {
    final s = size ?? (w < InavWebBreakpoints.phone ? 14.0 : 18.0);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _statusIcon(
          key: const Key('inav-arm-icon'),
          icon: Icons.play_arrow,
          active: topBar.isArmed,
          activeColor: InavTopBarColors.armedActive,
          label: 'ARM',
          size: s,
        ),
        _statusIcon(
          key: const Key('inav-failsafe-icon'),
          icon: Icons.warning_amber,
          active: topBar.isFailsafeActive,
          activeColor: InavTopBarColors.failsafeActive,
          label: 'FAILSAFE',
          size: s,
        ),
        _statusIcon(
          key: const Key('inav-link-icon'),
          icon: Icons.link,
          active: topBar.isLinkActive,
          activeColor: InavTopBarColors.linkActive,
          label: 'LINK',
          size: s,
        ),
      ],
    );
  }

  // ---------------- 解锁前检查徽标 ----------------

  /// 解锁前检查未通过时的角标：`⚠ 2`。
  ///
  /// 官方只在 setup 页列清单，顶栏完全看不到「现在能不能解锁」。现场最常见的
  /// 问题就是「按了 ARM 不动」，而这个数就是答案；点一下直接跳到清单页。
  Widget _buildPrearmBadge(InavTopBarProvider topBar, {bool compact = false}) {
    final fails = topBar.prearmFailCount;
    if (fails == null || fails <= 0) return const SizedBox.shrink();
    final content = Container(
      key: const Key('inav-prearm-badge'),
      height: compact
          ? 14
          : _cellHeight(MediaQuery.sizeOf(context).width) - 8,
      padding: EdgeInsets.symmetric(horizontal: compact ? 3 : 5),
      decoration: BoxDecoration(
        color: InavTopBarColors.prearmBg,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: InavTopBarColors.prearmBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.warning_amber,
              size: compact ? 9 : 12, color: InavTopBarColors.failsafeActive),
          SizedBox(width: compact ? 1 : 2),
          Text(
            '$fails',
            style: TextStyle(
              color: InavTopBarColors.textPrimary,
              fontSize: compact ? 8.5 : 10,
              fontWeight: FontWeight.w700,
              height: 1.0,
            ),
          ),
        ],
      ),
    );
    final tip = _t(
        zh: '$fails 项阻止解锁，点击查看详情',
        en: '$fails arming blocker(s), tap for details');
    return Tooltip(
      message: tip,
      child: widget.onOpenPrearm == null
          ? content
          : GestureDetector(
              onTap: widget.onOpenPrearm,
              behavior: HitTestBehavior.opaque,
              child: content,
            ),
    );
  }

  static String _fmtMb(int bytes) {
    final mb = bytes / (1024 * 1024);
    if (mb >= 10) return '${mb.toStringAsFixed(0)}MB';
    return '${mb.toStringAsFixed(1)}MB';
  }

  // ---------------- 传感器方块 ----------------

  /// (文案, 图标, 位掩码, MSP_SENSOR_STATUS 下标, 窄屏是否保留)
  /// 顺序照抄官方 `index.html:128-155`：
  /// gyro → accel → mag → baro → gps → opflow → sonar → airspeed。
  List<(String, IconData, int, int, bool)> _sensorDefs(
      AppLocalizations l10n, InavTopBarProvider topBar) {
    return [
      (
        l10n.inavSensorStatusGyroShort,
        Icons.sensors_outlined,
        InavTopBarProvider.sensorGyro,
        InavTopBarProvider.healthGyro,
        true
      ),
      (
        l10n.inavSensorStatusAccelShort,
        Icons.speed_outlined,
        InavTopBarProvider.sensorAcc,
        InavTopBarProvider.healthAcc,
        true
      ),
      (
        l10n.inavSensorStatusMagShort,
        Icons.explore_outlined,
        InavTopBarProvider.sensorMag,
        InavTopBarProvider.healthMag,
        true
      ),
      (
        l10n.inavSensorStatusBaroShort,
        Icons.thermostat_outlined,
        InavTopBarProvider.sensorBaro,
        InavTopBarProvider.healthBaro,
        true
      ),
      (
        l10n.inavSensorStatusGpsShort,
        Icons.gps_fixed_outlined,
        InavTopBarProvider.sensorGps,
        InavTopBarProvider.healthGps,
        true
      ),
      (
        l10n.inavSensorOpticalFlowShort,
        Icons.center_focus_strong_outlined,
        InavTopBarProvider.sensorOpflow,
        InavTopBarProvider.healthOpflow,
        false
      ),
      (
        l10n.inavSensorStatusSonarShort,
        Icons.radar_outlined,
        InavTopBarProvider.sensorSonar,
        InavTopBarProvider.healthSonar,
        false
      ),
      (
        l10n.inavSensorAirspeedShort,
        Icons.air_outlined,
        InavTopBarProvider.sensorSpeed,
        InavTopBarProvider.healthSpeed,
        false
      ),
    ];
  }

  Widget _buildSensors(
    BuildContext context, InavTopBarProvider topBar, double w,
    {bool all = false, bool labels = true}) {
    final l10n = AppLocalizations.of(context)!;
    // 单行布局时窄屏只保留核心 4 个（要跟电压/下拉抢宽度）。
    final defs = (!all && w < _singleRowMinWidth)
        ? _sensorDefs(l10n, topBar).where((d) => d.$5).toList()
        : _sensorDefs(l10n, topBar);

    // 单行布局（宽屏 / 矮屏）：传感器与电压/下拉同一行。
    // 方块边长与行内其他格子同高（`_cellHeight`），标签挂在方块下沿 ——
    // 官方就是「方块垂直居中、标签在下」，方块中心仍与电压块/下拉对齐。
    final compact = _isCompactHeight(context);
    final side = compact ? 26.0 : _cellHeight(w);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < defs.length; i++) ...[
            if (i > 0) const SizedBox(width: 3),
            _sensorUnit(
              label: defs[i].$1,
              icon: defs[i].$2,
              active: topBar.isSensorActive(defs[i].$3),
              state: topBar.sensorState(defs[i].$4),
              square: side,
              rowHeight: compact ? 44.0 : _barHeight(w),
              iconSize: (side * 0.56).roundToDouble(),
              // 单行也给文字标签（挂在方块下沿，不占方块高度）。
              // 旧实现单行没有标签，「屏幕越宽反而越看不懂」。
              showLabel: labels,
              labelFont: 7.5,
            ),
          ],
        ],
      ),
    );
  }

  /// 官方 9.1 风格的传感器单元：圆角方块（状态色边框/底色）+ 方块下沿小标签。
  ///
  /// 结构来自官方 9.1.0 截图逐像素测量：~28px 方块在 41px 栏里**垂直居中**，
  /// 标签在方块**下方**（不占方块高度，挂在栏的下缘空间）。方块中心 = 栏中心，
  /// 因此同一行里电压块 / 下拉 / 退出按钮的中心仍与方块对齐。
  ///
  /// 三态配色（`js/serial_backend.js:564-582`）：0 未装（灰暗）、1 正常（蓝）、
  /// 2 故障（红）；未读到 MSP_SENSOR_STATUS 时退回 activeSensors 位判定。
  Widget _sensorUnit({
    required String label,
    required IconData icon,
    required bool active,
    required int state,
    required double square,
    required double rowHeight,
    required double iconSize,
    required bool showLabel,
    required double labelFont,
  }) {
    final error = state > 1;
    final on = !error && (state == 1 || active);
    final statusText =
        error ? AppText.tr('故障', 'error') : AppText.tr('正常', 'ok');

    final Color fg = error
        ? InavTopBarColors.sensorError
        : (on ? InavTopBarColors.sensorOn : InavTopBarColors.sensorOff);

    // 官方实测配色（9.1.0 截图采样）：激活格是蓝 Tint 底（#37566B 实测，
    // 与 cellBgActive #3F5A66 同源）+ 蓝边框 + 蓝图标；故障格红 Tint 底 +
    // 红边框 + 红图标；未装格接近栏底色的暗底 + 暗边框 + 灰图标。
    final deco = BoxDecoration(
      color: error
          ? InavTopBarColors.cellBgError
          : (on ? InavTopBarColors.cellBgActive : InavTopBarColors.cellBgOff),
      borderRadius: BorderRadius.circular(3),
      border: Border.all(
        color: error
            ? InavTopBarColors.cellBorderError
            : (on
                ? InavTopBarColors.cellBorderActive
                : InavTopBarColors.cellBorderOff),
      ),
    );

    final squareBox = Container(
      width: square,
      height: square,
      decoration: deco,
      child: Icon(icon, size: iconSize, color: fg),
    );
    final labelText = Text(
      label,
      key: Key('inav-sensor-label-$label'),
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.clip,
      style: TextStyle(
        fontSize: labelFont,
        height: 1.0,
        color: error
            ? InavTopBarColors.sensorError
            : (on
                ? InavTopBarColors.textSecondary
                : InavTopBarColors.sensorOff),
      ),
    );

    return Tooltip(
      message: '$label ($statusText)',
      child: SizedBox(
        width: square,
        height: rowHeight,
        // 方块在行高内垂直居中（与电压块/下拉/退出同一中心线），
        // 标签挂在栏的下缘空间（官方同款位置）。
        child: Stack(
          alignment: Alignment.center,
          children: [
            Center(child: squareBox),
            if (showLabel)
              Positioned(
                bottom: rowHeight >= 50 ? 2.0 : 1.0,
                left: 0,
                right: 0,
                child: Center(child: labelText),
              ),
          ],
        ),
      ),
    );
  }

  // ---------------- 配置/混控/电池档位 ----------------

  /// 应用配置档（宽屏下拉与窄屏弹层共用）。
  Future<void> _applyConfigProfile(
      InavTopBarProvider topBar, int index) async {
    final ok = await topBar.setConfigProfile(index);
    InavLog.instance.log(ok
        ? _t(zh: '已切换控制档 ${index + 1}',
            en: 'Loaded control profile ${index + 1}')
        : _t(zh: '切换控制档失败', en: 'Failed to switch control profile'));
    if (!mounted) return;
    _toast(ok
        ? _t(zh: '已切换控制档 ${index + 1}',
            en: 'Loaded control profile ${index + 1}')
        : _t(zh: '切换配置档失败，固件可能不支持。', en: 'Failed to switch config profile.'));
  }

  /// 应用混控档：官方 `configurator_main.js:613-637` 要求先确认再重启。
  Future<void> _applyMixerProfile(
      InavTopBarProvider topBar, int index) async {
    final confirmed = await _confirm(
      title: _t(zh: '切换混控档', en: 'Switch mixer profile'),
      message: _t(zh: '切换混控档需要重启飞控。要继续吗？',
          en: 'Changing mixer profiles requires a reboot. Continue?'),
    );
    if (!mounted) return;
    if (!confirmed) {
      // 父级已经在乐观更新里改了选中值，靠父级刷新弹回去。
      topBar.refresh();
      return;
    }
    InavLog.instance.log(
        _t(zh: '正在切换混控档…设备将重启', en: 'Switching mixer profile, device will reboot'));
    final ok = await topBar.setMixerProfile(index);
    if (!mounted) return;
    if (!ok) {
      _toast(_t(zh: '切换混控档失败。', en: 'Failed to switch mixer profile.'));
    }
  }

  /// 应用电池档。
  Future<void> _applyBatteryProfile(
      InavTopBarProvider topBar, int index) async {
    final ok = await topBar.setBatteryProfile(index);
    InavLog.instance.log(ok
        ? _t(zh: '已切换电池档 ${index + 1}',
            en: 'Loaded battery profile ${index + 1}')
        : _t(zh: '切换电池档失败', en: 'Failed to switch battery profile'));
    if (!mounted) return;
    _toast(ok
        ? _t(zh: '已切换电池档 ${index + 1}',
            en: 'Loaded battery profile ${index + 1}')
        : _t(zh: '切换电池档失败，固件可能不支持。', en: 'Failed to switch battery profile.'));
  }

  /// 宽屏（≥600）的三个并列下拉（官方 `index.html:97-118` 的 select）。
  Widget _buildProfileDropdowns(
      InavTopBarProvider topBar, MspProvider msp, double w) {
    final status = topBar.status;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _profileDropdown(
          label: AppText.tr('配置', 'Config'),
          currentIndex: status?.profile ?? 0,
          count: InavTopBarProvider.configProfileCount,
          width: w,
          onSelected: (i) => _applyConfigProfile(topBar, i),
        ),
        SizedBox(width: w < InavWebBreakpoints.phone ? 2 : 4),
        _profileDropdown(
          label: AppText.tr('混控', 'Mixer'),
          currentIndex: status?.mixerProfile ?? 0,
          count: InavTopBarProvider.mixerProfileCount,
          width: w,
          onSelected: (i) => _applyMixerProfile(topBar, i),
        ),
        SizedBox(width: w < InavWebBreakpoints.phone ? 2 : 4),
        _profileDropdown(
          label: AppText.tr('电池', 'Batt'),
          currentIndex: status?.batteryProfile ?? 0,
          count: InavTopBarProvider.batteryProfileCount,
          width: w,
          onSelected: (i) => _applyBatteryProfile(topBar, i),
        ),
      ],
    );
  }

  /// 窄屏：一个紧凑按钮显示 `C1·M1·B1`，点开带标签的底部弹层。
  ///
  /// 390 宽放三个并列下拉时每个只有 ~44px，看着就是三个一样的「1▾」，
  /// 既不知道是哪个档、点击目标也小。收成一个按钮 + 弹层后：
  /// 主行腾出 ~90px 给电压和状态灯，弹层里三项都有完整标签与 44px 行高。
  Widget _buildProfileCompact(
      BuildContext context, InavTopBarProvider topBar, double w) {
    final status = topBar.status;
    final text = 'C${(status?.profile ?? 0) + 1}'
        '·M${(status?.mixerProfile ?? 0) + 1}'
        '·B${(status?.batteryProfile ?? 0) + 1}';
    return Tooltip(
      message: _t(zh: '配置 / 混控 / 电池档', en: 'Config / Mixer / Battery profile'),
      child: InkWell(
        onTap: () => _showProfileSheet(context, topBar),
        borderRadius: BorderRadius.circular(3),
        child: Container(
          key: const Key('inav-profile-compact'),
          height: _cellHeight(w),
          padding: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            color: InavTopBarColors.cellBg,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: InavTopBarColors.cellBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                text,
                style: const TextStyle(
                  color: InavTopBarColors.textPrimary,
                  fontSize: AgcType.micro,
                  fontWeight: FontWeight.w600,
                  height: 1.0,
                  letterSpacing: 0.2,
                ),
              ),
              const Icon(Icons.arrow_drop_down,
                  size: 14, color: InavTopBarColors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showProfileSheet(
      BuildContext context, InavTopBarProvider topBar) async {
    final status = topBar.status;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: InavTopBarColors.barBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(10)),
      ),
      builder: (ctx) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      _t(zh: '档位', en: 'Profiles'),
                      style: const TextStyle(
                        color: InavTopBarColors.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close,
                          size: 16, color: InavTopBarColors.textSecondary),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                _profileSheetRow(
                  ctx,
                  label: _t(zh: '配置档', en: 'Config profile'),
                  value: status?.profile ?? 0,
                  count: InavTopBarProvider.configProfileCount,
                  onChanged: (i) {
                    Navigator.of(ctx).pop();
                    _applyConfigProfile(topBar, i);
                  },
                ),
                const SizedBox(height: 8),
                _profileSheetRow(
                  ctx,
                  label: _t(zh: '混控档（会重启）', en: 'Mixer profile (reboots)'),
                  value: status?.mixerProfile ?? 0,
                  count: InavTopBarProvider.mixerProfileCount,
                  onChanged: (i) {
                    Navigator.of(ctx).pop();
                    _applyMixerProfile(topBar, i);
                  },
                ),
                const SizedBox(height: 8),
                _profileSheetRow(
                  ctx,
                  label: _t(zh: '电池档', en: 'Battery profile'),
                  value: status?.batteryProfile ?? 0,
                  count: InavTopBarProvider.batteryProfileCount,
                  onChanged: (i) {
                    Navigator.of(ctx).pop();
                    _applyBatteryProfile(topBar, i);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _profileSheetRow(
    BuildContext context, {
    required String label,
    required int value,
    required int count,
    required ValueChanged<int> onChanged,
  }) {
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                  color: InavTopBarColors.textSecondary, fontSize: AgcType.bodySmall),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: InavTopBarColors.cellBg,
              borderRadius: BorderRadius.circular(3),
              border: Border.all(color: InavTopBarColors.cellBorder),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: value.clamp(0, count - 1),
                isDense: true,
                dropdownColor: InavTopBarColors.cellBg,
                iconEnabledColor: InavTopBarColors.textSecondary,
                style: const TextStyle(
                    color: InavTopBarColors.textPrimary, fontSize: 13),
                items: [
                  for (var i = 0; i < count; i++)
                    DropdownMenuItem<int>(value: i, child: Text('${i + 1}')),
                ],
                onChanged: (v) {
                  if (v != null) onChanged(v);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _toast(String message) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  /// 通用二选一确认框。三端通用：`AlertDialog` 自带宽度约束，
  /// 390 宽手机上也不会溢出（内容用 `Flexible` + 换行）。
  Future<bool> _confirm({
    required String title,
    required String message,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_t(zh: '取消', en: 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(_t(zh: '继续', en: 'Continue')),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Widget _profileDropdown({
    required String label,
    required int currentIndex,
    required int count,
    required double width,
    required Future<void> Function(int index) onSelected,
  }) {
    final compact = width < InavWebBreakpoints.phone;
    final value = compact ? '${currentIndex + 1}' : '$label ${currentIndex + 1}';
    return PopupMenuButton<int>(
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 1),
      offset: Offset(0, _cellHeight(width) + 2),
      color: InavTopBarColors.cellBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
      onSelected: onSelected,
      itemBuilder: (context) {
        return List.generate(count, (i) {
          return PopupMenuItem<int>(
            value: i,
            height: 36,
            child: Text(
              '$label ${i + 1}',
              style: const TextStyle(
                  fontSize: AgcType.bodySmall, color: InavTopBarColors.textPrimary),
            ),
          );
        });
      },
      child: Container(
        height: _cellHeight(width),
        padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 8),
        decoration: BoxDecoration(
          color: InavTopBarColors.cellBg,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: InavTopBarColors.cellBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: const TextStyle(
                color: InavTopBarColors.textPrimary,
                fontSize: AgcType.micro,
                height: 1.0,
              ),
            ),
            Icon(Icons.arrow_drop_down,
                size: compact ? 12 : 16,
                color: InavTopBarColors.textSecondary),
          ],
        ),
      ),
    );
  }

  // ---------------- 退出 ----------------

  Widget _buildCloseButton(double w, {double? height}) {
    final compact = w < InavWebBreakpoints.phone;
    return Tooltip(
      message: _t(zh: '退出配置器', en: 'Exit configurator'),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hoverClose = true),
        onExit: (_) => setState(() => _hoverClose = false),
        child: GestureDetector(
          onTap: widget.onClose,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            height: height ?? _cellHeight(w),
            padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 10),
            decoration: BoxDecoration(
              color: _hoverClose
                  ? const Color(0xFFC94A4A)
                  : InavTopBarColors.danger,
              borderRadius: BorderRadius.circular(3),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.power_settings_new,
                    size: 14, color: Colors.white),
                if (!compact) ...[
                  const SizedBox(width: 5),
                  Text(
                    _t(zh: '退出', en: 'Exit'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      height: 1.0,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
