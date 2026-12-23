import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../config/app_theme.dart';
import '../../../models/inav/inav_mission_models.dart';
import '../../../providers/inav/mission_provider.dart';
import '../../../utils/app_text.dart';
import 'inav_web_widgets.dart';
import 'inav_web_metrics.dart';
import '../../../theme/agc_tokens.dart';

/// 官方左栏第 9 块 `#MPeditPoint`（`tabs/mission_control.html:420-604`）。
///
/// 官方结构（`gui_box_titlebar` 1 个 + 内容 1 段）：
/// - 标题条 `EditPointNumber` 文本固定为 `Edit point <n>`（`mission_control.js:2898`），
///   右侧 `btnMenu` 三颗 14×14 图标按钮：显隐（`showHideWPeditButton`）、
///   删除（`removePoint`）、多任务编辑（`editMission`，仅多任务时出现）。
/// - 内容 `#WPeditContent`：类型 / 经纬 / 高度 + 米数 / 海拔基准 / 高程 /
///   离地 / 参数1 / 参数2 / 用户动作 1~4 / 航点选项表 / FW 降落参数。
///
/// 与官方的差异（不返工，写在此处便于对照）：
/// 1. 官方三颗按钮在 27px 标题条里只有 14×14（附 5px margin），触控目标远低于
///    A6 要求的 40dp，且本项目规定 `InavWebSection.trailing` 不放按钮；
///    这里把「显隐 / 删除」放到内容区顶部右侧，尺寸 32dp（手机 40dp）。
/// 2. 官方 `editMission` 只在多任务视图出现，我方不支持多任务，故不渲染。
/// 3. 高程 / 离地两行固定显示 `N/A`：官方从 `api.opentopodata.org` 取地形高程
///    （`waypointCollection.js:433-470`），我方不做外部高程请求。
/// 4. 选中「附加点」（JUMP/SET_HEAD/RTH）本身时不渲染选项表：官方这类点在地图上
///    没有 marker，`selectedMarker` 永远是非附加点，等价的「无法进入该状态」。
///    选项表的配色/列宽见 `_optionsTable`。
class InavMissionPointEditSection extends StatefulWidget {
  final InavMissionProvider provider;
  final bool readOnly;

  const InavMissionPointEditSection({
    super.key,
    required this.provider,
    required this.readOnly,
  });

  @override
  State<InavMissionPointEditSection> createState() =>
      _InavMissionPointEditSectionState();
}

class _InavMissionPointEditSectionState
    extends State<InavMissionPointEditSection> {
  /// 官方 `showHideWPeditButton` 只折叠 `#WPeditContent`，标题条与按钮栏保留。
  bool _collapsed = false;

  /// 落点的进场剖面只在需要时拉一次（9 次往返），不放进页面首屏。
  bool _fwRequested = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.provider;
    final wp = p.selectedWaypoint;
    // 官方 `#MPeditPoint` 初始 `display:none`，点中航点才 `fadeIn(300)`；
    // 未选中时整块不出现（不是显示空表单）。
    if (wp == null) return const SizedBox.shrink();

    final ro = widget.readOnly;
    final isLand = wp.action == InavWpType.land;
    if (isLand && !_fwRequested && !p.fwApproachLoaded && !p.fwApproachBusy) {
      _fwRequested = true;
      WidgetsBinding.instance
          .addPostFrameCallback((_) => p.loadFwApproaches());
    }

    return InavWebSection(
      title: '${AppText.tr('编辑航点', 'Edit point')} ${wp.number}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buttonRow(context, p, wp, ro),
          if (!_collapsed) ...[
            const SizedBox(height: 4),
            _typeRow(context, p, wp, ro),
            _latRow(wp, ro),
            _lonRow(wp, ro),
            _altRow(wp, ro),
            if (_hasP3Label(wp.action)) _seaLevelRow(p, wp, ro),
            _infoRow(AppText.tr('高程', 'Elevation'),
                AppText.tr('N/A', 'N/A')),
            _infoRow(AppText.tr('离地高度', 'Ground dist'),
                AppText.tr('N/A', 'N/A')),
            if (_paramLabel(wp.action, 1) != null) _p1Row(wp, ro),
            if (_paramLabel(wp.action, 2) != null) _p2Row(wp, ro),
            _userActionsRow(p, wp, ro),
            _optionsTable(context, p, wp, ro),
            if (isLand) ...[
              const SizedBox(height: 2),
              _fwLandingBlock(context, p, ro),
            ],
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 标题条按钮栏（官方 424-434）
  // ---------------------------------------------------------------------------

  Widget _buttonRow(BuildContext context, InavMissionProvider p,
      InavWaypoint wp, bool ro) {
    final phone = InavLayout.of(context).isPhone;
    final size = phone ? 40.0 : 32.0;
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        _iconActionButton(
          size: size,
          icon: _collapsed ? Icons.visibility : Icons.visibility_off,
          tooltip: _collapsed
              ? AppText.tr('展开', 'Show')
              : AppText.tr('收起', 'Hide'),
          onPressed: () => setState(() => _collapsed = !_collapsed),
        ),
        const SizedBox(width: 6),
        _iconActionButton(
          size: size,
          icon: Icons.delete_outline,
          tooltip: AppText.tr('删除该点', 'Remove point'),
          color: ro ? null : const Color(0xFFDB250E),
          onPressed: ro ? null : () => _removePoint(context, p),
        ),
      ],
    );
  }

  Widget _iconActionButton({
    required double size,
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
    Color? color,
  }) {
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: size,
        height: size,
        child: OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: Size(size, size),
            shape: const RoundedRectangleBorder(
                borderRadius:
                    BorderRadius.all(Radius.circular(InavWebMetrics.radius))),
            side: const BorderSide(color: InavWebColors.panelBorder),
            backgroundColor: InavWebColors.panelHeaderBg,
          ),
          child: Icon(icon,
              size: 16,
              color: onPressed == null
                  ? InavWebColors.textSecondary.withValues(alpha: 0.4)
                  : (color ?? InavWebColors.textPrimary)),
        ),
      ),
    );
  }

  void _removePoint(BuildContext context, InavMissionProvider p) {
    final err = p.removeSelectedWaypoint();
    if (err == 'jumpTarget' && context.mounted) {
      // 官方 `MissionPlannerJumpTargetRemoval`（mission_control.js:4051-4053）
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(
            AppText.tr('该航点被 JUMP 引为回跳目标，不能删除',
                'This waypoint is a JUMP target and cannot be removed'),
            style: const TextStyle(fontSize: AgcType.bodySmall),
          ),
          duration: const Duration(seconds: 3),
        ));
    }
  }

  // ---------------------------------------------------------------------------
  // 类型 / 经纬 / 高度
  // ---------------------------------------------------------------------------

  /// 官方 `<select id="pointType">`（`mission_control.html:443-451`）只有 4 个
  /// option：Waypoint(1) / PH_TIME(3) / POI(5) / Land(8)。
  Widget _typeRow(BuildContext context, InavMissionProvider p, InavWaypoint wp,
      bool ro) {
    final options = <int, String>{
      InavWpType.waypoint: AppText.tr('航点', 'Waypoint'),
      InavWpType.posHoldTime: AppText.tr('悬停（限时）', 'PH_TIME'),
      InavWpType.setPoi: AppText.tr('兴趣点', 'POI'),
      InavWpType.land: AppText.tr('降落', 'Land'),
    };
    // 从文件/固件读进来的点可能是 JUMP / RTH / SET_HEAD（官方下拉没有这些
    // option，`$('#pointType').val()` 会落到空），Flutter 的
    // DropdownButtonFormField 遇到 items 里没有的 value 会断言，因此补一个
    // 只读的当前值项。选它不会触发 change。
    final current = wp.action;
    if (!options.containsKey(current)) {
      options[current] = AppText.tr('其他（${_typeText(current)}）',
          'Other (${_typeText(current)})');
    }
    return _PointRow(
      label: AppText.tr('类型', 'Type'),
      child: SizedBox(
        height: InavWebMetrics.controlHeight,
        child: DropdownButtonFormField<int>(
          key: ValueKey('pointType_${wp.number}_$current'),
          initialValue: current,
          isExpanded: true,
          isDense: true,
          style: const TextStyle(fontSize: AgcType.bodySmall),
          dropdownColor: AppTheme.dropdownMenuBackground(context),
          decoration: InavWebInputDecorations.flat(),
          items: [
            for (final e in options.entries)
              DropdownMenuItem<int>(
                value: e.key,
                child: Text(e.value, style: const TextStyle(fontSize: AgcType.bodySmall)),
              ),
          ],
          onChanged: ro
              ? null
              : (v) {
                  if (v == null || v == current) return;
                  final ok = p.setSelectedAction(v);
                  if (!ok && context.mounted) {
                    // 官方 `MissionPlannerOnlyOneLandWp`（mission_control.js:3068-3071）
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(SnackBar(
                        content: Text(
                          AppText.tr('任务中只能有一个降落点',
                              'There can be only one landing waypoint'),
                          style: const TextStyle(fontSize: AgcType.bodySmall),
                        ),
                        duration: const Duration(seconds: 3),
                      ));
                  }
                },
        ),
      ),
    );
  }

  Widget _latRow(InavWaypoint wp, bool ro) {
    return _PointRow(
      label: AppText.tr('纬度', 'Latitude'),
      child: _PointField(
        syncKey: 'lat_${wp.number}',
        initial: wp.latDeg.toString(),
        enabled: !ro,
        signed: true,
        decimal: true,
        // 官方 `Math.round(Number(val) * 10000000)`（mission_control.js:3104）
        onCommit: (s) {
          final v = double.tryParse(s.trim());
          if (v != null) widget.provider.setSelectedLatLon(latDeg: v);
        },
      ),
    );
  }

  Widget _lonRow(InavWaypoint wp, bool ro) {
    return _PointRow(
      label: AppText.tr('经度', 'Longitude'),
      child: _PointField(
        syncKey: 'lon_${wp.number}',
        initial: wp.lonDeg.toString(),
        enabled: !ro,
        signed: true,
        decimal: true,
        onCommit: (s) {
          final v = double.tryParse(s.trim());
          if (v != null) widget.provider.setSelectedLatLon(lonDeg: v);
        },
      ),
    );
  }

  /// 官方 `#pointAlt` + 紧随其后的 `#altitudeInMeters`（cm → m 显示，
  /// `mission_control.js:3031-3034` 在 keyup 时刷新）。
  Widget _altRow(InavWaypoint wp, bool ro) {
    return _PointRow(
      label: AppText.tr('高度（cm）', 'Alt (cm)'),
      child: _AltField(
        syncKey: 'alt_${wp.number}',
        initialCm: wp.altCm,
        enabled: !ro,
        onCommit: (v) => widget.provider.setSelectedAltCm(v),
      ),
    );
  }

  /// 官方 `#pointP3class`：`dictOfLabelParameterPoint[type].parameter3` 非空才显示
  /// （只有 WAYPOINT / PH_TIME / LAND 有「Sea level Ref」）。
  Widget _seaLevelRow(InavMissionProvider p, InavWaypoint wp, bool ro) {
    return _PointRow(
      label: AppText.tr('海拔基准', 'Sea level Ref'),
      child: Align(
        alignment: Alignment.centerLeft,
        child: SizedBox(
          width: 40,
          height: 28,
          child: Checkbox(
            value: wp.p3Has(InavWpP3.altType),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
            onChanged: ro
                ? null
                : (v) => p.setSelectedP3Bit(InavWpP3.altType, v ?? false),
          ),
        ),
      ),
    );
  }

  Widget _p1Row(InavWaypoint wp, bool ro) {
    final label = _paramLabel(wp.action, 1) ?? '';
    return _PointRow(
      label: label,
      child: _PointField(
        syncKey: 'p1_${wp.number}',
        initial: '${wp.p1}',
        enabled: !ro,
        signed: true,
        onCommit: (s) {
          final v = int.tryParse(s.trim());
          if (v != null) widget.provider.setSelectedP1(v);
        },
      ),
    );
  }

  Widget _p2Row(InavWaypoint wp, bool ro) {
    final label = _paramLabel(wp.action, 2) ?? '';
    return _PointRow(
      label: label,
      child: _PointField(
        syncKey: 'p2_${wp.number}',
        initial: '${wp.p2}',
        enabled: !ro,
        signed: true,
        onCommit: (s) {
          final v = int.tryParse(s.trim());
          if (v != null) widget.provider.setSelectedP2(v);
        },
      ),
    );
  }

  /// 官方 `#pointP3UserActionClass`：4 个 `userActionContainer`
  /// （`mission_control.html:488-493`），标签是数字 1~4，勾选框在数字后。
  Widget _userActionsRow(InavMissionProvider p, InavWaypoint wp, bool ro) {
    return _PointRow(
      label: AppText.tr('用户动作', 'User actions'),
      alignTop: true,
      child: Wrap(
        spacing: 10,
        runSpacing: 2,
        children: [
          for (var i = 0; i < 4; i++)
            InkWell(
              onTap: ro
                  ? null
                  : () {
                      final bit = InavWpP3.userAction1 + i;
                      p.setSelectedP3Bit(bit, !wp.p3Has(bit));
                    },
              child: SizedBox(
                height: 28,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${i + 1}',
                        style: const TextStyle(
                            fontSize: 11, color: InavWebColors.textPrimary)),
                    const SizedBox(width: 2),
                    SizedBox(
                      width: 26,
                      height: 26,
                      child: Checkbox(
                        value: wp.p3Has(InavWpP3.userAction1 + i),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                        onChanged: ro
                            ? null
                            : (v) => p.setSelectedP3Bit(
                                InavWpP3.userAction1 + i, v ?? false),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 航点选项表（官方 `table.waypointOptionsTable`，mission_control.html:493-517）
  // ---------------------------------------------------------------------------
  //
  // 官方结构：thead 五列 = [新增按钮 30px] / [# 50px] / [类型 80px] /
  // [P1 120px] / [P2 120px]；tbody 每行五列 = [删除按钮] / [#] / [类型] /
  // [P1] / [P2]（`mission_control.js:2121-2233`）。
  // 表头配色 `mission_planer.css:467-472`（底色 #828885、白字）；
  // 偶数行 `#EBE7E7`（同文件 479-482）；新增/删除按钮分别是
  // `#28A745`/`#DB250E`（同文件 559-577），图标 11px。
  // 官方正文字号只有 8px（同文件 435-455），按 A4「12px 正文」放宽到 11px。
  static const Color _optionsHeaderBg = Color(0xFF828885);
  static const Color _optionsAddBg = Color(0xFF28A745);
  static const Color _optionsAddBorder = Color(0xFF218838);
  static const Color _optionsDeleteBg = Color(0xFFDB250E);
  static const Color _optionsDeleteBorder = Color(0xFFB5480E);
  static const Color _optionsZebraBg = Color(0xFFEBE7E7);

  Widget _optionsTable(BuildContext context, InavMissionProvider p,
      InavWaypoint wp, bool ro) {
    // 选中附加点本身时官方不会进这个状态（附加点没有 marker），不渲染。
    if (p.isAttachedAction(wp.action)) return const SizedBox.shrink();

    final phone = InavLayout.of(context).isPhone;
    final options = p.selectedOptions;
    // 手机行高按 A6 的 40dp 触控目标放大（官方的 14px 图标按钮在触屏上按不准）。
    final rowHeight = phone ? 42.0 : 26.0;
    final iconCol = phone ? 44.0 : 24.0;
    final iconSize = phone ? 40.0 : 20.0;

    return Padding(
      padding: const EdgeInsets.only(left: 5, bottom: 5),
      child: LayoutBuilder(
        builder: (context, c) {
          // 官方五列固定 400px；左栏只有 260~360，故窄容器压缩 #/类型 列，
          // P1/P2 平分剩余宽度，保证任何宽度都不横向溢出。
          final narrow = c.maxWidth < 420;
          final table = Table(
            columnWidths: {
              0: FixedColumnWidth(iconCol),
              1: FixedColumnWidth(narrow ? 26 : 34),
              2: FixedColumnWidth(narrow ? 62 : 86),
              3: const FlexColumnWidth(),
              4: const FlexColumnWidth(),
            },
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              TableRow(
                decoration: const BoxDecoration(color: _optionsHeaderBg),
                children: [
                  _optionsCell(
                    child: _optionsIconButton(
                      size: phone ? 40 : 18,
                      icon: Icons.add,
                      bg: _optionsAddBg,
                      border: _optionsAddBorder,
                      tooltip: AppText.tr('添加选项', 'Add option'),
                      onPressed: ro ? null : () => p.addOptionPoint(),
                    ),
                    pad: 2,
                  ),
                  _optionsHeaderText('#'),
                  _optionsHeaderText(AppText.tr('类型', 'Type')),
                  _optionsHeaderText('P1'),
                  _optionsHeaderText('P2'),
                ],
              ),
              for (var r = 0; r < options.length; r++)
                _optionsRow(
                    context, p, options[r], r, ro, rowHeight, iconSize),
            ],
          );
          return table;
        },
      ),
    );
  }

  TableRow _optionsRow(BuildContext context, InavMissionProvider p,
      InavWpOption row, int rowIndex, bool ro, double rowHeight,
      double iconSize) {
    final w = row.waypoint;
    // 官方 P2 只对 JUMP 有语义（`dictOfLabelParameterPoint[6]`），
    // 其余类型把输入框置灰（`mission_control.js:2138-2147`）。
    final p2Enabled = w.action == InavWpType.jump;
    return TableRow(
      decoration: BoxDecoration(
        color: rowIndex.isOdd ? _optionsZebraBg : InavWebColors.panelBg,
        border: const Border(
          bottom: BorderSide(color: InavWebColors.panelBorder),
        ),
      ),
      children: [
        _optionsCell(
          pad: 2,
          child: _optionsIconButton(
            size: iconSize,
            icon: Icons.close,
            bg: _optionsDeleteBg,
            border: _optionsDeleteBorder,
            tooltip: AppText.tr('删除选项', 'Delete option'),
            onPressed: ro ? null : () => p.removeOptionPoint(w.number),
          ),
        ),
        _optionsCell(
          child: Text(
            '${row.index + 1}',
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 11, color: InavWebColors.textPrimary),
          ),
        ),
        _optionsCell(
          pad: 2,
          child: SizedBox(
            height: rowHeight - 4,
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: w.action,
                isExpanded: true,
                isDense: true,
                iconSize: 16,
                style: const TextStyle(
                    fontSize: 11, color: InavWebColors.textPrimary),
                dropdownColor: AppTheme.dropdownMenuBackground(context),
                items: [
                  for (final a in InavMissionProvider.optionActions)
                    DropdownMenuItem<int>(
                      value: a,
                      child: Text(_typeText(a),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11)),
                    ),
                ],
                onChanged: ro
                    ? null
                    : (v) {
                        if (v != null) p.setOptionAction(w.number, v);
                      },
              ),
            ),
          ),
        ),
        _optionsCell(
          pad: 2,
          child: SizedBox(
            height: rowHeight - 4,
            child: _OptionNumberField(
              syncKey: 'optp1_${w.number}',
              initial: p.optionP1Display(w),
              enabled: !ro,
              onCommit: (v) {
                final err = p.setOptionP1(w.number, v);
                if (err != null && context.mounted) {
                  _showOptionError(context, err);
                }
              },
            ),
          ),
        ),
        _optionsCell(
          pad: 2,
          child: SizedBox(
            height: rowHeight - 4,
            child: _OptionNumberField(
              syncKey: 'optp2_${w.number}',
              initial: w.p2,
              enabled: !ro && p2Enabled,
              onCommit: (v) {
                final err = p.setOptionP2(w.number, v);
                if (err != null && context.mounted) {
                  _showOptionError(context, err);
                }
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _optionsCell({required Widget child, double pad = 3}) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: pad, vertical: 2),
      child: child,
    );
  }

  Widget _optionsHeaderText(String text) {
    return _optionsCell(
      child: Text(
        text,
        style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: Colors.white),
      ),
    );
  }

  Widget _optionsIconButton({
    required double size,
    required IconData icon,
    required Color bg,
    required Color border,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: size,
        height: size,
        child: Material(
          color: onPressed == null ? bg.withValues(alpha: 0.45) : bg,
          shape: RoundedRectangleBorder(
            borderRadius:
                const BorderRadius.all(Radius.circular(InavWebMetrics.radius)),
            side: BorderSide(color: border),
          ),
          child: InkWell(
            onTap: onPressed,
            child: Icon(icon, size: size * 0.62, color: Colors.white),
          ),
        ),
      ),
    );
  }

  /// 官方 5 条 `dialog.alert`（`mission_control.js:2186-2206`），
  /// 文案按 `locale/zh_CN/messages.json` 的意思收敛成一行。
  void _showOptionError(BuildContext context, String key) {
    final text = switch (key) {
      'head' => AppText.tr('朝向值不正确，已强制为 -1',
          'Heading value is incorrect, forced to -1'),
      'rth' => AppText.tr('RTH 选项应为 0 或 1，已强制为 0',
          'RTH option must be 0 or 1, forced to 0'),
      'jump' => AppText.tr('JUMP 目标无效，已强制为第 1 个航点',
          'JUMP target invalid, forced to WP 1'),
      'jumpPoi' => AppText.tr('不能跳到 POI，已强制为第 1 个航点',
          'Cannot JUMP to a POI, forced to WP 1'),
      _ => AppText.tr('重复次数不能超过 10，已强制为 0',
          'Repeat must be ≤ 10, forced to 0'),
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(text, style: const TextStyle(fontSize: AgcType.bodySmall)),
        duration: const Duration(seconds: 3),
      ));
  }

  // ---------------------------------------------------------------------------
  // FW 降落参数（官方 `#wpFwLanding`，mission_control.html:502-543）
  // ---------------------------------------------------------------------------
  //
  // 官方这一段在 HTML 里**重复了两遍**（同一个 id `wpFwLanding`），是官方笔误；
  // 浏览器只认第一个，所以按一份渲染。字段直接落到 FW Approach 槽位 8
  // （`selectedFwApproachSlot`），写回仍走页面底部「固定翼进场」区块的保存按钮。
  //
  // 官方切换「海拔基准」时会对进场/降落高度做 ±地形高程 的补偿
  // （mission_control.js:3180-3218）。我方没有地形高程，故只落位不改高度。
  Widget _fwLandingBlock(
      BuildContext context, InavMissionProvider p, bool ro) {
    final a = p.selectedFwApproach;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          AppText.tr('固定翼降落参数', 'FW landing settings'),
          style: const TextStyle(
            fontSize: AgcType.bodySmall,
            fontWeight: FontWeight.bold,
            color: InavWebColors.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        if (a == null)
          Text(
            p.fwApproachBusy
                ? AppText.tr('读取中…', 'Loading…')
                : AppText.tr('未读到槽位 8 的进场剖面', 'Approach slot 8 not loaded'),
            style: const TextStyle(
                fontSize: 11, color: InavWebColors.textSecondary),
          )
        else ...[
          _PointRow(
            label: AppText.tr('进场高度（cm）', 'Approach alt'),
            labelWidth: 120,
            child: _AltField(
              syncKey: 'fwap_${a.index}',
              initialCm: a.approachAltitude,
              enabled: !ro,
              onCommit: (v) => p.updateFwApproach(
                  a.index, a.copyWith(approachAltitude: v)),
            ),
          ),
          _PointRow(
            label: AppText.tr('降落高度（cm）', 'Land alt'),
            labelWidth: 120,
            child: _AltField(
              syncKey: 'fwland_${a.index}',
              initialCm: a.landAltitude,
              enabled: !ro,
              onCommit: (v) =>
                  p.updateFwApproach(a.index, a.copyWith(landAltitude: v)),
            ),
          ),
          _PointRow(
            label: AppText.tr('进场方向', 'Approach dir'),
            labelWidth: 120,
            child: SizedBox(
              height: InavWebMetrics.controlHeight,
              child: DropdownButtonFormField<int>(
                key: ValueKey('fwpdir_${a.index}_${a.direction}'),
                initialValue:
                    a.direction == InavFwApproachDirection.right ? 1 : 0,
                isDense: true,
                isExpanded: true,
                style: const TextStyle(fontSize: AgcType.bodySmall),
                dropdownColor: AppTheme.dropdownMenuBackground(context),
                decoration: InavWebInputDecorations.flat(),
                items: [
                  DropdownMenuItem(
                      value: 0,
                      child: Text(AppText.tr('左', 'Left'),
                          style: const TextStyle(fontSize: AgcType.bodySmall))),
                  DropdownMenuItem(
                      value: 1,
                      child: Text(AppText.tr('右', 'Right'),
                          style: const TextStyle(fontSize: AgcType.bodySmall))),
                ],
                onChanged: ro
                    ? null
                    : (v) => p.updateFwApproach(
                        a.index, a.copyWith(direction: v ?? 0)),
              ),
            ),
          ),
          _headingRow(context, p, a, ro, 1),
          _headingRow(context, p, a, ro, 2),
        ],
      ],
    );
  }

  /// 官方降落航向：数值框 + 「Exclusive」勾选，勾上表示该航向为**排除**方向，
  /// 固件里用负值表示（`getLandHeading1() < 0`，mission_control.js:2886-2889）。
  Widget _headingRow(BuildContext context, InavMissionProvider p,
      InavFwApproach a, bool ro, int idx) {
    final value = idx == 1 ? a.heading1 : a.heading2;
    final negative = value < 0;
    return _PointRow(
      label: AppText.tr('降落航向 $idx', 'Land heading $idx'),
      labelWidth: 120,
      child: Row(
        children: [
          Expanded(
            child: _PointField(
              syncKey: 'fwh${idx}_${a.index}',
              initial: '${value.abs()}',
              enabled: !ro,
              decimal: false,
              onCommit: (s) {
                final v = int.tryParse(s.trim());
                if (v == null) return;
                final signed = negative ? -v.abs() : v.abs();
                p.updateFwApproach(a.index,
                    idx == 1 ? a.copyWith(heading1: signed) : a.copyWith(heading2: signed));
              },
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 26,
            height: 26,
            child: Checkbox(
              value: negative,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              onChanged: ro
                  ? null
                  : (v) {
                      final abs = value.abs();
                      final signed = (v ?? false) ? -abs : abs;
                      p.updateFwApproach(
                          a.index,
                          idx == 1
                              ? a.copyWith(heading1: signed)
                              : a.copyWith(heading2: signed));
                    },
            ),
          ),
          const SizedBox(width: 4),
          Text(AppText.tr('排除', 'Exclusive'),
              style: const TextStyle(
                  fontSize: 11, color: InavWebColors.textSecondary)),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 行骨架
  // ---------------------------------------------------------------------------

  Widget _infoRow(String label, String value) {
    return _PointRow(
      label: label,
      child: Text(
        value,
        style: const TextStyle(fontSize: 11, color: InavWebColors.textSecondary),
      ),
    );
  }

  /// 每行 = 80px 标签（官方 `.point-label`）+ 控件，行距 5px
  /// （`mission_planer.css:238-252`）。窄于 300 时标签折到控件上方，
  /// 避免手机上标签吃掉控件宽度。
  bool _hasP3Label(int action) => _paramLabel(action, 3) != null;

  /// 官方 `dictOfLabelParameterPoint`（`mission_control.js:82-92`）。
  /// 返回 null 表示该参数对这一类型无意义（官方会把整行 `fadeOut`）。
  static String? _paramLabel(int action, int slot) {
    switch (action) {
      case InavWpType.waypoint:
        if (slot == 1) return AppText.tr('速度（cm/s）', 'Speed (cm/s)');
        if (slot == 3) return AppText.tr('海拔基准', 'Sea level Ref');
        return null;
      case InavWpType.posHoldTime:
        if (slot == 1) return AppText.tr('等待时间（s）', 'Wait time (s)');
        if (slot == 2) return AppText.tr('速度（cm/s）', 'Speed (cm/s)');
        if (slot == 3) return AppText.tr('海拔基准', 'Sea level Ref');
        return null;
      case InavWpType.rth:
        if (slot == 1) {
          return AppText.tr('强制降落（非 0）', 'Force land (non zero)');
        }
        return null;
      case InavWpType.jump:
        if (slot == 1) return AppText.tr('目标航点号', 'Target WP number');
        if (slot == 2) {
          return AppText.tr('重复次数（-1 无限）', 'Number of repeat (-1: infinite)');
        }
        return null;
      case InavWpType.setHead:
        if (slot == 1) return AppText.tr('朝向（度）', 'Heading (deg)');
        return null;
      case InavWpType.land:
        if (slot == 3) return AppText.tr('海拔基准', 'Sea level Ref');
        return null;
      default:
        return null;
    }
  }

  static String _typeText(int action) {
    switch (action) {
      case InavWpType.waypoint:
        return 'WAYPOINT';
      case InavWpType.posHoldUnlim:
        return 'PH_UNLIM';
      case InavWpType.posHoldTime:
        return 'PH_TIME';
      case InavWpType.rth:
        return 'RTH';
      case InavWpType.setPoi:
        return 'POI';
      case InavWpType.jump:
        return 'JUMP';
      case InavWpType.setHead:
        return 'SET_HEAD';
      case InavWpType.land:
        return 'LAND';
      default:
        return '$action';
    }
  }
}

/// 官方 `.point`：`margin-bottom 5`、`margin-left 5`，标签宽 80（`point-label`）。
class _PointRow extends StatelessWidget {
  final String label;
  final Widget child;
  final double labelWidth;
  final bool alignTop;

  const _PointRow({
    required this.label,
    required this.child,
    this.labelWidth = 80,
    this.alignTop = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 5, bottom: 5),
      child: LayoutBuilder(builder: (context, c) {
        // 官方标签恒为 inline-block 80px（`mission_planer.css:244-247`）；
        // 只有窄到放不下 100px 控件时才折行，避免桌面左栏（260~360）
        // 也退化成堆叠版式。
        final stacked = c.maxWidth < 220;
        final labelWidget = Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 11,
            color: InavWebColors.textPrimary,
          ),
        );
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              labelWidget,
              const SizedBox(height: 2),
              child,
            ],
          );
        }
        return Row(
          crossAxisAlignment:
              alignTop ? CrossAxisAlignment.start : CrossAxisAlignment.center,
          children: [
            SizedBox(width: labelWidth, child: labelWidget),
            const SizedBox(width: 6),
            Expanded(child: child),
          ],
        );
      }),
    );
  }
}

/// 文本型数值框：官方 `input[type=text]` 的 change 语义（失焦 / 回车才提交），
/// 输入过程中不重建控件，避免光标跳位。
class _PointField extends StatefulWidget {
  final String syncKey;
  final String initial;
  final bool enabled;
  final bool signed;
  final bool decimal;
  final ValueChanged<String> onCommit;

  const _PointField({
    required this.syncKey,
    required this.initial,
    required this.onCommit,
    this.enabled = true,
    this.signed = false,
    this.decimal = false,
  });

  @override
  State<_PointField> createState() => _PointFieldState();
}

class _PointFieldState extends State<_PointField> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.initial);
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(covariant _PointField old) {
    super.didUpdateWidget(old);
    // 换点：强制用新值覆盖；同一点：只在未聚焦时同步外部改动
    if (old.syncKey != widget.syncKey) {
      _ctrl.text = widget.initial;
    } else if (!_focus.hasFocus && _ctrl.text != widget.initial) {
      _ctrl.text = widget.initial;
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  void _commit() {
    final v = _ctrl.text.trim();
    if (v.isEmpty || v == widget.initial) return;
    widget.onCommit(v);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: InavWebMetrics.controlHeight,
      child: TextField(
        controller: _ctrl,
        focusNode: _focus,
        enabled: widget.enabled,
        style: const TextStyle(fontSize: AgcType.bodySmall),
        textAlignVertical: TextAlignVertical.center,
        keyboardType: TextInputType.numberWithOptions(
            decimal: widget.decimal, signed: widget.signed),
        inputFormatters: [
          FilteringTextInputFormatter.allow(
              widget.decimal ? RegExp(r'[0-9\.\-]') : RegExp(r'[0-9\-]')),
        ],
        decoration: InavWebInputDecorations.flat(),
        onSubmitted: (_) => _commit(),
      ),
    );
  }
}

/// 官方 `#pointAlt` + `#altitudeInMeters`：输入 cm，右侧实时显示米。
class _AltField extends StatefulWidget {
  final String syncKey;
  final int initialCm;
  final bool enabled;
  final ValueChanged<int> onCommit;

  const _AltField({
    required this.syncKey,
    required this.initialCm,
    required this.onCommit,
    this.enabled = true,
  });

  @override
  State<_AltField> createState() => _AltFieldState();
}

class _AltFieldState extends State<_AltField> {
  late final TextEditingController _ctrl =
      TextEditingController(text: '${widget.initialCm}');
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(covariant _AltField old) {
    super.didUpdateWidget(old);
    if (old.syncKey != widget.syncKey) {
      _ctrl.text = '${widget.initialCm}';
    } else if (!_focus.hasFocus && _ctrl.text != '${widget.initialCm}') {
      _ctrl.text = '${widget.initialCm}';
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  void _commit() {
    final v = int.tryParse(_ctrl.text.trim());
    if (v == null || v == widget.initialCm) return;
    widget.onCommit(v);
  }

  @override
  Widget build(BuildContext context) {
    final cm = int.tryParse(_ctrl.text.trim()) ?? widget.initialCm;
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: InavWebMetrics.controlHeight,
            child: TextField(
              controller: _ctrl,
              focusNode: _focus,
              enabled: widget.enabled,
              style: const TextStyle(fontSize: AgcType.bodySmall),
              textAlignVertical: TextAlignVertical.center,
              keyboardType:
                  const TextInputType.numberWithOptions(signed: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9\-]')),
              ],
              decoration: InavWebInputDecorations.flat(),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _commit(),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '${(cm / 100).toStringAsFixed(1)}m',
          style: const TextStyle(
              fontSize: 11, color: InavWebColors.textSecondary),
        ),
      ],
    );
  }
}

/// 航点选项表里的紧凑整数框（官方 `.waypointOptionsTable input[type=number]`，
/// `mission_planer.css:451-455`：宽度 100%、字号极小、去掉 spinner）。
///
/// 与 `_PointField` 的差别：
/// 1. 高度由外层 `Table` 行高决定，不再固定 26；
/// 2. 提交后官方会**纠正**非法输入（例如朝向 400 → -1），
///    因此提交后下一帧强制用外部值回填，避免回车提交后框里还留着非法值。
class _OptionNumberField extends StatefulWidget {
  final String syncKey;
  final int initial;
  final bool enabled;
  final ValueChanged<int> onCommit;

  const _OptionNumberField({
    required this.syncKey,
    required this.initial,
    required this.onCommit,
    this.enabled = true,
  });

  @override
  State<_OptionNumberField> createState() => _OptionNumberFieldState();
}

class _OptionNumberFieldState extends State<_OptionNumberField> {
  late final TextEditingController _ctrl =
      TextEditingController(text: '${widget.initial}');
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(covariant _OptionNumberField old) {
    super.didUpdateWidget(old);
    if (old.syncKey != widget.syncKey) {
      _ctrl.text = '${widget.initial}';
    } else if (!_focus.hasFocus && _ctrl.text != '${widget.initial}') {
      _ctrl.text = '${widget.initial}';
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  void _commit() {
    final v = int.tryParse(_ctrl.text.trim());
    if (v == null || v == widget.initial) return;
    widget.onCommit(v);
    // 校验可能把值纠正（provider 已改成安全值），下一帧用外部值覆盖输入框。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final want = '${widget.initial}';
      if (_ctrl.text != want) _ctrl.text = want;
    });
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _ctrl,
      focusNode: _focus,
      enabled: widget.enabled,
      style: const TextStyle(fontSize: 11),
      textAlignVertical: TextAlignVertical.center,
      keyboardType: const TextInputType.numberWithOptions(signed: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9\-]')),
      ],
      decoration: InavWebInputDecorations.compact(),
      onSubmitted: (_) => _commit(),
    );
  }
}
