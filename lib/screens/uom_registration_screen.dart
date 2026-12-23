import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_breakpoints.dart';
import '../config/app_theme.dart';
import '../features/uom/uom_config.dart';
import '../features/uom/uom_report_controller.dart';
import '../features/uom/uom_testcase_profile.dart';
import '../l10n/app_localizations.dart';
import '../providers/telemetry_provider.dart';
import '../utils/custom_alert.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';
import '../widgets/flight_control/fc_settings_ui.dart';
import '../utils/app_text.dart';

/// 主菜单：UOM 实名登记（复制飞控 ID、UOM 报送配置与状态）。
class UomRegistrationScreen extends StatefulWidget {
  const UomRegistrationScreen({
    super.key,
    this.onBack,
    this.showInternalBack = true,
    this.standalone = false,
  });

  final VoidCallback? onBack;
  final bool showInternalBack;

  /// Hub 工具全屏：不使用 300px 侧栏宽度。
  final bool standalone;

  @override
  State<UomRegistrationScreen> createState() => _UomRegistrationScreenState();
}

class _UomRegistrationScreenState extends State<UomRegistrationScreen> {
  static const String _uomOfficialUrl = 'https://uom.caac.gov.cn/';
  static const String _bilibiliTutorialUrl =
      'https://www.bilibili.com/video/BV1YbSSBnErk/?spm_id_from=333.1387.list.card_archive.click';

  final TextEditingController _appIdController = TextEditingController();
  final TextEditingController _appKeyController = TextEditingController();
  final TextEditingController _uasModelController = TextEditingController();
  final TextEditingController _uscCodeController = TextEditingController();
  final TextEditingController _platformController = TextEditingController();
  final TextEditingController _registrationController = TextEditingController();
  final TextEditingController _profileNameController = TextEditingController();
  final TextEditingController _profileUnknownRatioController =
      TextEditingController();
  final TextEditingController _profileIntervalController =
      TextEditingController();
  bool _seeded = false;
  int _selectedSource = UomConfig.sourceDirect;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final telemetry = context.read<TelemetryProvider>();
      unawaited(telemetry.ensureFullInit());
      final uom = context.read<UomReportController>();
      uom.bindTelemetry(telemetry);
      unawaited(uom.init());
    });
  }

  @override
  void dispose() {
    _appIdController.dispose();
    _appKeyController.dispose();
    _uasModelController.dispose();
    _uscCodeController.dispose();
    _platformController.dispose();
    _registrationController.dispose();
    _profileNameController.dispose();
    _profileUnknownRatioController.dispose();
    _profileIntervalController.dispose();
    super.dispose();
  }

  Widget _sectionCard({
    required String title,
    required List<Widget> children,
    IconData? icon,
    Color? accent,
    String? subtitle,
  }) {
    return FcSettingsSectionCard(
      title: title,
      subtitle: subtitle,
      icon: icon,
      accentColor: accent ?? AgcPalette.mission,
      margin: const EdgeInsets.only(bottom: AgcSpacing.md),
      children: children,
    );
  }

  static const _fieldRadius = BorderRadius.all(Radius.circular(AgcRadius.sm));

  InputDecoration _fieldDecoration(BuildContext context, String label) {
    final scheme = Theme.of(context).colorScheme;
    final borderColor = AgcSurface.line(context).withValues(alpha: 0.55);
    final outline = OutlineInputBorder(
      borderRadius: _fieldRadius,
      borderSide: BorderSide(color: borderColor),
    );
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(
        color: scheme.onSurfaceVariant,
        fontSize: AgcType.label,
      ),
      floatingLabelStyle: TextStyle(
        color: scheme.onSurface,
        fontSize: AgcType.label,
      ),
      border: outline,
      enabledBorder: outline,
      focusedBorder: const OutlineInputBorder(
        borderRadius: _fieldRadius,
        borderSide: BorderSide(color: AgcStatus.info, width: 1.5),
      ),
      filled: true,
      fillColor: AgcSurface.inputCard(context).color,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AgcSpacing.md,
        vertical: AgcSpacing.md,
      ),
    );
  }

  Widget _buildField(
    BuildContext context,
    TextEditingController controller, {
    required String label,
    bool isSecret = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AgcSpacing.sm),
      child: TextField(
        controller: controller,
        obscureText: isSecret,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurface,
          fontSize: AgcType.body,
        ),
        decoration: _fieldDecoration(context, label),
      ),
    );
  }

  Widget _buildConfigFields(BuildContext context) {
    final fields = <Widget>[
      _buildField(context, _appIdController,
          label: _t(zh: '应用ID appId', en: 'appId')),
      _buildField(context, _appKeyController,
          label: _t(zh: '应用密钥 appKey', en: 'appKey'), isSecret: true),
      _buildField(context, _uasModelController,
          label: _t(zh: '产品型号 uasModel', en: 'UAS model uasModel')),
      _buildField(context, _uscCodeController,
          label: _t(zh: '统一社会信用代码 uscCode', en: 'USC code uscCode')),
      _buildField(context, _platformController,
          label: _t(zh: '平台名称 platform', en: 'Platform name platform')),
      _buildField(context, _registrationController,
          label: _t(zh: '实名登记标志（后8位）', en: 'Registration mark (last 8)')),
      _buildSourceDropdown(context),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final twoCol = constraints.maxWidth >= 720;
        if (!twoCol) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: fields,
          );
        }
        final gap = AgcSpacing.md;
        final itemW = (constraints.maxWidth - gap) / 2;
        final rows = <Widget>[];
        for (var i = 0; i < fields.length; i += 2) {
          if (i > 0) rows.add(SizedBox(height: gap));
          rows.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: itemW, child: fields[i]),
                SizedBox(width: gap),
                SizedBox(
                  width: itemW,
                  child: i + 1 < fields.length
                      ? fields[i + 1]
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          );
        }
        return Column(children: rows);
      },
    );
  }

  Widget _buildSourceDropdown(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final labels = [
      _t(zh: '1 - 无人机系统直接报送', en: '1 - Drone system direct report'),
      _t(
        zh: AppText.ui('3 - 通过外置识别模块报送'),
        en: '3 - Report via external identification module',
      ),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: AgcSpacing.sm),
      child: DropdownButtonFormField<int>(
        value: _selectedSource,
        isExpanded: true,
        dropdownColor: AppTheme.dropdownMenuBackground(context),
        style: TextStyle(color: scheme.onSurface, fontSize: AgcType.body),
        decoration: _fieldDecoration(context, _t(zh: '数据来源', en: 'Data source')),
        selectedItemBuilder: (context) => labels
            .map(
              (label) => Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            )
            .toList(),
        items: [
          DropdownMenuItem(value: 1, child: Text(labels[0])),
          DropdownMenuItem(value: 3, child: Text(labels[1])),
        ],
        onChanged: (v) {
          if (v == null) return;
          setState(() => _selectedSource = v);
        },
      ),
    );
  }

  Widget _metricGrid(BuildContext context, List<({String label, String value})> items) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 720
            ? 4
            : (constraints.maxWidth >= 420 ? 3 : 2);
        final gap = AgcSpacing.sm;
        final tileW = (constraints.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final item in items)
              SizedBox(
                width: tileW,
                child: FcSettingsMetricTile(
                  label: item.label,
                  value: item.value,
                  width: tileW,
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _actionRow({
    required List<Widget> children,
  }) {
    return Row(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(width: AgcSpacing.sm),
          Expanded(child: children[i]),
        ],
      ],
    );
  }

  Widget _primaryButton({
    required VoidCallback? onPressed,
    required String label,
    Color? backgroundColor,
    IconData? icon,
  }) {
    final style = FilledButton.styleFrom(
      padding: const EdgeInsets.symmetric(vertical: AgcSpacing.md),
      backgroundColor: backgroundColor ?? AgcPalette.mission,
      foregroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AgcRadius.md),
      ),
    );
    if (icon != null) {
      return FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        label: Text(label),
        style: style,
      );
    }
    return FilledButton(
      onPressed: onPressed,
      style: style,
      child: Text(label),
    );
  }

  Widget _secondaryButton({
    required VoidCallback? onPressed,
    required String label,
  }) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: AgcSpacing.md),
        foregroundColor: AgcPalette.mission,
        side: BorderSide(color: AgcPalette.mission.withValues(alpha: 0.45)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AgcRadius.md),
        ),
      ),
      child: Text(label),
    );
  }

  Widget _monoBlock(BuildContext context, String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AgcSpacing.md),
      decoration: AgcSurface.inputCard(context),
      child: SelectableText(
        text,
        style: TextStyle(
          fontSize: AgcType.caption,
          fontFamily: 'monospace',
          height: 1.4,
          color: Theme.of(context).colorScheme.onSurface,
        ),
      ),
    );
  }

  void _seedControllers(UomConfig config, UomTestcaseProfile profile) {
    if (_seeded) return;
    _seeded = true;
    _appIdController.text = config.appId;
    _appKeyController.text = config.appKey;
    _uasModelController.text = config.uasModel;
    _uscCodeController.text = config.uscCode;
    _platformController.text = config.platform;
    _registrationController.text = config.registrationMark;
    _selectedSource = config.source;
    _profileNameController.text = profile.caseName;
    _profileUnknownRatioController.text =
        profile.maxUnknownRatio.toStringAsFixed(2);
    _profileIntervalController.text = profile.maxSendIntervalMs.toString();
  }

  Future<void> _openUrl(BuildContext context, String url) async {
    final loc = AppLocalizations.of(context)!;
    final uri = Uri.parse(url);
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        CustomAlert.showWarning(context, loc.uomRegistrationCannotOpenLink);
      }
    } catch (_) {
      if (context.mounted) {
        CustomAlert.showWarning(context, loc.uomRegistrationCannotOpenLink);
      }
    }
  }

  void _copyFlightControllerId(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final telemetry = context.read<TelemetryProvider>().telemetryData;
    final id = telemetry.flightControllerId?.trim();
    if (id == null || id.isEmpty) {
      CustomAlert.showWarning(
        context,
        loc.uomRegistrationSerialCopyNeedConnection,
        duration: const Duration(seconds: 2),
      );
      return;
    }
    Clipboard.setData(ClipboardData(text: id));
    CustomAlert.showSuccess(
      context,
      loc.uomRegistrationSerialCopied,
      duration: const Duration(seconds: 1),
    );
  }

  Future<void> _saveConfig(
      BuildContext context, UomReportController controller) async {
    final next = controller.config.copyWith(
      appId: _appIdController.text.trim(),
      appKey: _appKeyController.text.trim(),
      source: _selectedSource,
      uasModel: _uasModelController.text.trim(),
      uscCode: _uscCodeController.text.trim(),
      platform: _platformController.text.trim(),
      registrationMark: _registrationController.text.trim(),
    );
    await controller.saveConfig(next);
    if (!context.mounted) return;
    if (next.isValid) {
      CustomAlert.showSuccess(
          context, _t(zh: 'UOM 配置已保存', en: 'UOM configuration saved'));
    } else {
      CustomAlert.showWarning(
          context,
          _t(
              zh: AppText.ui('配置已保存，但仍有必填项缺失'),
              en: 'Configuration saved, but required fields are still missing'));
    }
  }

  Future<void> _saveTestProfile(
      BuildContext context, UomReportController controller) async {
    final ratio =
        double.tryParse(_profileUnknownRatioController.text.trim()) ?? 0.1;
    final interval =
        int.tryParse(_profileIntervalController.text.trim()) ?? 1000;
    final next = controller.testcaseProfile.copyWith(
      caseName: _profileNameController.text.trim().isEmpty
          ? AppText.ui('默认联调样例')
          : _profileNameController.text.trim(),
      maxUnknownRatio: ratio.clamp(0, 1),
      maxSendIntervalMs: interval.clamp(100, 5000),
    );
    await controller.saveTestcaseProfile(next);
    if (!context.mounted) return;
    CustomAlert.showSuccess(
        context, _t(zh: '联调参数已保存', en: 'Integration parameters saved'));
  }

  Future<void> _toggleReporting(
      BuildContext context, UomReportController controller) async {
    if (controller.runtime.isRunning) {
      await controller.stopReporting();
      if (!context.mounted) return;
      CustomAlert.showWarning(
          context, _t(zh: 'UOM 报送已停止', en: 'UOM reporting stopped'));
      return;
    }
    final ok = await controller.startReporting();
    if (!context.mounted) return;
    if (ok) {
      CustomAlert.showSuccess(
          context, _t(zh: 'UOM 报送已启动', en: 'UOM reporting started'));
    } else {
      CustomAlert.showWarning(
          context,
          _t(
              zh: AppText.ui('启动失败：请检查配置和连接状态'),
              en:
                  'Startup failed: please check configuration and connection status'));
    }
  }

  Future<void> _exportJsonReport(
      BuildContext context, UomReportController controller) async {
    final path = await controller.exportJointReportJson();
    if (!context.mounted) return;
    if (path == null || path.isEmpty) {
      CustomAlert.showWarning(
          context, _t(zh: 'JSON 报告导出失败', en: 'JSON report export failed'));
      return;
    }
    CustomAlert.showSuccess(
        context, _t(zh: 'JSON 报告已导出', en: 'JSON report exported'));
  }

  Future<void> _exportMarkdownReport(
      BuildContext context, UomReportController controller) async {
    final path = await controller.exportJointReportMarkdown();
    if (!context.mounted) return;
    if (path == null || path.isEmpty) {
      CustomAlert.showWarning(context,
          _t(zh: 'Markdown 报告导出失败', en: 'Markdown report export failed'));
      return;
    }
    CustomAlert.showSuccess(
        context, _t(zh: 'Markdown 报告已导出', en: 'Markdown report exported'));
  }

  Future<void> _exportChecklist(
      BuildContext context, UomReportController controller) async {
    final path = await controller.exportFlightChecklistMarkdown();
    if (!context.mounted) return;
    if (path == null || path.isEmpty) {
      CustomAlert.showWarning(
          context,
          _t(
              zh: AppText.ui('实飞验证清单导出失败'),
              en: 'Flight checklist export failed'));
      return;
    }
    CustomAlert.showSuccess(
        context, _t(zh: '实飞验证清单已导出', en: 'Flight checklist exported'));
  }

  /// UOM 报送会把真实位置数据外发给民航局系统，必须明确「工具定位 + 责任归属」
  /// （Guideline 5.1.1 告知义务，同时避免被判定为代行监管职能）。
  Widget _uomComplianceNotice(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AgcSpacing.md),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: scheme.tertiary.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.gavel_outlined, size: 18, color: scheme.tertiary),
          const SizedBox(width: AgcSpacing.sm),
          Expanded(
            child: Text(
              _t(
                zh: '本功能仅协助您按 UOM 要求报送飞行数据，报送主体与合规责任为您本人或本单位。'
                    '请确认已取得 UOM 平台授权资质（appId / appKey / USC 码），'
                    '并已完成民航局实名登记。',
                en: 'This feature only helps you report flight data as required by UOM. '
                    'The reporting entity and compliance responsibility remain yours. '
                    'Make sure you hold valid UOM credentials (appId / appKey / USC code) '
                    'and have completed CAAC registration.',
              ),
              style: TextStyle(
                fontSize: AgcType.bodySmall,
                height: 1.5,
                color: scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final ColorScheme glass = Theme.of(context).colorScheme;
    final uomController = context.watch<UomReportController>();
    if (!uomController.isInitialized) {
      uomController.init();
    } else {
      _seedControllers(uomController.config, uomController.testcaseProfile);
    }
    final runtime = uomController.runtime;

    final scrollContent = SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AgcSpacing.lg,
        widget.showInternalBack && !widget.standalone ? 0 : AgcSpacing.sm,
        AgcSpacing.lg,
        AgcSpacing.lg,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: AppBreakpoints.isPhone(context) ? double.infinity : 920,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _uomComplianceNotice(context),
              const SizedBox(height: AgcSpacing.md),
              Consumer<TelemetryProvider>(
                builder: (context, tp, _) {
                  final trimmed = tp.telemetryData.flightControllerId?.trim();
                  final hasId = trimmed != null && trimmed.isNotEmpty;
                  final serialText =
                      hasId ? trimmed! : loc.uomRegistrationConnectFcToView;
                  return _sectionCard(
                    title: loc.uomRegistrationFcSerialTitle,
                    icon: Icons.memory_outlined,
                    accent: AgcPalette.connection,
                    subtitle: serialText,
                    children: [
                      _primaryButton(
                        onPressed: () => _copyFlightControllerId(context),
                        label: loc.uomRegistrationCopySerial,
                        icon: Icons.copy_all_outlined,
                      ),
                    ],
                  );
                },
              ),
              _sectionCard(
                title: _t(zh: 'UOM 报送配置', en: 'UOM reporting configuration'),
                icon: Icons.assignment_outlined,
                accent: AgcPalette.mission,
                children: [
                  _buildConfigFields(context),
                  const SizedBox(height: AgcSpacing.sm),
                  _actionRow(
                    children: [
                      _secondaryButton(
                        onPressed: () => _saveConfig(context, uomController),
                        label: _t(zh: '保存配置', en: 'Save configuration'),
                      ),
                      _primaryButton(
                        onPressed: () => _toggleReporting(context, uomController),
                        label: runtime.isRunning
                            ? _t(zh: '停止报送', en: 'Stop reporting')
                            : _t(zh: '开始报送', en: 'Start reporting'),
                        backgroundColor: runtime.isRunning
                            ? AgcStatus.danger
                            : AgcPalette.mission,
                        icon: runtime.isRunning ? Icons.stop : Icons.play_arrow,
                      ),
                    ],
                  ),
                ],
              ),
              _sectionCard(
                title: _t(zh: '运行状态', en: 'Runtime status'),
                icon: Icons.monitor_heart_outlined,
                accent: runtime.isRunning
                    ? AgcStatus.success
                    : AgcPalette.system,
                children: [
                  _metricGrid(context, [
                    (
                      label: _t(zh: '状态', en: 'Status'),
                      value: runtime.isRunning
                          ? _t(zh: '运行中', en: 'Running')
                          : _t(zh: '已停止', en: 'Stopped'),
                    ),
                    (
                      label: _t(zh: '成功/失败', en: 'OK/Fail'),
                      value: '${runtime.successCount}/${runtime.failedCount}',
                    ),
                    (
                      label: 'orderId',
                      value: runtime.lastOrderId.isEmpty
                          ? '-'
                          : runtime.lastOrderId,
                    ),
                    (
                      label: _t(zh: '连续失败', en: 'Consecutive fails'),
                      value: '${runtime.consecutiveFailures}',
                    ),
                    (
                      label: _t(zh: '补发队列', en: 'Retry queue'),
                      value: '${runtime.queueDepth}',
                    ),
                    (
                      label: _t(zh: '平均间隔', en: 'Avg interval'),
                      value:
                          '${runtime.averageSendIntervalMs.toStringAsFixed(0)} ms',
                    ),
                    (
                      label: _t(zh: '未知值占比', en: 'Unknown ratio'),
                      value:
                          '${(runtime.unknownValueRatio * 100).toStringAsFixed(1)}%',
                    ),
                    (
                      label: _t(zh: '最大延迟', en: 'Max lag'),
                      value: '${runtime.maxRealtimeLagMs} ms',
                    ),
                  ]),
                  if (runtime.lastError.isNotEmpty) ...[
                    const SizedBox(height: AgcSpacing.sm),
                    FcSettingsInfoBanner(
                      message: runtime.lastError,
                      icon: Icons.error_outline,
                      accent: AgcStatus.danger,
                    ),
                  ],
                  if (runtime.lastReportPath.isNotEmpty) ...[
                    const SizedBox(height: AgcSpacing.sm),
                    Text(
                      '${_t(zh: '最近导出', en: 'Last export')}: ${runtime.lastReportPath}',
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: AgcType.caption,
                      ),
                    ),
                  ],
                  const SizedBox(height: AgcSpacing.md),
                  _actionRow(
                    children: [
                      _secondaryButton(
                        onPressed: () =>
                            _exportJsonReport(context, uomController),
                        label: _t(zh: '导出 JSON', en: 'Export JSON'),
                      ),
                      _secondaryButton(
                        onPressed: () =>
                            _exportMarkdownReport(context, uomController),
                        label: _t(zh: '导出 Markdown', en: 'Export Markdown'),
                      ),
                    ],
                  ),
                ],
              ),
              _sectionCard(
                title: _t(zh: '报文十六进制可视化', en: 'Message hex visualization'),
                icon: Icons.data_object_outlined,
                accent: AgcPalette.data,
                children: [
                  _metricGrid(context, [
                    (
                      label: 'sign',
                      value: runtime.lastSignHex.isEmpty
                          ? '-'
                          : runtime.lastSignHex,
                    ),
                  ]),
                  const SizedBox(height: AgcSpacing.sm),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: EdgeInsets.zero,
                    title: Text(
                      _t(zh: '查看最近报文 Hex', en: 'View latest packet hex'),
                      style: TextStyle(
                        color: glass.onSurface,
                        fontSize: AgcType.label,
                        fontWeight: AgcType.semibold,
                      ),
                    ),
                    children: [
                      _monoBlock(
                        context,
                        runtime.lastPacketHex.isEmpty
                            ? '-'
                            : _prettyHex(runtime.lastPacketHex),
                      ),
                    ],
                  ),
                ],
              ),
              _sectionCard(
                title: _t(zh: '联调自检参数', en: 'Integration self-check parameters'),
                icon: Icons.science_outlined,
                accent: AgcPalette.flightControl,
                children: [
                  _buildField(context, _profileNameController,
                      label: _t(zh: '样例名称', en: 'Case name')),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final twoCol = constraints.maxWidth >= 520;
                      final ratioField = _buildField(
                        context,
                        _profileUnknownRatioController,
                        label: _t(zh: '未知值占比阈值 (0~1)', en: 'Unknown ratio (0~1)'),
                      );
                      final intervalField = _buildField(
                        context,
                        _profileIntervalController,
                        label: _t(
                          zh: AppText.ui('最大发送间隔 (ms)'),
                          en: 'Max send interval (ms)',
                        ),
                      );
                      if (!twoCol) {
                        return Column(children: [ratioField, intervalField]);
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: ratioField),
                          const SizedBox(width: AgcSpacing.md),
                          Expanded(child: intervalField),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: AgcSpacing.sm),
                  _primaryButton(
                    onPressed: () => _saveTestProfile(context, uomController),
                    label: _t(zh: '保存联调参数', en: 'Save integration parameters'),
                  ),
                  const SizedBox(height: AgcSpacing.sm),
                  _secondaryButton(
                    onPressed: () => _exportChecklist(context, uomController),
                    label: _t(
                      zh: AppText.ui('导出实飞验证清单'),
                      en: 'Export flight verification checklist',
                    ),
                  ),
                  const SizedBox(height: AgcSpacing.sm),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: EdgeInsets.zero,
                    title: Text(
                      _t(zh: '预览实飞脚本化验证清单', en: 'Preview scripted flight checklist'),
                      style: TextStyle(
                        color: glass.onSurface,
                        fontSize: AgcType.label,
                        fontWeight: AgcType.semibold,
                      ),
                    ),
                    children: [
                      _monoBlock(
                        context,
                        uomController.flightChecklistMarkdownPreview,
                      ),
                    ],
                  ),
                ],
              ),
              _sectionCard(
                title: loc.uomRegistrationUomOfficialTitle,
                icon: Icons.language_outlined,
                accent: AgcStatus.info,
                subtitle: _uomOfficialUrl,
                children: [
                  _primaryButton(
                    onPressed: () => _openUrl(context, _uomOfficialUrl),
                    label: loc.uomRegistrationOpenOfficial,
                    icon: Icons.open_in_new,
                  ),
                ],
              ),
              _sectionCard(
                title: loc.uomRegistrationTutorialTitle,
                icon: Icons.play_circle_outline,
                accent: AgcPalette.video,
                children: [
                  _primaryButton(
                    onPressed: () => _openUrl(context, _bilibiliTutorialUrl),
                    label: loc.uomRegistrationWatchTutorial,
                    icon: Icons.play_circle_outline,
                    backgroundColor: AgcPalette.video,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    final panelBody = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showInternalBack && !widget.standalone)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AgcSpacing.sm,
              AgcSpacing.md,
              AgcSpacing.lg,
              AgcSpacing.sm,
            ),
            child: Row(
              children: [
                IconButton(
                  icon: Icon(Icons.arrow_back, color: glass.onSurface),
                  onPressed: () {
                    if (widget.onBack != null) {
                      widget.onBack!();
                    } else {
                      Navigator.of(context).maybePop();
                    }
                  },
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
                const SizedBox(width: AgcSpacing.sm),
                Expanded(
                  child: Text(
                    loc.uomRegistrationTitle,
                    style: TextStyle(
                      color: glass.onSurface,
                      fontSize: AgcType.title,
                      fontWeight: AgcType.semibold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(child: scrollContent),
      ],
    );

    if (widget.onBack != null && !widget.standalone) {
      return SizedBox(
        width: 300,
        child: AgcFlatPanel(
          radius: AgcRadius.md,
          child: panelBody,
        ),
      );
    }
    if (widget.standalone) {
      return AgcFlatPanel(
        radius: AgcRadius.md,
        child: panelBody,
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: AgcFlatPanel(
        radius: AgcRadius.md,
        child: panelBody,
      ),
    );
  }

  String _prettyHex(String hex) {
    final cleaned = hex.replaceAll(' ', '');
    if (cleaned.isEmpty) return '';
    final bytes = <String>[];
    for (int i = 0; i < cleaned.length; i += 2) {
      final end = (i + 2 <= cleaned.length) ? i + 2 : cleaned.length;
      bytes.add(cleaned.substring(i, end));
    }
    final lines = <String>[];
    for (int i = 0; i < bytes.length; i += 16) {
      final end = (i + 16 <= bytes.length) ? i + 16 : bytes.length;
      lines.add(bytes.sublist(i, end).join(' '));
    }
    return lines.join('\n');
  }
}
