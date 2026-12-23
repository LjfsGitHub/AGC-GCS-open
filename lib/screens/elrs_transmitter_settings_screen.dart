import 'dart:async';
import 'dart:developer' as developer;

import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kDebugMode;

import 'package:flutter/material.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:provider/provider.dart';

import '../elrs/elrs_module_param_entry.dart';
import '../elrs/rc_input_mode.dart';
import '../providers/crsf_usb_provider.dart';
import '../services/crsf_param_service.dart';
import '../services/crsf_platform.dart';
import '../services/storage_service.dart';
import '../theme/agc_tokens.dart';
import '../widgets/elrs/elrs_model_dialogs.dart';
import '../utils/app_text.dart';

/// 系统设置 — ELRS 高频头：USB、主界面输出模式、模型与通道、模块 CRSF 参数。
class ElrsTransmitterSettingsScreen extends StatefulWidget {
  const ElrsTransmitterSettingsScreen({
    super.key,
    this.onBack,
    this.standalone = false,
  });

  final VoidCallback? onBack;

  /// Hub 工具页全屏打开：隐藏内嵌标题栏，由外层 [AgcPageScaffold] 提供返回。
  final bool standalone;

  @override
  State<ElrsTransmitterSettingsScreen> createState() =>
      _ElrsTransmitterSettingsScreenState();
}

class _ElrsTransmitterSettingsScreenState
    extends State<ElrsTransmitterSettingsScreen> {
  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  int _navIndex = 0;
  int? _selectedVendorId;
  int? _selectedProductId;
  final StorageService _storage = StorageService();
  final CrsfParamService _param = CrsfParamService();
  CrsfUsbProvider? _crsfCached;

  /// 模块参数页探测 / 扫表 / 单字段重读 / 写入 期间为 true，用于 [CrsfUsbProvider.setElrsModuleParamTrafficHeavy]。
  bool _moduleProbeBusy = false;
  bool _moduleRereadBusy = false;
  int _moduleParamWriteInflight = 0;

  RcInputMode _rcInputMode = RcInputMode.mavlink;
  bool _elrsOverlayEnabled = false;
  bool _joystickPro = true;
  int _cellS = 4;
  double _voltCal = 0.0;

  /// 模块参数：从高频头按 fieldCount 顺序读取后的可展示行。
  List<ElrsModuleParamRow> _moduleRows = [];
  bool _moduleLoading = false;
  String? _moduleError;
  int _moduleScanGen = 0;
  int _moduleReportedFieldCount = 0;
  int _moduleListedCount = 0;

  int _parseFieldCount(dynamic rawFieldCount) {
    if (rawFieldCount == null) return 0;

    // 直接尝试解析数字
    if (rawFieldCount is int) {
      if (rawFieldCount > 0) return rawFieldCount;
      if (rawFieldCount >= -128 && rawFieldCount < 0) {
        return rawFieldCount & 0xFF; // 兼容有符号字节转无符号
      }
      return rawFieldCount.abs(); // 兜底
    }

    final parsed = int.tryParse(rawFieldCount.toString()) ?? 0;
    if (parsed > 0) return parsed;
    if (parsed >= -128 && parsed < 0) {
      return parsed & 0xFF; // 兼容旧版负值（如 -56 -> 200）
    }
    return parsed.abs().clamp(0, 255); // 合理范围限制
  }

  @override
  void initState() {
    super.initState();
    _loadPrefs();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!crsfUsbPlatformSupported) return;
      context.read<CrsfUsbProvider>().refreshDeviceList();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (crsfUsbPlatformSupported) {
      _crsfCached = context.read<CrsfUsbProvider>();
    }
  }

  void _syncElrsParamTrafficHeavy() {
    if (!crsfUsbPlatformSupported) return;
    final heavy = _navIndex == 3 &&
        (_moduleLoading ||
            _moduleProbeBusy ||
            _moduleRereadBusy ||
            _moduleParamWriteInflight > 0);
    _crsfCached?.setElrsModuleParamTrafficHeavy(heavy);
  }

  void _beginModuleParamWrite() {
    if (!mounted) return;
    setState(() => _moduleParamWriteInflight += 1);
    _syncElrsParamTrafficHeavy();
  }

  void _endModuleParamWrite() {
    if (!mounted) return;
    setState(() {
      _moduleParamWriteInflight =
          (_moduleParamWriteInflight - 1).clamp(0, 1 << 30).toInt();
    });
    _syncElrsParamTrafficHeavy();
  }

  @override
  void dispose() {
    if (crsfUsbPlatformSupported) {
      _crsfCached?.setElrsModuleParamTrafficHeavy(false);
    }
    super.dispose();
  }

  Future<void> _loadPrefs() async {
    if (!_storage.isInitialized) await _storage.init();
    final rcStr = _storage.getString('rc_input_mode') ?? 'mavlink';
    _rcInputMode = rcStr == 'elrs' ? RcInputMode.elrs : RcInputMode.mavlink;
    _elrsOverlayEnabled =
        _storage.getBool('elrs_transmitter_control_enabled', false);
    _joystickPro =
        (_storage.getString('elrs_joystick_ui_mode') ?? 'pro') != 'simple';
    _cellS = _storage.getInt('elrs_cell_count', 4).clamp(2, 8);
    _voltCal =
        double.tryParse(_storage.getString('elrs_volt_calibration') ?? '0') ??
            0.0;
    if (mounted) setState(() {});
  }

  Future<void> _saveRcMode(RcInputMode m) async {
    await _storage.setRcInputMode(m == RcInputMode.elrs ? 'elrs' : 'mavlink');
    if (mounted) setState(() => _rcInputMode = m);
  }

  Future<void> _saveOverlay(bool v) async {
    await _storage.setElrsTransmitterControlEnabled(v);
    if (mounted) setState(() => _elrsOverlayEnabled = v);
  }

  void _onNavIndexChanged(int i) {
    setState(() => _navIndex = i);
    _syncElrsParamTrafficHeavy();
    if (i == 3) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_probeThenScanModule());
      });
    }
  }

  /// 先发 CRSF 参数读探测（促使模块上报 fieldCount），再扫描列表。
  ///
  /// 部分 ELRS 高频头在 USB 连上后需多次探测或略长延迟才会发出
  /// [Parameter_Device_Information]；单次探测 + 短等待时 [lastDeviceInfo] 可能一直无 fieldCount。
  Future<void> _probeThenScanModule() async {
    if (!mounted) return;
    setState(() => _moduleProbeBusy = true);
    _syncElrsParamTrafficHeavy();
    try {
      final crsf = context.read<CrsfUsbProvider>();
      if (crsf.isOpen) {
        for (var i = 0; i < 3; i++) {
          await crsf.paramProbe();
          await Future<void>.delayed(const Duration(milliseconds: 220));
          if (!mounted) return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 280));
      }
      if (mounted) await _scanModuleParameters();
    } finally {
      if (mounted) {
        setState(() => _moduleProbeBusy = false);
        _syncElrsParamTrafficHeavy();
      }
    }
  }

  Future<void> _scanModuleParameters() async {
    final l10n = AppLocalizations.of(context)!;
    final crsf = context.read<CrsfUsbProvider>();
    if (!crsf.isOpen) {
      if (mounted) {
        setState(() {
          _moduleLoading = false;
          _moduleError = null;
          _moduleRows = [];
          _moduleReportedFieldCount = 0;
          _moduleListedCount = 0;
        });
        _syncElrsParamTrafficHeavy();
      }
      return;
    }
    // `deviceInfo` 经 EventChannel 异步送达，进入本页时可能尚未写入；短暂轮询再判定。
    var fc = _parseFieldCount(crsf.lastDeviceInfo?['fieldCount']);
    for (var w = 0; w < 28 && fc <= 0 && mounted; w++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (!mounted) return;
      fc = _parseFieldCount(
          context.read<CrsfUsbProvider>().lastDeviceInfo?['fieldCount']);
    }
    if (fc <= 0) {
      if (mounted) {
        setState(() {
          _moduleLoading = false;
          _moduleError = l10n.elrsModuleNoFieldCount;
          _moduleRows = [];
          _moduleReportedFieldCount = 0;
          _moduleListedCount = 0;
        });
        _syncElrsParamTrafficHeavy();
      }
      return;
    }

    final gen = ++_moduleScanGen;
    if (mounted) {
      setState(() {
        _moduleLoading = true;
        _moduleError = null;
        _moduleRows = [];
        _moduleReportedFieldCount = fc;
        _moduleListedCount = 0;
      });
      _syncElrsParamTrafficHeavy();
    }

    Future<ElrsModuleParamRow?> readListedRow(int index) async {
      for (var attempt = 0; attempt < 5; attempt++) {
        if (!mounted || gen != _moduleScanGen) return null;
        try {
          final m = await _param.paramRead(fieldIndex: index, chunk: 0);
          if (m != null) {
            final row = ElrsModuleParamRow.tryParse(index, m);
            if (row != null && row.shouldList) return row;
          } else if (kDebugMode) {
            debugPrint(
                'ELRS paramRead returned null for field $index (attempt ${attempt + 1})');
          }
        } catch (e, st) {
          if (kDebugMode) {
            debugPrint(
                'ELRS paramRead failed for field $index (attempt ${attempt + 1}): $e');
          }
          developer.log(
            'paramRead failed fieldIndex=$index attempt=${attempt + 1}',
            name: 'ElrsModuleScan',
            error: e,
            stackTrace: st,
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 55));
      }
      if (kDebugMode) {
        debugPrint(
            'ELRS readListedRow timeout for field $index after 5 attempts');
      }
      return null;
    }

    final rows = <ElrsModuleParamRow>[];
    for (var i = 0; i < fc; i++) {
      if (!mounted || gen != _moduleScanGen) return;
      final row = await readListedRow(i);
      if (row != null) rows.add(row);
      await Future<void>.delayed(const Duration(milliseconds: 72));
    }

    if (!mounted || gen != _moduleScanGen) return;
    setState(() {
      _moduleRows = rows;
      _moduleLoading = false;
      _moduleListedCount = rows.length;
      _moduleError = rows.isEmpty ? l10n.elrsModuleNoRows : null;
    });
    _syncElrsParamTrafficHeavy();
  }

  Future<void> _rereadModuleField(int fieldIndex) async {
    if (mounted) {
      setState(() => _moduleRereadBusy = true);
      _syncElrsParamTrafficHeavy();
    }
    final gen = _moduleScanGen;
    try {
      final m = await _param.paramRead(fieldIndex: fieldIndex, chunk: 0);
      if (!mounted || gen != _moduleScanGen) return;
      if (m == null) {
        if (kDebugMode)
          debugPrint('ELRS reread returned null for field $fieldIndex');
        return;
      }
      final row = ElrsModuleParamRow.tryParse(fieldIndex, m);
      if (row != null && row.shouldList) {
        _updateModuleRow(row);
      } else if (kDebugMode && m.isNotEmpty) {
        debugPrint(
            'ELRS reread field $fieldIndex: valid=${m['valid']}, kind=${m['kind']}, name=${m['name']}');
      }
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('ELRS rereadModuleField failed for field $fieldIndex: $e');
      }
      developer.log(
        'rereadModuleField failed fieldIndex=$fieldIndex',
        name: 'ElrsModuleScan',
        error: e,
        stackTrace: st,
      );
    } finally {
      if (mounted) {
        setState(() => _moduleRereadBusy = false);
        _syncElrsParamTrafficHeavy();
      }
    }
  }

  void _updateModuleRow(ElrsModuleParamRow updated) {
    setState(() {
      _moduleRows = [
        for (final r in _moduleRows)
          if (r.fieldIndex == updated.fieldIndex) updated else r,
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;

    final cs = Theme.of(context).colorScheme;

    if (!crsfUsbPlatformSupported) {
      return Material(
        // 整页时不能铺实色，否则背景光斑被盖死（地面站内嵌面板才需要实底）
        color: widget.standalone ? Colors.transparent : cs.surface,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            l10n.elrsAndroidOnlyMessage,
            style: TextStyle(color: cs.onSurface),
          ),
        ),
      );
    }

    return Material(
      color: widget.standalone ? Colors.transparent : cs.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.standalone) _buildHeader(context, glass, l10n),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) {
                final narrow = c.maxWidth < 560;
                if (narrow) {
                  return Column(
                    children: [
                      _buildNavTabs(context, glass, l10n, scroll: true),
                      Expanded(child: _buildBody(context, glass, l10n)),
                    ],
                  );
                }
                return Row(
                  children: [
                    _buildNavRail(context, glass, l10n),
                    VerticalDivider(
                        width: 1,
                        color: glass.outlineVariant.withValues(alpha: 0.35)),
                    Expanded(child: _buildBody(context, glass, l10n)),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavRail(
      BuildContext context, ColorScheme glass, AppLocalizations l10n) {
    final cs = Theme.of(context).colorScheme;
    return NavigationRail(
      backgroundColor: cs.surfaceContainerLow,
      selectedIndex: _navIndex,
      onDestinationSelected: _onNavIndexChanged,
      labelType: NavigationRailLabelType.all,
      destinations: [
        NavigationRailDestination(
            icon: const Icon(Icons.usb), label: Text(l10n.elrsNavConnect)),
        NavigationRailDestination(
            icon: const Icon(Icons.gamepad_outlined),
            label: Text(l10n.elrsNavMainOutput)),
        NavigationRailDestination(
            icon: const Icon(Icons.tune), label: Text(l10n.elrsNavModel)),
        NavigationRailDestination(
            icon: const Icon(Icons.settings_input_component),
            label: Text(l10n.elrsNavModule)),
      ],
    );
  }

  Widget _buildNavTabs(
      BuildContext context, ColorScheme glass, AppLocalizations l10n,
      {bool scroll = false}) {
    final tabs = [
      l10n.elrsNavConnect,
      l10n.elrsNavMainOutput,
      l10n.elrsNavModel,
      l10n.elrsNavModule,
    ];
    final row = Row(
      children: List.generate(tabs.length, (i) {
        final sel = i == _navIndex;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
            child: ChoiceChip(
              label: Text(tabs[i],
                  style: TextStyle(
                      fontSize: 11,
                      color: sel ? glass.onSurface : glass.onSurfaceVariant)),
              selected: sel,
              onSelected: (_) => _onNavIndexChanged(i),
            ),
          ),
        );
      }),
    );
    if (scroll) {
      return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(width: 420, child: row));
    }
    return row;
  }

  Widget _buildBody(
      BuildContext context, ColorScheme glass, AppLocalizations l10n) {
    switch (_navIndex) {
      case 0:
        return _pageConnect(context, glass, l10n);
      case 1:
        return _pageMainOutput(context, glass, l10n);
      case 2:
        return _pageModel(context, glass, l10n);
      case 3:
        return _pageModule(context, glass, l10n);
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _pageConnect(
      BuildContext context, ColorScheme glass, AppLocalizations l10n) {
    return Consumer<CrsfUsbProvider>(
      builder: (context, crsf, _) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.elrsUsbDevices,
                  style:
                      TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall)),
              const SizedBox(height: 8),
              if (crsf.usbDevices.isEmpty)
                Text(l10n.elrsNoUsbDevices,
                    style: TextStyle(color: glass.onSurface))
              else
                ...crsf.usbDevices.map((d) {
                  final vid = d['vendorId'] as int;
                  final pid = d['productId'] as int;
                  final name =
                      '${d['deviceName'] ?? ''} ${d['productName'] ?? ''}'
                          .trim();
                  final sel =
                      _selectedVendorId == vid && _selectedProductId == pid;
                  return ListTile(
                    dense: true,
                    title: Text(
                      name.isEmpty
                          ? _t(
                              zh: '${AppText.ui('厂商ID ')}${vid}${AppText.ui(' · 产品ID ')}${pid}',
                              en: 'VID $vid · PID $pid')
                          : name,
                      style: TextStyle(color: glass.onSurface, fontSize: 13),
                    ),
                    subtitle: Text(
                        _t(
                            zh: '${AppText.ui('厂商ID ')}${vid}${AppText.ui('  产品ID ')}${pid}',
                            en: 'VID $vid  PID $pid'),
                        style: TextStyle(
                            color: glass.onSurfaceVariant, fontSize: 11)),
                    selected: sel,
                    onTap: () => setState(() {
                      _selectedVendorId = vid;
                      _selectedProductId = pid;
                    }),
                  );
                }),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => crsf.refreshDeviceList(),
                      child: Text(l10n.elrsRefreshDeviceList,
                          textAlign: TextAlign.center),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: (_selectedVendorId != null &&
                              _selectedProductId != null &&
                              !crsf.isOpen)
                          ? () => crsf.connect(
                              vendorId: _selectedVendorId!,
                              productId: _selectedProductId!)
                          : null,
                      child: Text(l10n.elrsConnect),
                    ),
                  ),
                ],
              ),
              if (crsf.isOpen) ...[
                const SizedBox(height: 8),
                FilledButton.tonal(
                    onPressed: () => crsf.disconnect(),
                    child: Text(l10n.elrsDisconnect)),
              ],
              if (crsf.lastError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(crsf.lastError!,
                      style: const TextStyle(
                          color: AgcStatus.warning, fontSize: AgcType.bodySmall)),
                ),
              if (crsf.isOpen && crsf.isAuthorized)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(l10n.elrsAuthorized,
                      style: TextStyle(
                          color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall)),
                ),
              const SizedBox(height: 16),
              _infoBlock(glass, l10n, crsf),
            ],
          ),
        );
      },
    );
  }

  Widget _pageMainOutput(
      BuildContext context, ColorScheme glass, AppLocalizations l10n) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.rcInputMode,
              style: TextStyle(color: glass.onSurfaceVariant, fontSize: 14)),
          const SizedBox(height: 8),
          SegmentedButton<RcInputMode>(
            segments: [
              ButtonSegment(
                  value: RcInputMode.mavlink,
                  label: Text(l10n.rcInputModeMavlink)),
              ButtonSegment(
                  value: RcInputMode.elrs, label: Text(l10n.rcInputModeElrs)),
            ],
            selected: {_rcInputMode},
            onSelectionChanged: (s) => _saveRcMode(s.first),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.rcInputModeHint,
            style: TextStyle(
                color: glass.onSurfaceVariant.withValues(alpha: 0.85),
                fontSize: AgcType.bodySmall,
                height: 1.35),
          ),
          if (_rcInputMode == RcInputMode.elrs) ...[
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(l10n.elrsTransmitterControlEnable,
                      style: TextStyle(color: glass.onSurface, fontSize: 16)),
                ),
                Switch(
                  value: _elrsOverlayEnabled,
                  onChanged: (v) => _saveOverlay(v),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _pageModel(
      BuildContext context, ColorScheme glass, AppLocalizations l10n) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.elrsModelSettingsTitle,
              style: TextStyle(
                  color: glass.onSurface,
                  fontSize: 16,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: () => showElrsChannelInputDialog(context, _storage),
                child: Text(l10n.elrsChannelInputTitle),
              ),
              OutlinedButton(
                onPressed: () => showElrsChannelMixDialog(context, _storage),
                child: Text(l10n.elrsChannelMixTitle),
              ),
              OutlinedButton(
                onPressed: () => showElrsChannelOutputDialog(context, _storage),
                child: Text(l10n.elrsChannelOutputTitle),
              ),
              OutlinedButton(
                onPressed: () => showElrsStickTrimDialog(context, _storage),
                child: Text(l10n.elrsStickTrimTitle),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text(l10n.elrsJoystickType,
              style: TextStyle(color: glass.onSurfaceVariant, fontSize: 14)),
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: true, label: Text(l10n.elrsJoystickPro)),
              ButtonSegment(value: false, label: Text(l10n.elrsJoystickSimple)),
            ],
            selected: {_joystickPro},
            onSelectionChanged: (s) async {
              final v = s.first;
              await _storage.setString(
                  'elrs_joystick_ui_mode', v ? 'pro' : 'simple');
              setState(() => _joystickPro = v);
            },
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                  child: Text(l10n.virtualJoystickThrottleCenter,
                      style: TextStyle(color: glass.onSurface))),
              Switch(
                value:
                    _storage.getBool('virtual_joystick_throttle_center', true),
                onChanged: (v) async {
                  await _storage.setBool('virtual_joystick_throttle_center', v);
                  setState(() {});
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l10n.virtualJoystickThrottleCenterHint,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
          const SizedBox(height: 24),
          Text(l10n.elrsVoltageTelemetry,
              style: TextStyle(color: glass.onSurfaceVariant, fontSize: 14)),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('${l10n.elrsCellCount}: ',
                  style: TextStyle(color: glass.onSurface)),
              DropdownButton<int>(
                value: _cellS,
                items: List.generate(7, (i) => i + 2)
                    .map((s) => DropdownMenuItem(
                        value: s,
                        child: Text(_t(zh: '${s} 节 (S)', en: '${s}S'))))
                    .toList(),
                onChanged: (v) async {
                  if (v == null) return;
                  await _storage.setInt('elrs_cell_count', v);
                  setState(() => _cellS = v);
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('${l10n.elrsVoltCalibration}: ',
                  style: TextStyle(color: glass.onSurface)),
              Expanded(
                child: Slider(
                  value: _voltCal.clamp(-0.5, 0.5),
                  min: -0.5,
                  max: 0.5,
                  divisions: 100,
                  label: _voltCal.toStringAsFixed(2),
                  onChanged: (v) => setState(() => _voltCal = v),
                  onChangeEnd: (v) async {
                    await _storage.setString(
                        'elrs_volt_calibration', v.toStringAsFixed(3));
                  },
                ),
              ),
              Text(_voltCal.toStringAsFixed(2),
                  style: TextStyle(color: glass.onSurfaceVariant)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pageModule(
      BuildContext context, ColorScheme glass, AppLocalizations l10n) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.elrsNavModule,
                  style: TextStyle(
                      color: glass.onSurface,
                      fontSize: 15,
                      fontWeight: FontWeight.w600),
                ),
              ),
              TextButton.icon(
                onPressed: _moduleLoading
                    ? null
                    : () => unawaited(_probeThenScanModule()),
                icon: _moduleLoading
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: cs.primary))
                    : Icon(Icons.refresh, size: 20, color: cs.primary),
                label: Text(l10n.elrsModuleRescan),
              ),
            ],
          ),
        ),
        if (!_moduleLoading &&
            _moduleRows.isNotEmpty &&
            _moduleReportedFieldCount > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Text(
              l10n.elrsModuleShownOfTotal(
                  _moduleListedCount, _moduleReportedFieldCount),
              style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
            ),
          ),
        Expanded(
          child: Consumer<CrsfUsbProvider>(
            builder: (context, crsf, _) {
              if (!crsf.isOpen) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(l10n.elrsModuleNeedUsb,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: glass.onSurfaceVariant)),
                  ),
                );
              }
              if (_moduleLoading && _moduleRows.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                          width: 36,
                          height: 36,
                          child: CircularProgressIndicator(strokeWidth: 3)),
                      const SizedBox(height: 16),
                      Text(l10n.elrsModuleAutoScan,
                          style: TextStyle(color: glass.onSurfaceVariant)),
                    ],
                  ),
                );
              }
              if (_moduleRows.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _moduleError ?? l10n.elrsModuleNoRows,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: glass.onSurfaceVariant),
                    ),
                  ),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                itemCount: _moduleRows.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final row = _moduleRows[index];
                  return _moduleParamTile(context, glass, l10n, row);
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _moduleParamTile(BuildContext context, ColorScheme glass,
      AppLocalizations l10n, ElrsModuleParamRow row) {
    final cs = Theme.of(context).colorScheme;
    final sub = row.subtitleSummary();
    Widget? extra;
    if (row.canWriteUint8 &&
        row.intMin != null &&
        row.intMax != null &&
        row.intValue != null) {
      final lo = row.intMin!;
      final hi = row.intMax!;
      final span = hi - lo;
      final div = span > 0 && span <= 64 ? span : null;
      extra = Padding(
        padding: const EdgeInsets.only(top: 8),
        child: SliderTheme(
          data: SliderTheme.of(context).copyWith(trackHeight: 3),
          child: Slider(
            value: row.intValue!.clamp(lo, hi).toDouble(),
            min: lo.toDouble(),
            max: hi.toDouble(),
            divisions: div,
            label: '${row.intValue}',
            onChanged: (v) {
              final nv = v.round().clamp(lo, hi);
              if (row.intValue == nv) return;
              final m = Map<String, dynamic>.from(row.raw)..['value'] = nv;
              _updateModuleRow(
                  ElrsModuleParamRow(fieldIndex: row.fieldIndex, raw: m));
            },
            onChangeEnd: (v) async {
              final nv = v.round().clamp(lo, hi);
              _beginModuleParamWrite();
              if (mounted) {
                final m = Map<String, dynamic>.from(row.raw)..['value'] = nv;
                _updateModuleRow(
                    ElrsModuleParamRow(fieldIndex: row.fieldIndex, raw: m));
              }
              try {
                await _param.paramWrite(fieldIndex: row.fieldIndex, value: nv);
              } catch (_) {
                if (context.mounted) unawaited(_scanModuleParameters());
              } finally {
                _endModuleParamWrite();
              }
            },
          ),
        ),
      );
    } else if (row.canWriteTextSelection &&
        row.intMin != null &&
        row.intMax != null &&
        row.intValue != null) {
      final lo = row.intMin!;
      final hi = row.intMax!;
      final labels = row.textSelectionOptionLabels;
      final cur = row.intValue!.clamp(lo, hi);
      extra = Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Material(
          color: cs.surface.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                isExpanded: true,
                value: cur,
                dropdownColor: cs.surface,
                style: TextStyle(color: glass.onSurface, fontSize: 14),
                items: [
                  for (var v = lo; v <= hi; v++)
                    DropdownMenuItem(
                      value: v,
                      child: Text(
                        (v - lo >= 0 && v - lo < labels.length)
                            ? labels[v - lo]
                            : '#$v',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) async {
                  if (v == null) return;
                  final nv = v.clamp(lo, hi);
                  final idx = nv - lo;
                  final opt =
                      (idx >= 0 && idx < labels.length) ? labels[idx] : null;
                  final m = Map<String, dynamic>.from(row.raw)
                    ..['value'] = nv
                    ..['chunksIncomplete'] = false;
                  if (opt != null) m['currentOption'] = opt;
                  _updateModuleRow(
                      ElrsModuleParamRow(fieldIndex: row.fieldIndex, raw: m));
                  _beginModuleParamWrite();
                  try {
                    await _param.paramWrite(
                        fieldIndex: row.fieldIndex, value: nv.clamp(0, 255));
                  } catch (_) {
                    if (context.mounted) unawaited(_scanModuleParameters());
                    return;
                  } finally {
                    _endModuleParamWrite();
                  }
                  if (context.mounted)
                    unawaited(_rereadModuleField(row.fieldIndex));
                },
              ),
            ),
          ),
        ),
      );
    }

    final children = <Widget>[
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(row.title(),
            style:
                TextStyle(color: glass.onSurface, fontWeight: FontWeight.w600)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (sub.isNotEmpty)
              Text(sub,
                  style:
                      TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall)),
            if (row.chunksIncomplete)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(l10n.elrsModuleChunksIncomplete,
                    style: TextStyle(color: cs.tertiary, fontSize: 11)),
              ),
          ],
        ),
      ),
      if (extra != null) extra,
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }

  Widget _infoBlock(
      ColorScheme glass, AppLocalizations l10n, CrsfUsbProvider crsf) {
    final dev = crsf.lastDeviceInfo;
    final link = crsf.lastLinkStatistics;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (dev != null) ...[
          _kv(glass, l10n.elrsFieldDeviceName,
              dev['deviceName']?.toString() ?? '—'),
          _kv(glass, l10n.elrsFieldSerial,
              dev['serialNumber']?.toString() ?? '—'),
          _kv(glass, l10n.elrsFieldHwVer,
              dev['hardwareVersion']?.toString() ?? '—'),
          _kv(glass, l10n.elrsFieldFwVer,
              dev['softwareVersion']?.toString() ?? '—'),
          _kv(glass, l10n.elrsFieldFieldCount,
              dev['fieldCount']?.toString() ?? '—'),
          _kv(glass, l10n.elrsFieldParamVer,
              dev['parameterVersion']?.toString() ?? '—'),
        ],
        if (link != null) ...[
          const SizedBox(height: 8),
          _kv(glass, l10n.elrsLinkPower, link['upRfPower']?.toString() ?? '—'),
          _kv(glass, l10n.elrsLinkLqUp, '${link['upLq'] ?? '—'}%'),
          _kv(glass, l10n.elrsLinkLqDown, '${link['downLq'] ?? '—'}%'),
        ],
      ],
    );
  }

  Widget _kv(ColorScheme glass, String k, String v) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text('$k: $v',
          style: TextStyle(color: glass.onSurface, fontSize: AgcType.bodySmall)),
    );
  }

  Widget _buildHeader(
      BuildContext context, ColorScheme glass, AppLocalizations l10n) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      child: Row(
        children: [
          if (widget.onBack != null)
            IconButton(
              icon: Icon(Icons.arrow_back, color: glass.onSurface),
              onPressed: widget.onBack,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
          if (widget.onBack != null) const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.elrsTransmitterSettings,
              style: TextStyle(
                  color: glass.onSurface,
                  fontSize: 16,
                  fontWeight: FontWeight.w600),
            ),
          ),
          if (Platform.isAndroid)
            Icon(Icons.settings_input_antenna,
                color: glass.onSurface.withValues(alpha: 0.6)),
        ],
      ),
    );
  }
}
