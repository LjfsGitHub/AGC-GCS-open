import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../providers/inav/mission_provider.dart';
import 'inav_web_metrics.dart';
import 'inav_web_widgets.dart';

String _t(BuildContext context, String zh, String en) {
  final isZh = Localizations.localeOf(context)
      .languageCode
      .toLowerCase()
      .startsWith('zh');
  return isZh ? zh : en;
}

/// 「计划起飞点」区块（官方 `tabs/mission_control.html:184-220`
/// 的 `#missionPlannerHome`，JS 侧 `mission_control.js:1207-1240` + `:3839-3845`）。
///
/// 官方是一张 4 列表格：`[居中按钮] [Lat] [Lon] [Elev]`，
/// 表头文案取 `SafehomeSelected`（英文为空串）/`SafehomeLat`/`SafehomeLon`/`SafehomeAlt`
/// （`mission_control.html:199-202`）。
///
/// 语义要点（读代码确认过，和直觉不同）：
/// - 这个「起飞点」**不写飞控**，只用于高程剖面的高度基准、`.mission` 文件的
///   `home-x`/`home-y` 属性，以及航点「离地高度」的换算；
/// - Lat/Lon 改完立刻生效（`change` 事件 → `HOME.setLat`）；
/// - 坐标都是 0 时官方把高度写成 `N/A`，否则异步取地形高程
///   （`renderHomeTable()`，`:1226-1235`）。
class InavMissionHomeSection extends StatefulWidget {
  final InavMissionProvider provider;
  final bool readOnly;

  /// 「居中对齐到地图中心」——官方读 `map.getView().getCenter()`
  /// （`mission_control.js:3840-3843`）。由页面注入，本组件不持有地图。
  final VoidCallback? onUseMapCenter;

  const InavMissionHomeSection({
    super.key,
    required this.provider,
    this.readOnly = false,
    this.onUseMapCenter,
  });

  @override
  State<InavMissionHomeSection> createState() => _InavMissionHomeSectionState();
}

class _InavMissionHomeSectionState extends State<InavMissionHomeSection> {
  late final TextEditingController _lat = TextEditingController(
      text: _coord(widget.provider.homeLatDeg));
  late final TextEditingController _lon = TextEditingController(
      text: _coord(widget.provider.homeLonDeg));

  /// 官方 `val(HOME.getLatMap())`：整数度不带小数点，其余保留 7 位
  /// （`lat/1e7` 的除法结果）。
  static String _coord(double v) {
    if (v == 0) return '0';
    return v.toStringAsFixed(7);
  }

  @override
  void didUpdateWidget(covariant InavMissionHomeSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final p = widget.provider;
    // 外部（读文件/居中对齐）改过坐标时同步输入框，但别覆盖正在输入的文本。
    if (!_latFocus.hasFocus) _lat.text = _coord(p.homeLatDeg);
    if (!_lonFocus.hasFocus) _lon.text = _coord(p.homeLonDeg);
  }

  final FocusNode _latFocus = FocusNode(debugLabel: 'inavHomeLat');
  final FocusNode _lonFocus = FocusNode(debugLabel: 'inavHomeLon');

  @override
  void dispose() {
    _lat.dispose();
    _lon.dispose();
    _latFocus.dispose();
    _lonFocus.dispose();
    super.dispose();
  }

  Future<void> _commit({double? lat, double? lon}) async {
    if (widget.readOnly) return;
    await widget.provider.setHomePosition(latDeg: lat, lonDeg: lon);
    if (!mounted) return;
    setState(() {
      _lat.text = _coord(widget.provider.homeLatDeg);
      _lon.text = _coord(widget.provider.homeLonDeg);
    });
  }

  Widget _coordField(FocusNode node, TextEditingController c,
      {required ValueChanged<String> onSubmitted}) {
    return SizedBox(
      height: InavWebMetrics.controlHeight,
      child: TextField(
        focusNode: node,
        controller: c,
        enabled: !widget.readOnly,
        keyboardType: const TextInputType.numberWithOptions(
            decimal: true, signed: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'^-?\d*\.?\d*')),
        ],
        style: const TextStyle(fontSize: 11),
        decoration: InavWebInputDecorations.compact(),
        onSubmitted: onSubmitted,
        // 官方绑的是 `change` 事件；Flutter 侧用「失焦提交」等价
        // （每次按键都发地形请求会连打 DEM 文件）。
        onEditingComplete: () {
          onSubmitted(c.text);
          FocusScope.of(context).unfocus();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.provider;
    final elev = p.homeAltM;
    // 官方：两个坐标都是 0 就当成「没设起飞点」，高度显示 N/A。
    final elevText = !p.homeIsSet || elev == null
        ? 'N/A'
        : '${elev.round()} m';

    const headerStyle = TextStyle(
        color: InavWebColors.textPrimary,
        fontSize: 11,
        fontWeight: FontWeight.w600);

    return InavWebSection(
      title: _t(context, '计划起飞点', 'Take Off Home'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // 官方表头第一格是空的（`SafehomeSelected` 英文为空串），
              // 那一列只放一个「移动到视图中心」图标。
              const SizedBox(width: 40),
              Expanded(
                  flex: 4,
                  child: Text(_t(context, '纬度', 'Lat'), style: headerStyle)),
              Expanded(
                  flex: 4,
                  child: Text(_t(context, '经度', 'Lon'), style: headerStyle)),
              SizedBox(
                  width: 90,
                  child: Text(_t(context, '海拔', 'Elev'), style: headerStyle)),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              SizedBox(
                width: 40,
                child: Tooltip(
                  message: _t(context, '移动到视图中心', 'move to center view'),
                  child: InkWell(
                    onTap: widget.readOnly ? null : widget.onUseMapCenter,
                    child: SizedBox(
                      height: InavWebMetrics.controlHeight,
                      child: Icon(
                        Icons.my_location,
                        size: 16,
                        color: widget.readOnly
                            ? InavWebColors.textSecondary.withValues(alpha: 0.35)
                            : InavWebColors.accent,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 4,
                child: Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: _coordField(_latFocus, _lat, onSubmitted: (v) {
                    final d = double.tryParse(v.trim());
                    if (d != null) _commit(lat: d);
                  }),
                ),
              ),
              Expanded(
                flex: 4,
                child: Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: _coordField(_lonFocus, _lon, onSubmitted: (v) {
                    final d = double.tryParse(v.trim());
                    if (d != null) _commit(lon: d);
                  }),
                ),
              ),
              SizedBox(
                width: 90,
                child: Text(
                  elevText,
                  key: const Key('inavMissionHomeElevation'),
                  style: const TextStyle(
                      color: InavWebColors.textPrimary, fontSize: 11),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
