import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/inav/inav_serial_port.dart';
import '../../../models/inav/inav_serial_port_helper.dart';
import '../../../providers/inav/ports_provider.dart';
import '../../../providers/inav_capabilities_provider.dart';
import '../../../utils/app_text.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../config/app_theme.dart';
import '../../../theme/agc_tokens.dart';

class InavPortsPage extends StatefulWidget {
  const InavPortsPage({super.key});

  @override
  State<InavPortsPage> createState() => _InavPortsPageState();
}

class _InavPortsPageState extends State<InavPortsPage> {
  /// 官方 `ports.js:233-237`：只在 tab 初始化（`on_tab_loaded_handler`）判一次
  /// 「已配置 > 2 个 MSP 端口」，之后编辑不再重复弹。
  bool _mspWarnedOnce = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<InavPortsProvider>().ensureLoaded();
    });
  }

  /// 端口表第一次成型时比对一次官方口径的 MSP 端口数。放在 build 里而不是
  /// `ensureLoaded()` 之后，是因为 `ensureLoaded` 在已有缓存时会直接返回、
  /// 而读取失败后重试成功也要能补上这一判。
  void _maybeWarnOnLoad(InavPortsProvider p) {
    if (_mspWarnedOnce || p.isLoading || p.ports.isEmpty) return;
    _mspWarnedOnce = true;
    if (inavMspPortCount(p.ports) <= 2) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _showMspWarning(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cap = context.watch<InavCapabilitiesProvider>().stateOf('ports');
    final readOnly = cap.isReadOnly;

    return Consumer<InavPortsProvider>(
      builder: (context, p, _) {
        _maybeWarnOnLoad(p);
        final displayedPorts = p.ports
            .where((e) => e.identifier != 20)
            .toList(growable: false); // hide USB VCP like INAV
        return InavWebPage(
          title: AppLocalizations.of(context)!.inavTabPorts,
          actions: _buildTopActions(context, provider: p, readOnly: readOnly),
          scroll: false,
          contentPadding: EdgeInsets.zero,
          bottomBar: InavWebSaveBar(
            enabled: !readOnly && !p.isLoading,
            busy: p.isLoading,
            // 官方 `ports.html:35` 的按钮 key 是 `configurationButtonSave`
            // （「保存并重启」），和实际行为（EEPROM + MSP_SET_REBOOT）一致。
            label: AppLocalizations.of(context)!.inavSaveAndReboot,
            onSave: () => p.save(commit: true, reboot: true),
          ),
          bottomBarInScroll: true,
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (readOnly) ...[
                        InavWebWarning(
                            text:
                                '${AppLocalizations.of(context)!.inavReadOnlyPrefix}：${cap.reason}'),
                        const SizedBox(height: 6),
                      ],
                      if (p.error != null) ...[
                        InavWebWarning(text: p.error!),
                        const SizedBox(height: 6),
                      ],
                      const _PortsHelpNote(),
                      const SizedBox(height: 10),
                      // 官方 `tabs/ports.html:11-24` 是**裸表格**，外面没有任何
                      // `gui_box_titlebar`（`grep -c gui_box_titlebar` = 0），
                      // 所以这里不再套 InavWebSection 标题条。
                      if (p.isLoading && p.ports.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(20),
                          child: Center(
                              child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: InavWebColors.accent)),
                        )
                      else
                        _PortsTable(
                          ports: displayedPorts,
                          allPorts: p.ports,
                          readOnly: readOnly,
                          onUpdatePort: (identifier, updated) =>
                              p.updatePortByIdentifier(identifier, updated),
                          onWarnMsp: _showMspWarning,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _buildTopActions(BuildContext context,
      {required InavPortsProvider provider, required bool readOnly}) {
    final l10n = AppLocalizations.of(context)!;
    return [
      InavWebOutlinedButton(
        label: l10n.inavRefresh,
        icon: Icons.refresh,
        onPressed: provider.isLoading ? null : () => provider.load(),
      ),
      const SizedBox(width: 8),
      Text(
        provider.isDirty ? l10n.inavUnsavedChanges : l10n.inavSynchronized,
        style: TextStyle(
          color: provider.isDirty
              ? InavWebColors.warningText
              : InavWebColors.textSecondary,
          fontSize: AgcType.bodySmall,
        ),
      ),
    ];
  }

  static Future<void> _showMspWarning(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          // 官方用 jBox Modal，标题取 `portsMspWarningTitle`，但 locale 里**没有**
          // 这个键（`ports.js:229` 回落 'MSP Port Warning'），所以中文界面也照
          // 原样显示英文标题；正文是 `portsMspWarning`（`locale/en/messages.json`，
          // zh_CN 缺该键 → i18n 回落英文），这里给中文译文，见 §26 的有意偏差。
          title: Text(l10n.inavMspPortWarning,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          content: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                    text: '${l10n.inavMspPortWarningLead} ',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: l10n.inavMspPortWarningText),
              ],
            ),
            style: const TextStyle(fontSize: 13, height: 1.35),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l10n.inavOk)),
          ],
        );
      },
    );
  }
}

class _PortsHelpNote extends StatelessWidget {
  const _PortsHelpNote();

  /// 官方 `portsHelp` 里的 `<span style="color: red">`，CSS 关键字 red = `#FF0000`。
  static const _dangerRed = Color(0xFFFF0000);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final danger = l10n.inavPortsHelpDanger;
    // 官方 `tabs/ports.html:6-10` 的 `.note`：正文 = `portsHelp`
    // （`locale/zh_CN|en/messages.json`），结构是 `<strong>注意:</strong>`
    // + 一句普通正文 + 括号内一句红字。原来这里是一段自造说明（讲「保存并重启」），
    // 与官方文案无关，R51 换成逐字对齐。
    // 容器样式 `src/css/main.css:1293-1301`：`#fff7cd` 底 + `#ffe55f` 边、
    // 圆角 3、内边距 5/7。
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7CD),
        border: Border.all(color: const Color(0xFFFFE55F)),
        borderRadius: BorderRadius.circular(3),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '${l10n.inavPortsHelpLead} ',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            TextSpan(text: l10n.inavPortsHelpBody),
            // 官方英文版没有这句括注，`app_en.arb` 里留空即不渲染。
            if (danger.isNotEmpty)
              TextSpan(
                text: '（$danger）',
                style: const TextStyle(color: _dangerRed),
              ),
          ],
        ),
        style: const TextStyle(
            color: InavWebColors.textSecondary, fontSize: 11, height: 1.35),
      ),
    );
  }
}

/// 官方 `ports.js:27-47` `checkMSPPortCount()`：数本页渲染出来的行（`:92` 跳过
/// `identifier == 20` 的 USB VCP）里勾了 MSP 的端口数。[excludeIdentifier] 对应
/// 官方「排除当前这个正在被改的复选」的 `excludeCheckbox` 参数。
int inavMspPortCount(List<InavSerialPort> ports, {int? excludeIdentifier}) {
  var count = 0;
  for (final p in ports) {
    if (p.identifier == 20) continue;
    if (excludeIdentifier != null && p.identifier == excludeIdentifier) continue;
    if (inavMaskHas(p.functionMask, 'MSP')) count++;
  }
  return count;
}

/// 官方 `<select>` 的外观：`src/css/main.css:2220-2224`（1px silver、圆角 3、
/// 内边距 1）+ `src/css/tabs/ports.css:54-57`（1px silver）。
///
/// 关键是**不画 label**：列头 `portsConfiguration/portsTelemetryOut/...` 已经
/// 表明语义，官方 `<select>` 里也没有任何文字标签。原来用
/// `InavWebInputDecorations.outlined(labelText: '功能'/'波特率')` 会把浮动标签塞进
/// 单元格，既重复列头，又把 28px 的控件顶到 44px（违反 A4「下拉不浮动 label
/// 挤压高度」），R51 改回无标签的紧凑形态。
InputDecoration _portSelectDecoration() {
  const side = BorderSide(color: Color(0xFFC0C0C0));
  return const InputDecoration(
    isDense: true,
    contentPadding: EdgeInsets.fromLTRB(6, 6, 4, 6),
    border: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(3)), borderSide: side),
    enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(3)), borderSide: side),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(3)),
      borderSide: BorderSide(color: InavWebColors.accent),
    ),
  );
}

class _PortsTable extends StatelessWidget {
  final List<InavSerialPort> ports;
  final List<InavSerialPort> allPorts;
  final bool readOnly;
  final void Function(int identifier, InavSerialPort updated) onUpdatePort;
  final Future<void> Function(BuildContext context) onWarnMsp;

  const _PortsTable({
    required this.ports,
    required this.allPorts,
    required this.readOnly,
    required this.onUpdatePort,
    required this.onWarnMsp,
  });

  int _mspPortCountExcluding({int? excludeIdentifier}) =>
      inavMspPortCount(allPorts, excludeIdentifier: excludeIdentifier);

  /// 官方 `src/css/tabs/ports.css`：表格 100% 宽、单元格边线 #e4e4e4
  /// （:25-30）、偶数行 #f9f9f9（:32-34）、表头 #828885 + 白字 + 12px
  /// （:36-44、:75-81）、单元格内边距 body 6/5/7/5、表头 5/7。
  static const _line = Color(0xFFE4E4E4);
  static const _headerBg = Color(0xFF828885);
  static const _zebra = Color(0xFFF9F9F9);
  static const _minTableWidth = 860.0;

  @override
  Widget build(BuildContext context) {
    if (ports.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(8),
        child: Text(AppLocalizations.of(context)!.inavPortsNoConfig,
            style: const TextStyle(
                color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall)),
      );
    }

    final table = ClipRRect(
      // 官方只给表头左上/右上 5px 圆角（ports.css:83-91）。
      borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
      child: Table(
        // 官方把 table 自身的 left/right/top 边框去掉了（ports.css:15-19），
        // 线来自每个 td 的 border-bottom/left/right。
        border: const TableBorder(
          horizontalInside: BorderSide(color: _line),
          verticalInside: BorderSide(color: _line),
          bottom: BorderSide(color: _line),
          left: BorderSide(color: _line),
          right: BorderSide(color: _line),
        ),
        defaultVerticalAlignment: TableCellVerticalAlignment.top,
        columnWidths: const {
          0: FixedColumnWidth(90),
          1: FixedColumnWidth(180),
          2: FixedColumnWidth(150),
          3: FixedColumnWidth(110),
          4: FixedColumnWidth(150),
          5: FixedColumnWidth(180),
        },
        children: [
          _headerRow(context),
          for (var i = 0; i < ports.length; i++)
            _row(context, ports[i], shaded: i.isOdd),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth >= _minTableWidth) return table;
        // 窄屏（手机竖屏 / 小窗，截图里 725px 就是这种）原先塞进横向滚动：
        // 860px 的表格只能露出前 3 列，「串行数字接收机/传感器/外设」整列被
        // 裁到屏外，既看不出还有内容、也无法一屏改完一个端口。
        // 改成每端口一张卡：字段名在左、控件在右，全部纵向排开。
        return _PortsCards(
          ports: ports,
          readOnly: readOnly,
          onUpdatePort: onUpdatePort,
          onConfigChanged: _handleConfigChange,
        );
      },
    );
  }

  /// Data 列改动前后的 MSP 端口数告警（官方 `ports.js:27-47` 的
  /// `checkMSPPortCount()`），表格与窄屏卡片共用同一份逻辑。
  Future<void> _handleConfigChange(
      BuildContext context, InavSerialPort port, InavSerialPort updated) async {
    if (!readOnly &&
        !inavMaskHas(port.functionMask, 'MSP') &&
        inavMaskHas(updated.functionMask, 'MSP')) {
      final before =
          _mspPortCountExcluding(excludeIdentifier: port.identifier);
      if (before >= 2) {
        await onWarnMsp(context);
      }
    }
    onUpdatePort(port.identifier, updated);
  }

  TableRow _headerRow(BuildContext context) {
    // 列文案按官方 `locale/en|zh_CN/messages.json`：portsIdentifier /
    // portsConfiguration(=Data) / portsTelemetryOut / portsSerialRx /
    // portColumnSensors / portsPeripherals。官方的
    // `inavPortsConfiguration`("Configuration") 与 portsConfiguration("Data")
    // 不是同一个 key，这里改成官方口径。
    Widget h(String text) => Container(
          height: 25,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          child: Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: Colors.white, fontSize: AgcType.bodySmall, height: 1.0)),
        );
    return TableRow(
      decoration: const BoxDecoration(color: _headerBg),
      children: [
        h(AppText.pick(context, zh: '标识符', en: 'Identifier')),
        h(AppText.pick(context, zh: '数据', en: 'Data')),
        h(AppText.pick(context, zh: '遥测输出', en: 'Telemetry')),
        h(AppText.pick(context, zh: '串行数字接收机', en: 'RX')),
        h(AppText.pick(context, zh: '传感器', en: 'Sensors')),
        h(AppText.pick(context, zh: '外设', en: 'Peripherals')),
      ],
    );
  }

  TableRow _row(BuildContext context, InavSerialPort port,
      {required bool shaded}) {
    Widget cell(Widget child) => Container(
          padding: const EdgeInsets.fromLTRB(5, 6, 5, 7),
          child: LayoutBuilder(
            builder: (_, c) => SizedBox(
              width: c.maxWidth,
              child: child,
            ),
          ),
        );

    return TableRow(
      decoration: shaded ? const BoxDecoration(color: _zebra) : null,
      children: [
        cell(_IdentifierCell(identifier: port.identifier)),
        cell(_ConfigCell(
          port: port,
          readOnly: readOnly,
          onChanged: (u) => _handleConfigChange(context, port, u),
        )),
        cell(_SelectWithBaudCell(
          group: 'telemetry',
          port: port,
          readOnly: readOnly,
          onChanged: (u) => onUpdatePort(port.identifier, u),
        )),
        cell(_RxCell(
            port: port,
            readOnly: readOnly,
            onChanged: (u) => onUpdatePort(port.identifier, u))),
        cell(_SelectWithBaudCell(
          group: 'sensors',
          port: port,
          readOnly: readOnly,
          onChanged: (u) => onUpdatePort(port.identifier, u),
        )),
        cell(_SelectWithBaudCell(
          group: 'peripherals',
          port: port,
          readOnly: readOnly,
          onChanged: (u) => onUpdatePort(port.identifier, u),
        )),
      ],
    );
  }
}

/// 窄屏下的端口列表：一端口一张卡，字段名在左、控件在右。
///
/// 与表格是同一批控件（[_ConfigCell] / [_SelectWithBaudCell] / [_RxCell]），
/// 只是把列头挪成行首标签，行为/写回链路完全一致。
class _PortsCards extends StatelessWidget {
  final List<InavSerialPort> ports;
  final bool readOnly;
  final void Function(int identifier, InavSerialPort updated) onUpdatePort;
  final Future<void> Function(
      BuildContext context, InavSerialPort port, InavSerialPort updated)
  onConfigChanged;

  const _PortsCards({
    required this.ports,
    required this.readOnly,
    required this.onUpdatePort,
    required this.onConfigChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final port in ports)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _PortCard(
              port: port,
              readOnly: readOnly,
              onUpdatePort: onUpdatePort,
              onConfigChanged: onConfigChanged,
            ),
          ),
      ],
    );
  }
}

class _PortCard extends StatelessWidget {
  final InavSerialPort port;
  final bool readOnly;
  final void Function(int identifier, InavSerialPort updated) onUpdatePort;
  final Future<void> Function(
      BuildContext context, InavSerialPort port, InavSerialPort updated)
  onConfigChanged;

  const _PortCard({
    required this.port,
    required this.readOnly,
    required this.onUpdatePort,
    required this.onConfigChanged,
  });

  Widget _field(BuildContext context, String label, Widget child) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  height: 1.25,
                  color: InavWebColors.textSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: child),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isSoftSerial = port.identifier >= 30;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: _PortsTable._line),
        borderRadius: BorderRadius.circular(AgcRadius.xs),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: _PortsTable._headerBg,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              children: [
                Text(
                  inavSerialPortName(port.identifier),
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: AgcType.bodySmall,
                      fontWeight: FontWeight.w700),
                ),
                if (isSoftSerial) ...[
                  const SizedBox(width: 6),
                  Tooltip(
                    message: AppLocalizations.of(context)!.inavSoftSerialWarning,
                    child: const Icon(Icons.warning_amber_rounded,
                        size: 14, color: Color(0xFFFFD37A)),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _field(
                  context,
                  AppText.pick(context, zh: '数据', en: 'Data'),
                  _ConfigCell(
                    port: port,
                    readOnly: readOnly,
                    onChanged: (u) => onConfigChanged(context, port, u),
                  ),
                ),
                _field(
                  context,
                  AppText.pick(context, zh: '遥测输出', en: 'Telemetry'),
                  _SelectWithBaudCell(
                    group: 'telemetry',
                    port: port,
                    readOnly: readOnly,
                    onChanged: (u) => onUpdatePort(port.identifier, u),
                  ),
                ),
                // RX 这一格官方就是「复选 + 功能名」，卡片里不再加一层同名
                // 字段标签（否则同一段文字竖着出现两遍）。
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _RxCell(
                    port: port,
                    readOnly: readOnly,
                    onChanged: (u) => onUpdatePort(port.identifier, u),
                  ),
                ),
                _field(
                  context,
                  AppText.pick(context, zh: '传感器', en: 'Sensors'),
                  _SelectWithBaudCell(
                    group: 'sensors',
                    port: port,
                    readOnly: readOnly,
                    onChanged: (u) => onUpdatePort(port.identifier, u),
                  ),
                ),
                _field(
                  context,
                  AppText.pick(context, zh: '外设', en: 'Peripherals'),
                  _SelectWithBaudCell(
                    group: 'peripherals',
                    port: port,
                    readOnly: readOnly,
                    onChanged: (u) => onUpdatePort(port.identifier, u),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IdentifierCell extends StatelessWidget {
  final int identifier;
  const _IdentifierCell({required this.identifier});

  @override
  Widget build(BuildContext context) {
    final isSoftSerial = identifier >= 30;
    return Row(
      children: [
        Expanded(
          child: Text(
            inavSerialPortName(identifier),
            style: const TextStyle(fontSize: AgcType.bodySmall, fontWeight: FontWeight.w700),
          ),
        ),
        if (isSoftSerial)
          Tooltip(
            // 官方是 `cf_icon_armed_active.svg` 16×16 + `data-i18n_title`
            // （`ports.html:46`，文案键 `softSerialWarning`）：图标 16px，
            // 提示文案沿用同一语义键。
            message: AppLocalizations.of(context)!.inavSoftSerialWarning,
            child: const Icon(Icons.warning_amber_rounded,
                size: 16, color: Colors.deepOrange),
          ),
      ],
    );
  }
}

class _ConfigCell extends StatelessWidget {
  final InavSerialPort port;
  final bool readOnly;
  final ValueChanged<InavSerialPort> onChanged;

  const _ConfigCell(
      {required this.port, required this.readOnly, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final mspEnabled = inavMaskHas(port.functionMask, 'MSP');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _checkbox(
          label: AppLocalizations.of(context)!.inavMsp,
          value: mspEnabled,
          onChanged: readOnly
              ? null
              : (v) {
                  final next = inavMaskSet(port.functionMask, 'MSP', v);
                  onChanged(port.copyWith(functionMask: next));
                },
        ),
        const SizedBox(height: 6),
        _baudDropdown(
          key: ValueKey('port-baud-msp-${port.identifier}'),
          context: context,
          // 官方 Data 列里 `select.msp_baudrate` 就在 MSP 复选下面、无可见标签
          // （`tabs/ports.html:48-50`），标签只留给无障碍语义。
          label: AppLocalizations.of(context)!.inavMspBaud,
          value: port.mspBaud,
          options: inavBaudsMsp,
          onChanged:
              readOnly ? null : (v) => onChanged(port.copyWith(mspBaud: v)),
        ),
      ],
    );
  }
}

class _RxCell extends StatelessWidget {
  final InavSerialPort port;
  final bool readOnly;
  final ValueChanged<InavSerialPort> onChanged;

  const _RxCell(
      {required this.port, required this.readOnly, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final enabled = inavMaskHas(port.functionMask, 'RX_SERIAL');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _checkbox(
          // 官方标签复用 portsFunction_RX_SERIAL（`serialPortHelper.js:229`）。
          label: AppText.pick(context, zh: '串行数字接收机', en: 'Serial RX'),
          value: enabled,
          onChanged: readOnly
              ? null
              : (v) {
                  // RX_SERIAL 是 isUnique：勾上后本行其它功能全清（ports.js:193-213）。
                  final next = v
                      ? inavMaskWithOnlyUnique(port.functionMask, 'RX_SERIAL')
                      : inavMaskSet(port.functionMask, 'RX_SERIAL', false);
                  onChanged(port.copyWith(functionMask: next));
                },
        ),
      ],
    );
  }
}

class _SelectWithBaudCell extends StatelessWidget {
  final String group; // telemetry/sensors/peripherals
  final InavSerialPort port;
  final bool readOnly;
  final ValueChanged<InavSerialPort> onChanged;

  const _SelectWithBaudCell({
    required this.group,
    required this.port,
    required this.readOnly,
    required this.onChanged,
  });

  List<int> _baudList() {
    switch (group) {
      case 'telemetry':
        return inavBaudsTelemetry;
      case 'sensors':
        return inavBaudsSensor;
      case 'peripherals':
        return inavBaudsPeripheral;
    }
    return const <int>[];
  }

  int _baudValue() {
    switch (group) {
      case 'telemetry':
        return port.telemetryBaud;
      case 'sensors':
        return port.sensorsBaud;
      case 'peripherals':
        return port.peripheralsBaud;
    }
    return 115200;
  }

  InavSerialPort _setBaud(int v) {
    switch (group) {
      case 'telemetry':
        return port.copyWith(telemetryBaud: v);
      case 'sensors':
        return port.copyWith(sensorsBaud: v);
      case 'peripherals':
        return port.copyWith(peripheralsBaud: v);
    }
    return port;
  }

  @override
  Widget build(BuildContext context) {
    final rules = inavRulesForGroup(group);
    final current = inavFirstFunctionInGroupFromMask(port.functionMask, group);
    final baud = _baudValue();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey('port-select-$group-${port.identifier}'),
          isExpanded: true,
          value: (current != null && rules.any((r) => r.name == current))
              ? current
              : '',
          dropdownColor: AppTheme.dropdownMenuBackground(context),
          // 官方这一格只有裸 `<select>`（`ports.html:55-58` 的
          // `functionsCell-sensors/peripherals/telemetry`），列头已经有语义。
          decoration: _portSelectDecoration(),
          style:
              const TextStyle(fontSize: AgcType.bodySmall, color: InavWebColors.textPrimary),
          items: [
            DropdownMenuItem(
                value: '',
                // 官方 `portsTelemetryDisabled` = 关闭 / Disabled
                child: Text(AppText.pick(context, zh: '关闭', en: 'Disabled'))),
            for (final r in rules)
              DropdownMenuItem(
                  value: r.name, child: Text(inavSerialFunctionLabel(r.name))),
          ],
          onChanged: readOnly
              ? null
              : (v) {
                  final nextName = (v ?? '').trim();
                  // clear all functions in this group
                  var nextMask = port.functionMask;
                  for (final r in rules) {
                    nextMask = inavMaskSet(nextMask, r.name, false);
                  }
                  if (nextName.isNotEmpty) {
                    // 官方 `ports.js:193-213`：isUnique 的功能选中后，连**其它列**
                    // 的复选/下拉一起清掉（只保留当前功能）。
                    nextMask = inavSerialFunctionIsUnique(nextName)
                        ? inavMaskWithOnlyUnique(nextMask, nextName)
                        : inavMaskSet(nextMask, nextName, true);

                    final rule = inavRuleByName(nextName);
                    final defaultBaud = inavDefaultBaudForGroup(
                        group: group, selectedRule: rule);
                    final updated =
                        _setBaud(defaultBaud).copyWith(functionMask: nextMask);
                    onChanged(updated);
                    return;
                  }
                  onChanged(port.copyWith(functionMask: nextMask));
                },
        ),
        const SizedBox(height: 6),
        _baudDropdown(
          key: ValueKey('port-baud-$group-${port.identifier}'),
          context: context,
          label: group == 'telemetry'
              ? AppLocalizations.of(context)!.inavTelemetryBaud
              : AppLocalizations.of(context)!.inavBaud,
          value: baud,
          options: _baudList(),
          onChanged: readOnly
              ? null
              : (v) {
                  onChanged(_setBaud(v));
                },
        ),
      ],
    );
  }
}

Widget _checkbox(
    {required String label,
    required bool value,
    required ValueChanged<bool>? onChanged}) {
  return InkWell(
    onTap: onChanged == null ? null : () => onChanged(!value),
    child: Row(
      children: [
        Checkbox(
            value: value,
            onChanged: onChanged == null ? null : (v) => onChanged(v ?? false)),
        Expanded(child: Text(label, style: const TextStyle(fontSize: AgcType.bodySmall))),
      ],
    ),
  );
}

Widget _baudDropdown({
  Key? key,
  required BuildContext context,
  required String label,
  required int value,
  required List<int> options,
  required ValueChanged<int>? onChanged,
}) {
  return Semantics(
    label: label,
    child: DropdownButtonFormField<int>(
      key: key,
      isExpanded: true,
      value: options.contains(value)
          ? value
          : (options.isNotEmpty ? options.first : value),
      dropdownColor: AppTheme.dropdownMenuBackground(context),
      // 官方四个波特率 `<select>` 同样没有可见 label（`ports.html:48-60`），
      // 语义靠列头与位置；这里不再浮动 label。
      decoration: _portSelectDecoration(),
      style: const TextStyle(fontSize: AgcType.bodySmall, color: InavWebColors.textPrimary),
      items: [
        for (final b in options)
          DropdownMenuItem(
            value: b,
            // 官方波特率列表里 AUTO 是字面量（`serialPortHelper.js:200-212`），
            // 中文界面下也显示 "AUTO"。
            child: Text(b == 0 ? 'AUTO' : b.toString()),
          ),
      ],
      onChanged: onChanged == null ? null : (v) => onChanged(v ?? value),
    ),
  );
}
