import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/inav/receiver_provider.dart';
import '../../../providers/inav_capabilities_provider.dart';
import '../widgets/inav_numeric_cell.dart';
import '../widgets/inav_settings_table.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../config/app_theme.dart';
import '../../../utils/app_text.dart';
import 'receiver_msp_page.dart';
import '../../../theme/agc_tokens.dart';

/// 接收机页 —— 严格对齐官方 `tabs/receiver.html`（156 行）。
///
/// 官方版面是两栏：
/// - 左栏 `.bars`（`width: calc(50% - 20px)`）：顶部三个小控件（RSSI 通道 /
///   RSSI 源 / 通道映射文本框），下面是通道条列表（每行 22px，条高 15px）。
/// - 右栏 `fc_column half`：接收机配置、FrSky 选项、RC 平滑，以及一个无标题
///   区块（左侧油门曲线 200×117、右侧 mid/expo 与 deadband 两张表）。
class InavReceiverPage extends StatefulWidget {
  const InavReceiverPage({super.key});

  @override
  State<InavReceiverPage> createState() => _InavReceiverPageState();
}

class _InavReceiverPageState extends State<InavReceiverPage> {
  /// 在 `initState` 里抓住 provider 引用。
  ///
  /// `dispose()` 里**不能**再 `context.read` —— 此时 element 已经停用，
  /// Provider 会抛「Looking up a deactivated widget's ancestor is unsafe」。
  ///
  /// 注意别写成 `late final _p = context.read()`：`late` 是**懒**求值，如果页面
  /// 还没 build 就被销毁（快速连点、IndexedStack 里刚建就被换掉），初始化会推迟到
  /// `dispose()` 里的第一次访问，照样在停用的 element 上找祖先——2026-11-19 的
  /// crash.log 里就有两条这个异常。
  late final InavReceiverProvider _provider;

  @override
  void initState() {
    super.initState();
    _provider = context.read<InavReceiverProvider>();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _provider.load();
      if (!mounted) return; // 页面已切走就别再起轮询（否则定时器永久泄漏）
      _provider.startPolling();
    });
  }

  @override
  void dispose() {
    _provider.stopPolling();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 保留 watch：能力变化（固件升级/重连）时要重建本页。
    context.watch<InavCapabilitiesProvider>().stateOf('receiver');

    final l10n = AppLocalizations.of(context)!;
    return Consumer<InavReceiverProvider>(builder: (context, p, _) {
      final canSave = !p.isLoading;
      return InavWebPage(
        title: l10n.inavTabReceiver,
        actions: [
          InavWebOutlinedButton(
            label: l10n.inavRefresh,
            icon: Icons.refresh,
            onPressed: p.isLoading ? null : () => p.load(),
          ),
        ],
        bottomBar: InavWebSaveBar(
          enabled: canSave,
          busy: p.isLoading,
          onSave: () => p.saveRcMap(),
          // 官方 `receiver.html` 也是 `configurationButtonSave`（保存并重启）。
          label: l10n.inavSaveAndReboot,
          leading: [
            // 固件 rx.h:64-67：NONE=0 / SERIAL=1 / MSP=2 / SIM=3。
            // 官方 receiver.js:325-332 仅在 receiver_type == MSP 时显示摇杆按钮。
            if (p.rxConfig?.receiverType == 2)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: InavWebOutlinedButton(
                  label: l10n.inavVirtualJoystick,
                  icon: Icons.sports_esports,
                  onPressed: () => InavSticksPage.show(context),
                ),
              ),
          ],
        ),
        bottomBarInScroll: true,
        intro: l10n.inavReceiverHint,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 官方 tabs/receiver.html:5-9 的 `div.note` → `receiverHelp`
            // （含红字「重要：飞行前阅读失控保护章节并配置好失控保护」）。
            const _ReceiverHelpNote(),
            const SizedBox(height: 8),
            if (p.error != null) ...[
                const SizedBox(height: 8),
                InavWebInfoBlock(text: '${l10n.inavError}：${p.error}'),
              ],
              const SizedBox(height: 8),
              if (p.isLoading && p.rxConfig == null)
                const Center(
                    child: Padding(
                        padding: EdgeInsets.all(10),
                        child: CircularProgressIndicator(strokeWidth: 2))),
              if (!(p.isLoading && p.rxConfig == null))
                LayoutBuilder(
                  builder: (context, c) {
                    final wide = c.maxWidth >= InavWebBreakpoints.twoColumn;
                    final bars = _BarsColumn(provider: p);
                    final right = _ConfigColumn(provider: p);
                    if (!wide) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          bars,
                          const SizedBox(height: 10),
                          right,
                        ],
                      );
                    }
                    // 官方：左栏 calc(50% - 20px)、右栏 45%，中间留 10px
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 52, child: bars),
                        const SizedBox(width: 16),
                        Expanded(flex: 48, child: right),
                      ],
                    );
                  },
                ),
            ],
          ),
        ),
      );
    });
  }
}

/// 官方左栏：顶部 RSSI/rcmap 三控件 + 通道条列表。
class _BarsColumn extends StatelessWidget {
  final InavReceiverProvider provider;
  const _BarsColumn({required this.provider});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 官方三个控件是 inline-block 各占约 1/3，窄屏自动换行
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            SizedBox(
              width: 150,
              child: _RssiChannelField(provider: provider),
            ),
            SizedBox(
              width: 150,
              child: _RssiSourceField(provider: provider),
            ),
            SizedBox(
              width: 190,
              child: _RcMapField(provider: provider),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _RcBars(channels: provider.rc.channels),
      ],
    );
  }
}

class _RssiChannelField extends StatelessWidget {
  final InavReceiverProvider provider;
  const _RssiChannelField({required this.provider});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final misc = provider.misc;
    if (misc == null) return const SizedBox.shrink();
    // 官方 receiver.js:210-214：Disabled + CH5..CH(active_channels)
    // 官方 `receiver.js:212`：`for (i=5; i<FC.RC.active_channels+1; i++)`，
    // 不设 16 上限（固件 RX_MAX_CHANNELS = 34）。下限仍是 5。
    final chCount = provider.rc.channels.length < 5
        ? 5
        : provider.rc.channels.length;
    final options = <int, String>{0: l10n.inavDisabled};
    for (var i = 5; i <= chCount; i++) {
      options[i] = 'CH$i';
    }
    final current = options.containsKey(misc.rssiChannel)
        ? misc.rssiChannel
        : 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldCaption(l10n.inavRcRssiChannel),
        DropdownButtonFormField<int>(
          value: current,
          isDense: true,
          dropdownColor: AppTheme.dropdownMenuBackground(context),
          items: options.entries
              .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
              .toList(),
          onChanged: (v) => provider.updateMiscRssiChannel(v ?? 0),
          decoration: InavWebInputDecorations.flat(),
        ),
      ],
    );
  }
}

class _RssiSourceField extends StatelessWidget {
  final InavReceiverProvider provider;
  const _RssiSourceField({required this.provider});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final lookup = provider.rssiSourceLookup;
    if (lookup == null || lookup.isEmpty) return const SizedBox.shrink();
    final idx = (provider.rssiSource ?? 0).clamp(0, lookup.length - 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldCaption(l10n.inavRcRssiSource),
        DropdownButtonFormField<String>(
          value: lookup[idx],
          isDense: true,
          dropdownColor: AppTheme.dropdownMenuBackground(context),
          items: lookup
              .map((v) => DropdownMenuItem(value: v, child: Text(v)))
              .toList(),
          onChanged: (v) {
            final i = lookup.indexOf(v ?? '');
            if (i >= 0) provider.updateRssiSource(i);
          },
          decoration: InavWebInputDecorations.flat(),
        ),
      ],
    );
  }
}

/// 官方 `input[name=rcmap]` + `select[name=rcmap_helper]`。
///
/// 校验规则取自 `js/fc.js:899-918 isRcMapValid`：必须正好 4 个字符、
/// 只能用 A/E/R/T、不得重复；非法时文本变红，失焦回滚到上一个合法值。
class _RcMapField extends StatefulWidget {
  final InavReceiverProvider provider;
  const _RcMapField({required this.provider});

  @override
  State<_RcMapField> createState() => _RcMapFieldState();
}

class _RcMapFieldState extends State<_RcMapField> {
  static const _letters = ['A', 'E', 'R', 'T'];

  /// 官方 `select[name=rcmap_helper]` 的三项（`receiver.html:30-32`）：
  /// 前两项 value 都是 `AETR`（默认映射就是 AETR），第三项是 `TAER`。
  static const _rcMapHelperValues = ['AETR', 'AETR', 'TAER'];

  final TextEditingController _ctrl = TextEditingController();
  String _lastValid = 'AETR';
  bool _invalid = false;

  @override
  void initState() {
    super.initState();
    _syncFromProvider();
  }

  @override
  void didUpdateWidget(covariant _RcMapField old) {
    super.didUpdateWidget(old);
    // 外部（重新读取 / 预设）改动时同步；用户正在输入时不打断
    final ext = _stringFromMap(widget.provider.rcMap?.map);
    if (ext != null && ext != _ctrl.text && !_invalid) {
      _ctrl.text = ext;
      _lastValid = ext;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  /// 官方 receiver.js:169-179：strBuffer[FC.RC_MAP[i]] = letter[i]，
  /// 即 map 的每一项是"第 i 个轴对应哪个通道"，字符串按通道顺序拼字母。
  String? _stringFromMap(List<int>? map) {
    if (map == null || map.length < 4) return null;
    final buf = List<String?>.filled(map.length, null);
    for (var i = 0; i < 4 && i < map.length; i++) {
      final ch = map[i];
      if (ch >= 0 && ch < buf.length) buf[ch] = _letters[i];
    }
    return buf.map((e) => e ?? '?').join();
  }

  void _syncFromProvider() {
    final ext = _stringFromMap(widget.provider.rcMap?.map);
    if (ext != null) {
      _ctrl.text = ext;
      _lastValid = ext;
    }
  }

  static bool _isValid(String v) {
    if (v.length != 4) return false;
    final seen = <String>{};
    for (final ch in v.split('')) {
      if (!_letters.contains(ch)) return false;
      if (!seen.add(ch)) return false;
    }
    return true;
  }

  /// 字符串 → RC_MAP：`strBuffer.indexOf(letter[i])`（官方 receiver.js:275-277）。
  List<int> _mapFromString(String v) {
    return [for (var i = 0; i < 4; i++) v.indexOf(_letters[i])];
  }

  void _onChanged(String v) {
    // 官方：长度上限 8，输入时非法标红，实时写回 FC
    var text = v.toUpperCase();
    if (text.length > 8) text = text.substring(0, 8);
    final valid = _isValid(text);
    setState(() => _invalid = !valid);
    if (text != v) {
      _ctrl.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
    if (valid) {
      _lastValid = text;
      widget.provider.updateRcMap(_mapFromString(text));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldCaption(l10n.inavChannelMap),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 32,
                child: TextField(
                  controller: _ctrl,
                  style: TextStyle(
                    fontSize: AgcType.bodySmall,
                    letterSpacing: 1.5,
                    color: _invalid
                        ? const Color(0xFFCC0000)
                        : InavWebColors.textPrimary,
                  ),
                  // 官方 `receiver.js:184-201` 不限制输入字符：允许用户敲错、
                  // 立刻标红、失焦回滚。之前用 `FilteringTextInputFormatter`
                  // 直接把非法字符吃掉，用户看不到任何反馈。
                  inputFormatters: [LengthLimitingTextInputFormatter(8)],
                  decoration: InavWebInputDecorations.flat(
                      hint: 'AETR', error: _invalid),
                  onChanged: _onChanged,
                  onTapOutside: (_) {
                    // 官方 focusout：非法则回滚
                    if (!_isValid(_ctrl.text)) {
                      setState(() {
                        _invalid = false;
                        _ctrl.text = _lastValid;
                      });
                    }
                  },
                  onSubmitted: (_) {
                    if (!_isValid(_ctrl.text)) {
                      setState(() {
                        _invalid = false;
                        _ctrl.text = _lastValid;
                      });
                    }
                  },
                ),
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              width: 132,
              height: 32,
              child: DropdownButtonFormField<int>(
                // 官方初值 `val(0)` 是越界写法，等于「不选中任何一项」
                // （`tabs/receiver.js:194`）。注意前两项的 value **都是 AETR**
                // （`receiver.html:30-32`），所以这里必须用下标而不是字符串
                // 作为 key，否则 Dropdown 会因为重复 value 断言失败。
                value: null,
                isDense: true,
                // 必须开 isExpanded：`JR / Spektrum / Graupner` 这类长文案
                // 会让 Dropdown 按「最长选项固有宽度」排版，132 宽的框里
                // 直接横向溢出（R34 在 mixer 预设下拉上踩过同一个坑）。
                isExpanded: true,
                hint: const Text('—', style: TextStyle(fontSize: 11)),
                dropdownColor: AppTheme.dropdownMenuBackground(context),
                items: const [
                  DropdownMenuItem(
                      value: 0,
                      child: Text('Default', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(
                      value: 1,
                      child: Text('Futaba / Hitec',
                          overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(
                      value: 2,
                      child: Text('JR / Spektrum / Graupner',
                          overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  final text = _rcMapHelperValues[v];
                  setState(() {
                    _invalid = false;
                    _ctrl.text = text;
                    _lastValid = text;
                  });
                  widget.provider.updateRcMap(_mapFromString(text));
                },
                decoration: InavWebInputDecorations.flat(),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _FieldCaption extends StatelessWidget {
  final String text;
  const _FieldCaption(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          color: InavWebColors.textSecondary,
        ),
      ),
    );
  }
}

/// 官方通道条：每行 22px，名称右对齐 62px，条高 15px，颜色按通道序号（16 色）。
class _RcBars extends StatelessWidget {
  final List<int> channels;
  const _RcBars({required this.channels});

  /// 官方 `src/css/tabs/receiver.css` 的 16 个通道配色。
  static const _barColors = <Color>[
    Color(0xFFF1453D),
    Color(0xFF673FB4),
    Color(0xFF2B98F0),
    Color(0xFF1FBCD2),
    Color(0xFF159588),
    Color(0xFF50AE55),
    Color(0xFFCDDA49),
    Color(0xFFFDC02F),
    Color(0xFFFC5830),
    Color(0xFF785549),
    Color(0xFF9E9E9E),
    Color(0xFF617D8A),
    Color(0xFFCF267D),
    Color(0xFF7A1464),
    Color(0xFF3A7A14),
    Color(0xFF14407A),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (channels.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Text(l10n.inavRcNoData,
            style: const TextStyle(color: InavWebColors.textSecondary)),
      );
    }
    // 官方 4 个轴用滚动/俯仰/偏航/油门，其余用 CHn
    final axisNames = [
      l10n.inavAxisRoll,
      l10n.inavAxisPitch,
      l10n.inavAxisYaw,
      l10n.inavAxisThrottle,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < channels.length; i++)
          _BarRow(
            name: i < axisNames.length ? axisNames[i] : 'CH${i + 1}',
            value: channels[i],
            color: _barColors[i % _barColors.length],
          ),
      ],
    );
  }
}

class _BarRow extends StatelessWidget {
  final String name;
  final int value;
  final Color color;
  const _BarRow({required this.name, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    // 官方 receiver.js:140-143：刻度 800~2200
    final pct = ((value - 800) / (2200 - 800)).clamp(0.0, 1.0);
    return SizedBox(
      height: 22,
      child: Row(
        children: [
          SizedBox(
            width: 62,
            child: Text(
              name,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: InavWebColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: LayoutBuilder(builder: (context, c) {
              final w = c.maxWidth;
              return Container(
                height: 15,
                decoration: BoxDecoration(
                  color: const Color(0xFFF4F4F4),
                  border: Border.all(color: const Color(0xFFC0C0C0)),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: w * pct,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    // 数值居中：填充过半用白字，否则深灰（官方同样是条内居中）
                    Center(
                      child: Text(
                        '$value',
                        style: TextStyle(
                          fontSize: AgcType.micro,
                          fontWeight: FontWeight.w600,
                          color: pct > 0.5
                              ? Colors.white
                              : const Color(0xFF474747),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

/// 官方右栏：`fc_column half` 内四个区块。
class _ConfigColumn extends StatelessWidget {
  final InavReceiverProvider provider;
  const _ConfigColumn({required this.provider});

  @override
  Widget build(BuildContext context) {
    // 官方 receiver.js:86-100：只有接收机类型为 SERIAL 才显示串口接收机那一组，
    // 且显隐判定用的是**选项文本**（见 `isSerialReceiver` 注释）。
    final showSerial = provider.isSerialReceiver;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InavWebSection(
          // 官方 `receiver.html:40` 的标题 key 是 `configurationReceiver`
          // （「接收机」/「Receiver Mode」），不是「配置」。
          title: AppText.tr('接收机', 'Receiver Mode'),
          child: _ReceiverConfigBlock(provider: provider, showSerial: showSerial),
        ),
        if (provider.isFrSkyProtocol && showSerial) ...[
          const SizedBox(height: 10),
          _FrSkySection(provider: provider),
        ],
        const SizedBox(height: 10),
        _RcSmoothingSection(provider: provider),
        const SizedBox(height: 10),
        _ThrottleAndDeadbandSection(provider: provider),
      ],
    );
  }
}

class _ReceiverConfigBlock extends StatelessWidget {
  final InavReceiverProvider provider;
  final bool showSerial;
  const _ReceiverConfigBlock({required this.provider, required this.showSerial});

  /// 仅在老固件不提供 `receiver_type` 的 setting lookup 时兜底。
  ///
  /// 固件枚举是 `RX_TYPE_NONE / SERIAL / MSP / SIM`（`rx/rx.h:62-67`），
  /// 之前的 `PWM/PPM/SBUS/iBUS/...` 是凭空写的 —— 会把 SERIAL 显示成 PPM、
  /// SIM 显示成 iBUS，和同页「摇杆」按钮（按 `receiverType == 2` 判定）自相矛盾。
  static const _receiverTypeNames = [
    'NONE',
    'SERIAL',
    'MSP',
    'SIM (SITL)',
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rx = provider.rxConfig;
    if (rx == null) {
      return Text(l10n.inavRcConfigNotRead,
          style: const TextStyle(
              color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall));
    }
    final typeLookup = provider.receiverTypeLookup;
    final serialOptions = provider.serialRxProviderOptionsSorted;

    Widget typeWidget;
    if (typeLookup != null && typeLookup.isNotEmpty) {
      final idx = (provider.receiverTypeIndex ?? rx.receiverType)
          .clamp(0, typeLookup.length - 1);
      typeWidget = _LabeledField(
        label: l10n.inavRcReceiverType,
        child: DropdownButtonFormField<String>(
          value: typeLookup[idx],
          isDense: true,
          dropdownColor: AppTheme.dropdownMenuBackground(context),
          items: typeLookup
              .map((v) => DropdownMenuItem(value: v, child: Text(v)))
              .toList(),
          onChanged: (v) {
            final i = typeLookup.indexOf(v ?? '');
            if (i >= 0) provider.updateReceiverType(i);
          },
          decoration: InavWebInputDecorations.flat(),
        ),
      );
    } else {
      final typeName = rx.receiverType < _receiverTypeNames.length
          ? _receiverTypeNames[rx.receiverType]
          : '${rx.receiverType}';
      typeWidget = _LabeledField(
        label: l10n.inavRcReceiverType,
        child: Text(typeName, style: const TextStyle(fontSize: AgcType.bodySmall)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        typeWidget,
        if (showSerial) ...[
          const SizedBox(height: 8),
          // 官方 receiver.html:50 `class="info-box ok-box"` —— 两个 class 同时挂，
          // `main.css` 里 `.ok-box` 定义在后，实际生效的是**绿底白字**。
          InavWebColorBox(
            text: l10n.inavRcSerialRxHelp,
            kind: InavWebBoxKind.ok,
          ),
          const SizedBox(height: 8),
          _LabeledField(
            label: l10n.inavRcSerialRx,
            child: serialOptions.isNotEmpty
                ? DropdownButtonFormField<int>(
                    // 官方把 `<option>` 按文本排序后原样 append 回去
                    // （`tabs/receiver.js:63-73`），所以这里显示排序后的顺序，
                    // 但 value 用的是 lookupValues 的原始下标。
                    value: serialOptions
                            .any((e) =>
                                e.index ==
                                (provider.serialRxProviderIndex ??
                                    rx.serialRxProvider))
                        ? (provider.serialRxProviderIndex ??
                            rx.serialRxProvider)
                        : serialOptions.first.index,
                    isDense: true,
                    dropdownColor: AppTheme.dropdownMenuBackground(context),
                    items: serialOptions
                        .map((e) => DropdownMenuItem<int>(
                            value: e.index, child: Text(e.label)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) provider.updateSerialRxProvider(v);
                    },
                    decoration: InavWebInputDecorations.flat(),
                  )
                : Text('${rx.serialRxProvider}',
                    style: const TextStyle(fontSize: AgcType.bodySmall)),
          ),
          const SizedBox(height: 8),
          _LookupDropdown(
            label: l10n.inavRcSerialRxInverted,
            lookup: provider.serialRxInvertedLookup,
            index: provider.serialRxInverted,
            onChanged: provider.updateSerialRxInverted,
          ),
          const SizedBox(height: 8),
          _LookupDropdown(
            label: l10n.inavRcSerialRxHalfduplex,
            lookup: provider.serialRxHalfduplexLookup,
            index: provider.serialRxHalfduplex,
            onChanged: provider.updateSerialRxHalfduplex,
          ),
        ],
      ],
    );
  }
}

class _LookupDropdown extends StatelessWidget {
  final String label;
  final List<String>? lookup;
  final int? index;
  final ValueChanged<int> onChanged;
  const _LookupDropdown({
    required this.label,
    required this.lookup,
    required this.index,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l = lookup;
    if (l == null || l.isEmpty) return const SizedBox.shrink();
    final i = (index ?? 0).clamp(0, l.length - 1);
    return _LabeledField(
      label: label,
      child: DropdownButtonFormField<String>(
        value: l[i],
        isDense: true,
        dropdownColor: AppTheme.dropdownMenuBackground(context),
        items: l.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
        onChanged: (v) {
          final k = l.indexOf(v ?? '');
          if (k >= 0) onChanged(k);
        },
        decoration: InavWebInputDecorations.flat(),
      ),
    );
  }
}

/// 官方 `.select` 结构：控件在上、label 文本紧跟其下（不是浮动 label）。
class _LabeledField extends StatelessWidget {
  final String label;
  final Widget child;
  const _LabeledField({required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        child,
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: InavWebColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

/// 官方 `tabs/receiver.html:5-9` 的 `div.note`（`receiverHelp`），其中
/// `message-negative` 类在官方 CSS 里是红色（`src/css/main.css`）。
class _ReceiverHelpNote extends StatelessWidget {
  const _ReceiverHelpNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7CD),
        border: Border.all(color: const Color(0xFFFFE55F)),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text.rich(
        TextSpan(
          style: const TextStyle(
              fontSize: 11, height: 1.36, color: Color(0xFF303030)),
          children: [
            TextSpan(
              text: AppText.tr(
                '请阅读文档的接收机部分。 按需配置好串口、接收机模式（serial/ppm/pwm），接收机协议，对频好接收机，设置好通道映射，配置通道的最小最大值范围让它们可以覆盖1000到2000。设置中位值（默认1500），微调通道到1500，配置摇杆死区，确认当遥控器关闭或超出范围时接收机的行为（失控保护）。 ',
                'Please read receiver chapter of the documentation.  Configure serial port (if required), receiver mode (serial/ppm/pwm), provider (for serial receivers), bind receiver, set channel map, configure channel endpoints/range on TX so that all channels go from ~1000 to ~2000.  Set midpoint (default 1500), trim channels to 1500, configure stick deadband, verify behaviour when TX is off or out of range. Make sure that the channel values all increase when you push the sticks up and to the right. If not, reverse the channel in the TX. Do not apply any other mixing in the TX. ',
              ),
            ),
            TextSpan(
              text: AppText.tr('重要：', 'IMPORTANT:'),
              style: const TextStyle(
                  color: Color(0xFFCC0000), fontWeight: FontWeight.w700),
            ),
            TextSpan(
              text: AppText.tr(
                ' 飞行前阅读文档的失控保护章节并且配置好失控保护。',
                ' Before flying read failsafe chapter of documentation and configure failsafe.',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FrSkySection extends StatelessWidget {
  final InavReceiverProvider provider;
  const _FrSkySection({required this.provider});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final hasPitchRoll = provider.frskyPitchRoll != null;
    final fuelLookup = provider.smartportFuelUnitLookup;
    final hasFuel = fuelLookup != null && fuelLookup.isNotEmpty;
    if (!hasPitchRoll && !hasFuel) return const SizedBox.shrink();

    return InavWebSection(
      title: l10n.inavRcFrSkyOptions,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasPitchRoll)
            InkWell(
              onTap: provider.isLoading
                  ? null
                  : () => provider
                      .updateFrskyPitchRoll(!(provider.frskyPitchRoll ?? false)),
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: Checkbox(
                      value: provider.frskyPitchRoll ?? false,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      onChanged: provider.isLoading
                          ? null
                          : (v) => provider.updateFrskyPitchRoll(v ?? false),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(l10n.inavRcFrskyPitchRoll,
                        style: const TextStyle(
                            fontSize: AgcType.bodySmall, color: InavWebColors.textPrimary)),
                  ),
                ],
              ),
            ),
          if (hasFuel) ...[
            if (hasPitchRoll) const SizedBox(height: 8),
            _LabeledField(
              label: l10n.inavRcSmartportFuelUnit,
              child: DropdownButtonFormField<String>(
                value: fuelLookup[
                    (provider.smartportFuelUnit ?? 0).clamp(0, fuelLookup.length - 1)],
                isDense: true,
                dropdownColor: AppTheme.dropdownMenuBackground(context),
                items: fuelLookup
                    .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                    .toList(),
                onChanged: (v) {
                  final i = fuelLookup.indexOf(v ?? '');
                  if (i >= 0) provider.updateSmartportFuelUnit(i);
                },
                decoration: InavWebInputDecorations.flat(),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 官方独立区块 `rcSmoothing`（receiver.html:106-118）。
///
/// 区块标题是 `rcSmoothing`（「RC 平滑」），行标签是
/// `rc_filter_smoothing_factor`（「自动平滑系数」）—— 两者不是同一条文案，
/// 原来这里把区块标题复用成了行标签。
///
/// 该行在官方 HTML 上带 `data-presentation="range"`（`receiver.html:96`），
/// 由 `sliderize()`（`js/gui.js:371-460`）在数字框右侧插一根 `min..max`
/// 线性滑杆（本行没有 `data-normal-max`，所以是线性映射）。
class _RcSmoothingSection extends StatelessWidget {
  final InavReceiverProvider provider;
  const _RcSmoothingSection({required this.provider});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final v = provider.rcFilterSmoothingFactor;
    if (v == null) return const SizedBox.shrink();
    return InavWebSection(
      title: l10n.inavRcSmoothing,
      child: _LabeledField(
        label: l10n.inavRcSmoothingFactor,
        child: InavSettingRangeField(
          settingName: 'rc_filter_smoothing_factor',
          value: v,
          spec: InavRangeSpec(
            min: provider.rcFilterSmoothingMin,
            max: provider.rcFilterSmoothingMax,
          ),
          enabled: !provider.isLoading,
          onChanged: provider.updateRcFilterSmoothingFactor,
          inputWidth: 75,
          unitLabel: '%',
        ),
      ),
    );
  }
}

/// 官方无标题区块：左油门曲线 canvas 200×117，右两张表（mid/expo、deadband/yaw）。
class _ThrottleAndDeadbandSection extends StatelessWidget {
  final InavReceiverProvider provider;
  const _ThrottleAndDeadbandSection({required this.provider});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final r = provider.rateProfile;
    final d = provider.rcDeadband;
    if (r == null && d == null) return const SizedBox.shrink();

    final curve = r == null
        ? const SizedBox.shrink()
        : SizedBox(
            width: 200,
            height: 117,
            child: CustomPaint(
              painter: InavThrottleCurvePainter(
                mid: r.throttleMidPercent / 100.0,
                expo: r.throttleExpoPercent / 100.0,
              ),
              size: const Size(200, 117),
            ),
          );

    final tables = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (r != null)
          _MiniTable(
            headers: [l10n.inavRcThrottleMid, l10n.inavRcThrottleExpo],
            cells: [
              // 官方 `input name=mid step=0.01 min=0 max=1`（receiver.html:128-129）
              InavNumericCell(
                key: const ValueKey('thr_mid'),
                value: r.throttleMidPercent / 100.0,
                min: 0,
                max: 1,
                decimals: 2,
                width: double.infinity,
                onChanged: (v) => provider.updateRateProfileThrottle(
                    (v * 100).round().clamp(0, 100), r.throttleExpoPercent),
              ),
              InavNumericCell(
                key: const ValueKey('thr_expo'),
                value: r.throttleExpoPercent / 100.0,
                min: 0,
                max: 1,
                decimals: 2,
                width: double.infinity,
                onChanged: (v) => provider.updateRateProfileThrottle(
                    r.throttleMidPercent, (v * 100).round().clamp(0, 100)),
              ),
            ],
          ),
        if (r != null && d != null) const SizedBox(height: 8),
        if (d != null)
          _MiniTable(
            headers: [l10n.inavRcDeadbandLabel, l10n.inavRcYawDeadband],
            cells: [
              // 官方 `input name=deadband step=1 min=0 max=32`、
              // `input name=yaw_deadband step=1 min=0 max=100`（receiver.html:142-153）
              InavNumericCell(
                key: const ValueKey('deadband'),
                value: d.deadband.toDouble(),
                min: 0,
                max: 32,
                width: double.infinity,
                onChanged: (v) => provider.updateRcDeadband(
                    d.copyWith(deadband: v.round().clamp(0, 32))),
              ),
              InavNumericCell(
                key: const ValueKey('yaw_deadband'),
                value: d.yawDeadband.toDouble(),
                min: 0,
                max: 100,
                width: double.infinity,
                onChanged: (v) => provider.updateRcDeadband(
                    d.copyWith(yawDeadband: v.round().clamp(0, 100))),
              ),
            ],
          ),
      ],
    );

    return InavWebSection(
      title: l10n.inavRcThrottle,
      child: LayoutBuilder(builder: (context, c) {
        // 官方：曲线 width calc(55% - 10px)、表格 45%，合计一行
        if (c.maxWidth >= 420) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              curve,
              const SizedBox(width: 12),
              Expanded(child: tables),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: curve),
            const SizedBox(height: 10),
            tables,
          ],
        );
      }),
    );
  }
}

/// 官方 `.tunings table`：表头 `#828885` 白字、单元格 `#DEDEDE`。
class _MiniTable extends StatelessWidget {
  final List<String> headers;
  final List<Widget> cells;
  const _MiniTable({required this.headers, required this.cells});

  @override
  Widget build(BuildContext context) {
    return Table(
      border: TableBorder.all(color: const Color(0xFFC0C0C0), width: 1),
      columnWidths: const {0: FlexColumnWidth(), 1: FlexColumnWidth()},
      children: [
        TableRow(
          decoration: const BoxDecoration(color: Color(0xFF828885)),
          children: [
            for (final h in headers)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                child: Text(
                  h,
                  style: const TextStyle(fontSize: 11, color: Colors.white),
                ),
              ),
          ],
        ),
        TableRow(
          decoration: const BoxDecoration(color: Color(0xFFDEDEDE)),
          children: [
            for (final cell in cells)
              Padding(
                padding: const EdgeInsets.all(3),
                child: cell,
              ),
          ],
        ),
      ],
    );
  }
}

/// 官方油门曲线（`tabs/receiver.js:241-258`）的五个控制点。
///
/// 坐标是 **canvas 坐标**（原点左上、y 向下），基准画布 200×117。
/// 抽成纯函数是为了能被单测覆盖 —— 这条曲线曾经因为多做了一次
/// `size.height - y` 而整体垂直翻转，`mid = 0.5` 时恰好对称看不出来，
/// 只有 `mid ≠ 0.5` 才暴露。
///
/// 官方原式（`rateHeight = 117`）：
/// ```js
/// midx  = 200 * mid
/// midxl = midx * 0.5
/// midxr = ((200 - midx) * 0.5) + midx
/// midy  = rateHeight - (midx * (rateHeight / 200))
/// midyl = rateHeight - ((rateHeight - midy) * 0.5 * (expo + 1))
/// midyr = (midy / 2) * (expo + 1)
/// moveTo(0, rateHeight); quadraticCurveTo(midxl, midyl, midx, midy)
/// moveTo(midx, midy);    quadraticCurveTo(midxr, midyr, 200, 0)
/// ```
({Offset start, Offset c1, Offset mid, Offset c2, Offset end})
    inavThrottleCurvePoints({
  required double mid,
  required double expo,
  double w = 200,
  double h = 117,
}) {
  final midx = w * mid;
  final midxl = midx * 0.5;
  final midxr = ((w - midx) * 0.5) + midx;
  final midy = h - (midx * (h / w));
  final midyl = h - ((h - midy) * 0.5 * (expo + 1));
  final midyr = (midy / 2) * (expo + 1);
  return (
    start: Offset(0, h),
    c1: Offset(midxl, midyl),
    mid: Offset(midx, midy),
    c2: Offset(midxr, midyr),
    end: Offset(w, 0),
  );
}

class InavThrottleCurvePainter extends CustomPainter {
  final double mid;
  final double expo;

  InavThrottleCurvePainter({required this.mid, required this.expo});

  @override
  void paint(Canvas canvas, Size size) {
    final p = inavThrottleCurvePoints(mid: mid, expo: expo);
    final sx = size.width / 200.0;
    final sy = size.height / 117.0;

    final path = Path()
      ..moveTo(p.start.dx * sx, p.start.dy * sy)
      ..quadraticBezierTo(
          p.c1.dx * sx, p.c1.dy * sy, p.mid.dx * sx, p.mid.dy * sy)
      ..moveTo(p.mid.dx * sx, p.mid.dy * sy)
      ..quadraticBezierTo(p.c2.dx * sx, p.c2.dy * sy, p.end.dx * sx, p.end.dy * sy);

    final paint = Paint()
      ..color = const Color(0xFF37A8DB) // 官方 strokeStyle '#37a8db'
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant InavThrottleCurvePainter old) =>
      old.mid != mid || old.expo != expo;
}
