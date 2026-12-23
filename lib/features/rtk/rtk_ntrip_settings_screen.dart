import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/telemetry_provider.dart';
import '../../services/connection_service.dart';
import '../../services/storage_service.dart';
import '../../theme/agc_tokens.dart';
import '../../widgets/agc/agc_flat_surfaces.dart';
import 'base_station/base_station_repository.dart';
import 'rtk_inject_controller.dart';
import 'rtk_models.dart';
import 'rtk_settings_store.dart';
import 'sources/rtk_source_factory.dart';
import '../../utils/app_text.dart';

class RtkNtripInjectScreen extends StatefulWidget {
  const RtkNtripInjectScreen({
    super.key,
    required this.onBack,
    this.embeddedInFlightControl = false,
    this.standalone = false,
  });

  final VoidCallback onBack;
  final bool embeddedInFlightControl;
  final bool standalone;

  @override
  State<RtkNtripInjectScreen> createState() => _RtkNtripInjectScreenState();
}

extension _RtkLocalizations on AppLocalizations {
  bool get _isZh => localeName.toLowerCase().startsWith('zh');

  String get rtkUnifiedInjectTitle => _isZh ? 'RTK 全功能注入' : 'RTK Full Injection';
  String get rtkSectionSourceInject => _isZh ? '数据源与注入' : 'Source & Injection';
  String get rtkSectionAutoConfig => _isZh ? '自动配置' : 'Auto Configuration';
  String get rtkSectionStatusMonitor => _isZh ? '状态监控' : 'Status Monitor';
  String get rtkSectionBaseManagement => _isZh ? '基站管理' : 'Base Management';
  String get rtkSectionExecutionFeedback => _isZh ? '执行反馈' : 'Execution Feedback';
  String get rtkCapabilityAvailable => _isZh ? '可用' : 'Available';
  String get rtkCapabilityUnavailable => _isZh ? '不可用' : 'Unavailable';
  String get rtkFeedbackHasFailures => _isZh ? '存在部分失败项' : 'Some commands failed';
  String get rtkFeedbackAutoConfigSuccess =>
      _isZh ? '自动配置执行成功' : 'Auto configuration completed successfully';
  String get rtkFailureCopied =>
      _isZh ? '失败明细已复制到剪贴板' : 'Failure details copied to clipboard';
  String get rtkCopyFailureDetail => _isZh ? '复制失败明细' : 'Copy failure details';
  String get rtkLabelDataSource => _isZh ? '数据源' : 'Data source';
  String get rtkLabelInjectMode => _isZh ? '注入模式' : 'Injection mode';
  String get rtkInjectGpsRtcmData => 'GPS_RTCM_DATA';
  String get rtkInjectGpsInjectData => 'GPS_INJECT_DATA';
  String get rtkSerialPortsUnavailable =>
      _isZh ? '未枚举到串口' : 'No serial ports found';
  String get rtkEnableReceiverAutoConfig =>
      _isZh ? '启用接收机自动配置' : 'Enable receiver auto configuration';
  String get rtkSurveyDurationSec => _isZh ? 'Survey时长' : 'Survey duration';
  String get rtkSurveyAccuracyM => _isZh ? 'Survey精度' : 'Survey accuracy';
  String get rtkAckRetry => _isZh ? 'ACK重试' : 'ACK retries';
  String get rtkAckTimeoutMs => _isZh ? 'ACK超时' : 'ACK timeout';
  String get rtkApplySurveyInMode =>
      _isZh ? '执行 Survey-In 模式' : 'Apply Survey-In mode';
  String get rtkApplyFixedBaseMode =>
      _isZh ? '执行固定基站模式' : 'Apply fixed base mode';
  String get rtkMetricInput => _isZh ? '输入' : 'Input';
  String get rtkMetricOutput => _isZh ? '输出' : 'Output';
  String get rtkMetricTotalIn => _isZh ? '总入' : 'Total in';
  String get rtkMetricTotalOut => _isZh ? '总出' : 'Total out';
  String get rtkFailureAckTimeout => _isZh ? 'ACK超时' : 'ACK timeout';
  String get rtkFailureAckNack => _isZh ? '设备返回NACK' : 'Device returned NACK';
  String get rtkFailureWriteError => _isZh ? '写入失败' : 'Write failed';
  String get rtkCurrentBaseNotSet => _isZh ? '当前基站: 未设置' : 'Current base: not set';
  String get rtkSaveCurrentBase => _isZh ? '保存当前基站' : 'Save current base';
  String get rtkExportListDebug =>
      _isZh ? '导出列表(调试日志)' : 'Export list (debug log)';
  String get rtkSearchBaseLabel =>
      _isZh ? '搜索基站（名称/坐标）' : 'Search bases (name/coordinates)';
  String get rtkActionUse => _isZh ? '使用' : 'Use';

  String rtkPlatformTarget(String platform, String system, String component) =>
      _isZh
          ? '${AppText.ui('平台: ')}${platform}${AppText.ui(' · 目标: ')}${system}${'/'}${component}'
          : 'Platform: $platform · Target: $system/$component';

  String rtkCapabilitySummary(String serial, String autoConfig, String ntrip) =>
      _isZh
          ? '${AppText.ui('能力限制: 串口=')}${serial}${AppText.ui(' 自动配置=')}${autoConfig}${' NTRIP='}${ntrip}'
          : 'Capability limits: Serial=$serial AutoConfig=$autoConfig NTRIP=$ntrip';

  String rtkFeedbackSummary(String summary) =>
      _isZh ? '摘要: $summary' : 'Summary: $summary';
  String rtkFailureDetailTitle(String count) =>
      _isZh ? '失败命令明细 ($count)' : 'Failed commands ($count)';
  String rtkSerialPortsAvailable(String ports) =>
      _isZh ? '可用: $ports' : 'Available: $ports';
  String rtkRtcmTypes(String types) =>
      _isZh ? 'RTCM类型: $types' : 'RTCM types: $types';
  String rtkCurrentBaseValue(String name, String lat, String lon, String alt) =>
      _isZh
          ? '${AppText.ui('当前基站: ')}${name}${' ('}${lat}${', '}${lon}${', '}${alt}${'m)'}'
          : 'Current base: $name ($lat, $lon, ${alt}m)';
  String rtkExportedCount(String count) => _isZh
      ? '${AppText.ui('已导出 ')}${count}${AppText.ui(' 条到剪贴板区域日志')}'
      : 'Exported $count entries to debug clipboard log';
}

class _RtkNtripInjectScreenState extends State<RtkNtripInjectScreen> {
  late final RtkInjectController _controller;
  final TextEditingController _serialPortCtrl = TextEditingController();
  final TextEditingController _serialBaudCtrl =
      TextEditingController(text: '115200');
  final TextEditingController _hostCtrl = TextEditingController();
  final TextEditingController _portCtrl = TextEditingController(text: '2101');
  final TextEditingController _ntripCtrl = TextEditingController();
  final TextEditingController _manualLatCtrl = TextEditingController(text: '0');
  final TextEditingController _manualLonCtrl = TextEditingController(text: '0');
  final TextEditingController _manualAltCtrl = TextEditingController(text: '0');
  final TextEditingController _surveyDurCtrl = TextEditingController(text: '60');
  final TextEditingController _surveyAccCtrl = TextEditingController(text: '2');
  final TextEditingController _ackRetryCtrl = TextEditingController(text: '2');
  final TextEditingController _ackTimeoutCtrl =
      TextEditingController(text: '1200');
  final TextEditingController _baseFilterCtrl = TextEditingController();

  List<String> _serialPorts = <String>[];

  @override
  void initState() {
    super.initState();
    _controller = RtkInjectController(
      ConnectionService(),
      RtkSettingsStore(StorageService()),
      BaseStationRepository(StorageService()),
    );
    _refreshPorts();
    _controller.init().then((_) {
      final c = _controller.sourceConfig;
      _serialPortCtrl.text = c.serialPort;
      _serialBaudCtrl.text = c.serialBaud.toString();
      _hostCtrl.text = c.host;
      _portCtrl.text = c.port > 0 ? c.port.toString() : '2101';
      _ntripCtrl.text = c.ntripUrl;
      _manualLatCtrl.text = c.manualLat.toString();
      _manualLonCtrl.text = c.manualLon.toString();
      _manualAltCtrl.text = c.manualAlt.toString();
      _surveyDurCtrl.text = _controller.surveyDurationSec.toString();
      _surveyAccCtrl.text = _controller.surveyAccuracyM.toString();
      _ackRetryCtrl.text = _controller.ackRetryCount.toString();
      _ackTimeoutCtrl.text = _controller.ackTimeoutMs.toString();
      if (mounted) setState(() {});
    });
  }

  Future<void> _refreshPorts() async {
    // 串口枚举走后台 isolate，避免 libserialport 同步扫描阻塞 UI（initState/刷新按钮均调用）。
    final rawPorts = await RtkSourceFactory.listSerialPortsAsync();
    if (!mounted) return;
    final uniquePorts = <String>[];
    final seen = <String>{};
    for (final p in rawPorts) {
      final name = p.trim();
      if (name.isEmpty) continue;
      if (seen.add(name)) {
        uniquePorts.add(name);
      }
    }
    _serialPorts = uniquePorts;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.dispose();
    _serialPortCtrl.dispose();
    _serialBaudCtrl.dispose();
    _hostCtrl.dispose();
    _portCtrl.dispose();
    _ntripCtrl.dispose();
    _manualLatCtrl.dispose();
    _manualLonCtrl.dispose();
    _manualAltCtrl.dispose();
    _surveyDurCtrl.dispose();
    _surveyAccCtrl.dispose();
    _ackRetryCtrl.dispose();
    _ackTimeoutCtrl.dispose();
    _baseFilterCtrl.dispose();
    super.dispose();
  }

  Future<void> _syncAutoConfigAdvanced() async {
    await _controller.setSurveyDuration(int.tryParse(_surveyDurCtrl.text) ?? 60);
    await _controller
        .setSurveyAccuracy(double.tryParse(_surveyAccCtrl.text) ?? 2.0);
    await _controller.setAckRetryCount(int.tryParse(_ackRetryCtrl.text) ?? 2);
    await _controller.setAckTimeoutMs(int.tryParse(_ackTimeoutCtrl.text) ?? 1200);
  }

  RtkPlatformCapabilities _capabilities() {
    if (kIsWeb) {
      return const RtkPlatformCapabilities(
        supportsSerial: false,
        supportsTcp: false,
        supportsUdp: false,
        supportsNtrip: false,
        supportsAutoConfig: false,
        supportsMapLink: true,
        platformName: 'Web',
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return const RtkPlatformCapabilities(
          supportsSerial: true,
          supportsTcp: true,
          supportsUdp: true,
          supportsNtrip: true,
          supportsAutoConfig: true,
          supportsMapLink: true,
          platformName: 'Android',
        );
      case TargetPlatform.iOS:
        return const RtkPlatformCapabilities(
          supportsSerial: false,
          supportsTcp: true,
          supportsUdp: true,
          supportsNtrip: true,
          supportsAutoConfig: false,
          supportsMapLink: true,
          platformName: 'iOS',
        );
      case TargetPlatform.windows:
      case TargetPlatform.linux:
      case TargetPlatform.macOS:
        return const RtkPlatformCapabilities(
          supportsSerial: true,
          supportsTcp: true,
          supportsUdp: true,
          supportsNtrip: true,
          supportsAutoConfig: true,
          supportsMapLink: true,
          platformName: 'Desktop',
        );
      case TargetPlatform.fuchsia:
        return const RtkPlatformCapabilities(
          supportsSerial: false,
          supportsTcp: true,
          supportsUdp: true,
          supportsNtrip: true,
          supportsAutoConfig: false,
          supportsMapLink: true,
          platformName: 'Fuchsia',
        );
    }
  }

  Future<void> _onStart() async {
    final tel = context.read<TelemetryProvider>();
    final mission = tel.missionPlanningHome;
    final missionTuple = mission.$1 != null && mission.$2 != null
        ? (lat: mission.$1!, lon: mission.$2!, alt: mission.$3 ?? 0.0)
        : null;
    final th = tel.lastTelemetryHomePosition;
    final telemetryTuple =
        th != null ? (lat: th.lat, lon: th.lon, alt: th.alt) : null;
    final prev = _controller.sourceConfig;
    final next = prev.copyWith(
      serialPort: _serialPortCtrl.text.trim(),
      serialBaud: int.tryParse(_serialBaudCtrl.text.trim()) ?? 115200,
      host: _hostCtrl.text.trim(),
      port: int.tryParse(_portCtrl.text.trim()) ?? 0,
      ntripUrl: _ntripCtrl.text.trim(),
      manualLat: double.tryParse(_manualLatCtrl.text.trim()) ?? 0,
      manualLon: double.tryParse(_manualLonCtrl.text.trim()) ?? 0,
      manualAlt: double.tryParse(_manualAltCtrl.text.trim()) ?? 0,
    );
    await _controller.updateSourceConfig(next);
    await _syncAutoConfigAdvanced();
    await _controller.start(
      missionHome: missionTuple,
      telemetryHome: telemetryTuple,
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    // 只订阅连接状态；遥测高频 notify 不再重建整页（2026-11-30 G1-7）。
    final tel = context.read<TelemetryProvider>();
    final rtkConnected = context.select<TelemetryProvider, bool>(
        (p) => p.isConnected);
    final caps = _capabilities();
    final embedded = widget.embeddedInFlightControl;
    final standalone = widget.standalone;
    final content = Padding(
      padding: EdgeInsets.fromLTRB(
        embedded || standalone ? AgcSpacing.md : AgcSpacing.md,
        embedded || standalone ? AgcSpacing.sm : AgcSpacing.md,
        embedded || standalone ? AgcSpacing.md : AgcSpacing.md,
        embedded || standalone ? AgcSpacing.md : AgcSpacing.md,
      ),
      child: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final wide = MediaQuery.of(context).size.width >= 1320;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!embedded && !standalone) ...[
                _buildHeader(
                  scheme,
                  tel,
                  caps,
                  loc,
                  embedded: embedded,
                  standalone: standalone,
                ),
                const SizedBox(height: AgcSpacing.md),
              ],
              Expanded(
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildSectionCard(
                                    scheme,
                                    icon: Icons.settings_input_antenna,
                                    accent: AgcPalette.connection,
                                    title: loc.rtkSectionSourceInject,
                                    trailing: (embedded || standalone)
                                        ? _sectionRefreshButton(scheme)
                                        : null,
                                    child: _buildSourceSection(scheme, caps, loc),
                                  ),
                                  const SizedBox(height: AgcSpacing.lg),
                                  _buildSectionCard(
                                    scheme,
                                    icon: Icons.tune,
                                    accent: AgcPalette.flightControl,
                                    title: loc.rtkSectionAutoConfig,
                                    child:
                                        _buildAutoConfigSection(scheme, caps, loc),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: AgcSpacing.lg),
                          Expanded(
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildSectionCard(
                                    scheme,
                                    icon: Icons.monitor_heart,
                                    accent: AgcStatus.success,
                                    title: loc.rtkSectionStatusMonitor,
                                    child: _buildStatusSection(scheme, loc),
                                  ),
                                  const SizedBox(height: AgcSpacing.lg),
                                  _buildSectionCard(
                                    scheme,
                                    icon: Icons.place,
                                    accent: AgcPalette.mission,
                                    title: loc.rtkSectionBaseManagement,
                                    child: _buildBaseSection(scheme, loc),
                                  ),
                                  const SizedBox(height: AgcSpacing.lg),
                                  _buildSectionCard(
                                    scheme,
                                    icon: Icons.feedback,
                                    accent: AgcPalette.system,
                                    title: loc.rtkSectionExecutionFeedback,
                                    child: _buildFeedbackSection(scheme, loc),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    : SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildSectionCard(
                              scheme,
                              icon: Icons.settings_input_antenna,
                              accent: AgcPalette.connection,
                              title: loc.rtkSectionSourceInject,
                              trailing: (embedded || standalone)
                                  ? _sectionRefreshButton(scheme)
                                  : null,
                              child: _buildSourceSection(scheme, caps, loc),
                            ),
                            const SizedBox(height: AgcSpacing.md),
                            _buildSectionCard(
                              scheme,
                              icon: Icons.tune,
                              accent: AgcPalette.flightControl,
                              title: loc.rtkSectionAutoConfig,
                              child: _buildAutoConfigSection(scheme, caps, loc),
                            ),
                            const SizedBox(height: AgcSpacing.md),
                            _buildSectionCard(
                              scheme,
                              icon: Icons.monitor_heart,
                              accent: AgcStatus.success,
                              title: loc.rtkSectionStatusMonitor,
                              child: _buildStatusSection(scheme, loc),
                            ),
                            const SizedBox(height: AgcSpacing.md),
                            _buildSectionCard(
                              scheme,
                              icon: Icons.place,
                              accent: AgcPalette.mission,
                              title: loc.rtkSectionBaseManagement,
                              child: _buildBaseSection(scheme, loc),
                            ),
                            const SizedBox(height: AgcSpacing.md),
                            _buildSectionCard(
                              scheme,
                              icon: Icons.feedback,
                              accent: AgcPalette.system,
                              title: loc.rtkSectionExecutionFeedback,
                              child: _buildFeedbackSection(scheme, loc),
                            ),
                          ],
                        ),
                      ),
              ),
              const SizedBox(height: AgcSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed:
                          !rtkConnected || _controller.isRunning ? null : _onStart,
                      icon: const Icon(Icons.play_arrow, size: 18),
                      label: Text(loc.rtkNtripStart),
                    ),
                  ),
                  const SizedBox(width: AgcSpacing.md),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed:
                          _controller.isRunning ? () => _controller.stop() : null,
                      icon: const Icon(Icons.stop, size: 18),
                      label: Text(loc.rtkNtripStop),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );

    if (embedded || standalone) {
      return content;
    }
    return SizedBox.expand(
      child: AgcFlatPanel(radius: AgcRadius.lg, child: content),
    );
  }

  Widget _buildHeader(
    ColorScheme scheme,
    TelemetryProvider tel,
    RtkPlatformCapabilities caps,
    AppLocalizations loc, {
    required bool embedded,
    required bool standalone,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (!embedded && !standalone)
              IconButton(
                icon: Icon(Icons.arrow_back, color: scheme.onSurface),
                onPressed: widget.onBack,
              ),
            if (!standalone)
              Expanded(
                child: Text(
                  loc.rtkUnifiedInjectTitle,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: AgcType.subtitle,
                    fontWeight: AgcType.bold,
                  ),
                ),
              )
            else
              const Spacer(),
            IconButton(
              onPressed: _refreshPorts,
              icon: Icon(Icons.refresh, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        Text(
          loc.rtkPlatformTarget(
            caps.platformName,
            '${tel.missionTargetSystemId}',
            '${tel.missionTargetComponentId}',
          ),
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: AgcType.label,
          ),
        ),
        if (!caps.supportsSerial ||
            !caps.supportsAutoConfig ||
            !caps.supportsNtrip)
          Padding(
            padding: const EdgeInsets.only(top: AgcSpacing.sm),
            child: Text(
              loc.rtkCapabilitySummary(
                caps.supportsSerial
                    ? loc.rtkCapabilityAvailable
                    : loc.rtkCapabilityUnavailable,
                caps.supportsAutoConfig
                    ? loc.rtkCapabilityAvailable
                    : loc.rtkCapabilityUnavailable,
                caps.supportsNtrip
                    ? loc.rtkCapabilityAvailable
                    : loc.rtkCapabilityUnavailable,
              ),
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: AgcType.label,
              ),
            ),
          ),
      ],
    );
  }

  Widget _sectionRefreshButton(ColorScheme scheme) {
    final isZh = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');
    return IconButton(
      onPressed: _refreshPorts,
      icon: Icon(Icons.refresh, color: scheme.onSurfaceVariant, size: 20),
      tooltip: isZh ? AppText.tr('刷新串口列表', 'Refresh serial port list') : 'Refresh serial ports',
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
    );
  }

  Widget _buildSectionCard(
    ColorScheme scheme, {
    required IconData icon,
    required Color accent,
    required String title,
    required Widget child,
    Widget? trailing,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AgcSpacing.lg),
      decoration: AgcSurface.sectionCard(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                ),
                child: Icon(icon, size: 18, color: accent),
              ),
              const SizedBox(width: AgcSpacing.sm),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: AgcType.body,
                    fontWeight: AgcType.semibold,
                  ),
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
          const SizedBox(height: AgcSpacing.md),
          child,
        ],
      ),
    );
  }

  Widget _buildFeedbackSection(ColorScheme scheme, AppLocalizations loc) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasError = _controller.lastError != null;
    final hasWarn = !hasError &&
        (_controller.lastProfileFailures.isNotEmpty ||
            _controller.lastProfileActionHint != null);
    final hasInfo = !hasError && !hasWarn && _controller.lastProfileSummary != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasError || hasWarn || hasInfo)
          _feedbackBanner(
            scheme,
            icon: hasError
                ? Icons.error_outline
                : hasWarn
                    ? Icons.warning_amber_rounded
                    : Icons.check_circle_outline,
            color: hasError
                ? colorScheme.error
                : hasWarn
                    ? colorScheme.tertiary
                    : colorScheme.primary,
            text: hasError
                ? '${loc.rtkNtripError}: ${_controller.lastError}'
                : hasWarn
                    ? (_controller.lastProfileActionHint ??
                        (_controller.lastProfileSummary ??
                            loc.rtkFeedbackHasFailures))
                    : (_controller.lastProfileSummary ??
                        loc.rtkFeedbackAutoConfigSuccess),
          )
        else
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: AgcSpacing.md,
              vertical: AgcSpacing.lg,
            ),
            decoration: AgcSurface.inputCard(context),
            child: Text(
              _controller.isRunning
                  ? (Localizations.localeOf(context).languageCode
                          .toLowerCase()
                          .startsWith('zh')
                      ? AppText.ui('注入运行中，状态将在此显示')
                      : 'Injection running, status will appear here')
                  : (Localizations.localeOf(context).languageCode
                          .toLowerCase()
                          .startsWith('zh')
                      ? AppText.ui('暂无执行反馈')
                      : 'No execution feedback yet'),
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: AgcType.label,
              ),
            ),
          ),
        if (_controller.lastProfileSummary != null) ...[
          const SizedBox(height: 6),
          Text(
            loc.rtkFeedbackSummary(_controller.lastProfileSummary!),
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
        ],
        if (_controller.lastProfileActionHint != null) ...[
          const SizedBox(height: 6),
          Text(
            _controller.lastProfileActionHint!,
            style: TextStyle(color: colorScheme.tertiary, fontSize: AgcType.bodySmall),
          ),
        ],
        if (_controller.lastProfileFailures.isNotEmpty) ...[
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () async {
                final body = _controller.lastProfileFailures
                    .map((f) => '${f.commandLabel} | ${_reasonLabel(f.reason, loc)}'
                        '${f.message == null ? '' : ' | ${f.message}'}')
                    .join('\n');
                await Clipboard.setData(ClipboardData(text: body));
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(loc.rtkFailureCopied)),
                );
              },
              icon: const Icon(Icons.copy, size: 14),
              label: Text(loc.rtkCopyFailureDetail),
            ),
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(
              loc.rtkFailureDetailTitle(
                  '${_controller.lastProfileFailures.length}'),
              style: TextStyle(color: scheme.onSurface, fontSize: 13),
            ),
            children: _controller.lastProfileFailures
                .take(8)
                .map(
                  (f) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      f.commandLabel,
                      style: TextStyle(color: scheme.onSurface, fontSize: AgcType.bodySmall),
                    ),
                    subtitle: Text(
                      _reasonLabel(f.reason, loc) +
                          (f.message == null ? '' : ' · ${f.message}'),
                      style:
                          TextStyle(color: scheme.onSurfaceVariant, fontSize: 11),
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ],
    );
  }

  Widget _feedbackBanner(
    ColorScheme scheme, {
    required IconData icon,
    required Color color,
    required String text,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: scheme.onSurface, fontSize: AgcType.bodySmall),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSourceSection(
      ColorScheme scheme, RtkPlatformCapabilities caps, AppLocalizations loc) {
    final c = _controller.sourceConfig;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldRow(
          scheme,
          label: loc.rtkLabelDataSource,
          child: DropdownButtonFormField<RtkDataSourceType>(
            value: c.type,
            isDense: true,
            decoration: const InputDecoration(isDense: true),
            items: RtkDataSourceType.values
                .map((e) => DropdownMenuItem(value: e, child: Text(e.name)))
                .toList(),
            onChanged: (v) {
              if (v == null) return;
              _controller.updateSourceConfig(c.copyWith(type: v));
            },
          ),
        ),
        const SizedBox(height: 8),
        _fieldRow(
          scheme,
          label: loc.rtkLabelInjectMode,
          child: DropdownButtonFormField<RtkInjectMode>(
            value: _controller.injectMode,
            isDense: true,
            decoration: const InputDecoration(isDense: true),
            items: [
              DropdownMenuItem(
                  value: RtkInjectMode.gpsRtcmData,
                  child: Text(loc.rtkInjectGpsRtcmData)),
              DropdownMenuItem(
                  value: RtkInjectMode.gpsInjectData,
                  child: Text(loc.rtkInjectGpsInjectData)),
            ],
            onChanged: (v) {
              if (v != null) {
                _controller.setInjectMode(v);
              }
            },
          ),
        ),
        const SizedBox(height: 8),
        if (c.type == RtkDataSourceType.serial) ...[
          Builder(
            builder: (_) {
              final selectedPort = _serialPortCtrl.text.trim();
              final dropdownValue =
                  _serialPorts.contains(selectedPort) ? selectedPort : null;
              return _fieldRow(
                scheme,
                label: loc.portName,
                child: DropdownButtonFormField<String>(
                  value: dropdownValue,
                  isDense: true,
                  decoration: InputDecoration(
                    isDense: true,
                    helperText: _serialPorts.isNotEmpty
                        ? loc.rtkSerialPortsAvailable(_serialPorts.join(', '))
                        : loc.rtkSerialPortsUnavailable,
                    hintText: _serialPorts.isEmpty ? loc.noSerialDevicesFound : null,
                  ),
                  items: _serialPorts
                      .map(
                        (e) => DropdownMenuItem<String>(
                          value: e,
                          child: Text(e, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: caps.supportsSerial
                      ? (v) {
                          if (v == null) return;
                          setState(() {
                            _serialPortCtrl.text = v;
                          });
                        }
                      : null,
                ),
              );
            },
          ),
          const SizedBox(height: 6),
          _fieldRow(
            scheme,
            label: loc.baudRate,
            child: TextField(
              controller: _serialBaudCtrl,
              decoration: const InputDecoration(isDense: true),
              keyboardType: TextInputType.number,
              enabled: caps.supportsSerial,
            ),
          ),
        ] else if (c.type == RtkDataSourceType.ntrip) ...[
          _fieldRow(
            scheme,
            label: 'NTRIP URL',
            child: TextField(
              controller: _ntripCtrl,
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'http://user:pass@host:2101/mount',
              ),
              enabled: caps.supportsNtrip,
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(loc.rtkNtripV1),
            value: c.ntripV1,
            onChanged: caps.supportsNtrip
                ? (v) => _controller.updateSourceConfig(c.copyWith(ntripV1: v))
                : null,
          ),
        ] else ...[
          _fieldRow(
            scheme,
            label: loc.hostAddress,
            child: TextField(
              controller: _hostCtrl,
              decoration: const InputDecoration(isDense: true),
              enabled: c.type == RtkDataSourceType.tcpClient
                  ? caps.supportsTcp
                  : caps.supportsUdp,
            ),
          ),
          const SizedBox(height: 6),
          _fieldRow(
            scheme,
            label: loc.port(0),
            child: TextField(
              controller: _portCtrl,
              decoration: const InputDecoration(isDense: true),
              keyboardType: TextInputType.number,
              enabled: c.type == RtkDataSourceType.tcpClient
                  ? caps.supportsTcp
                  : caps.supportsUdp,
            ),
          ),
        ],
        const SizedBox(height: 8),
        _fieldRow(
          scheme,
          label: loc.rtkNtripGgaSource,
          child: DropdownButtonFormField<RtkGgaSource>(
            value: c.ggaSource,
            decoration: const InputDecoration(isDense: true),
            isDense: true,
            items: [
              DropdownMenuItem(
                  value: RtkGgaSource.missionPlanningHome,
                  child: Text(loc.rtkNtripGgaMissionHome)),
              DropdownMenuItem(
                  value: RtkGgaSource.telemetryHome,
                  child: Text(loc.rtkNtripGgaTelemetryHome)),
              DropdownMenuItem(
                  value: RtkGgaSource.manual, child: Text(loc.rtkNtripGgaManual)),
            ],
            onChanged: (v) {
              if (v != null) {
                _controller.updateSourceConfig(c.copyWith(ggaSource: v));
              }
            },
          ),
        ),
        if (c.ggaSource == RtkGgaSource.manual) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _manualLatCtrl,
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: loc.rtkNtripLat,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _manualLonCtrl,
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: loc.rtkNtripLon,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _manualAltCtrl,
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: loc.rtkNtripAltM,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildAutoConfigSection(
      ColorScheme scheme, RtkPlatformCapabilities caps, AppLocalizations loc) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(loc.rtkEnableReceiverAutoConfig),
          value: _controller.autoConfigEnabled,
          onChanged:
              caps.supportsAutoConfig ? _controller.setAutoConfigEnabled : null,
        ),
        _fieldRow(
          scheme,
          label: loc.receiverType,
          child: DropdownButtonFormField<RtkReceiverType>(
            value: _controller.receiverType,
            decoration: const InputDecoration(isDense: true),
            isDense: true,
            items: RtkReceiverType.values
                .map((e) => DropdownMenuItem(value: e, child: Text(e.name)))
                .toList(),
            onChanged: caps.supportsAutoConfig
                ? (v) => v == null ? null : _controller.setReceiverType(v)
                : null,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: _fieldRow(
                scheme,
                label: loc.rtkSurveyDurationSec,
                labelWidth: 72,
                child: TextField(
                  controller: _surveyDurCtrl,
                  decoration: const InputDecoration(
                    isDense: true,
                    suffixText: 's',
                  ),
                  keyboardType: TextInputType.number,
                  enabled: caps.supportsAutoConfig,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _fieldRow(
                scheme,
                label: loc.rtkSurveyAccuracyM,
                labelWidth: 72,
                child: TextField(
                  controller: _surveyAccCtrl,
                  decoration: const InputDecoration(
                    isDense: true,
                    suffixText: 'm',
                  ),
                  keyboardType: TextInputType.number,
                  enabled: caps.supportsAutoConfig,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: _fieldRow(
                scheme,
                label: loc.rtkAckRetry,
                labelWidth: 72,
                child: TextField(
                  controller: _ackRetryCtrl,
                  decoration: InputDecoration(
                    isDense: true,
                    suffixText: AppText.tr('次', 'times'),
                  ),
                  keyboardType: TextInputType.number,
                  enabled: caps.supportsAutoConfig,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _fieldRow(
                scheme,
                label: loc.rtkAckTimeoutMs,
                labelWidth: 72,
                child: TextField(
                  controller: _ackTimeoutCtrl,
                  decoration: const InputDecoration(
                    isDense: true,
                    suffixText: 'ms',
                  ),
                  keyboardType: TextInputType.number,
                  enabled: caps.supportsAutoConfig,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: caps.supportsAutoConfig
                    ? () async {
                        await _syncAutoConfigAdvanced();
                        await _controller.applyReceiverProfile(fixedBase: false);
                      }
                    : null,
                child: Text(loc.rtkApplySurveyInMode),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: caps.supportsAutoConfig
                    ? () async {
                        await _syncAutoConfigAdvanced();
                        await _controller.applyReceiverProfile(fixedBase: true);
                      }
                    : null,
                child: Text(loc.rtkApplyFixedBaseMode),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _fieldRow(
    ColorScheme scheme, {
    required String label,
    required Widget child,
    double labelWidth = 80,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: labelWidth,
          child: Text(
            label,
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: child),
      ],
    );
  }

  Widget _buildStatusSection(ColorScheme scheme, AppLocalizations loc) {
    final s = _controller.stats;
    final rtcmTypes = s.rtcmTypeCounts.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final firstTypes = rtcmTypes.take(12).map((e) => '${e.key}:${e.value}').join(' ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _metricTile(scheme, loc.rtkMetricInput, '${s.bpsIn} Bps'),
            _metricTile(scheme, loc.rtkMetricOutput, '${s.bpsOut} Bps'),
            _metricTile(scheme, loc.rtkMetricTotalIn, '${s.bytesFromSource}'),
            _metricTile(scheme, loc.rtkMetricTotalOut, '${s.bytesToVehicle}'),
            _metricTile(scheme, 'RTCM', '${s.rtcmFrames}'),
            _metricTile(scheme, 'UBX/SBP', '${s.ubxFrames}/${s.sbpFrames}'),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          loc.rtkRtcmTypes(firstTypes.isEmpty ? '-' : firstTypes),
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: AgcType.bodySmall),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _statusDot(scheme, 'GPS', _controller.gpsRtcmHealthy),
            _statusDot(scheme, 'GLONASS', _controller.glonassRtcmHealthy),
            _statusDot(scheme, 'Galileo', _controller.galileoRtcmHealthy),
            _statusDot(scheme, 'BeiDou', _controller.beidouRtcmHealthy),
            _statusDot(scheme, 'Base', _controller.baseRtcmHealthy),
          ],
        ),
      ],
    );
  }

  Widget _statusDot(ColorScheme scheme, String label, bool ok) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AgcSpacing.sm,
        vertical: AgcSpacing.xs,
      ),
      decoration: AgcSurface.inputCard(context, radius: AgcRadius.badge),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: ok ? AgcStatus.success : AgcStatus.danger,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: AgcSpacing.xs),
          Text(
            label,
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: AgcType.label,
            ),
          ),
        ],
      ),
    );
  }

  String _reasonLabel(
      ReceiverProfileFailureReason reason, AppLocalizations loc) {
    switch (reason) {
      case ReceiverProfileFailureReason.ackTimeout:
        return loc.rtkFailureAckTimeout;
      case ReceiverProfileFailureReason.ackNack:
        return loc.rtkFailureAckNack;
      case ReceiverProfileFailureReason.writeError:
        return loc.rtkFailureWriteError;
    }
  }

  Widget _buildBaseSection(ColorScheme scheme, AppLocalizations loc) {
    final current = _controller.currentBase;
    final keyword = _baseFilterCtrl.text.trim().toLowerCase();
    final list = _controller.basePositions
        .where((e) =>
            keyword.isEmpty ||
            e.name.toLowerCase().contains(keyword) ||
            e.lat.toStringAsFixed(6).contains(keyword) ||
            e.lon.toStringAsFixed(6).contains(keyword))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          current == null
              ? loc.rtkCurrentBaseNotSet
              : loc.rtkCurrentBaseValue(
                  current.name,
                  current.lat.toStringAsFixed(7),
                  current.lon.toStringAsFixed(7),
                  current.alt.toStringAsFixed(2),
                ),
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: AgcType.bodySmall),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: current == null
                    ? null
                    : () {
                        final name = 'Saved-${DateTime.now().millisecondsSinceEpoch}';
                        _controller.saveBasePosition(current.copyWith(name: name));
                      },
                child: Text(loc.rtkSaveCurrentBase),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: list.isEmpty
                    ? null
                    : () {
                        final jsonText = const JsonEncoder.withIndent('  ')
                            .convert(list.map((e) => e.toJson()).toList());
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(loc.rtkExportedCount('${list.length}'))),
                        );
                        debugPrint(jsonText);
                      },
                child: Text(loc.rtkExportListDebug),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _baseFilterCtrl,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.search, size: 16),
            labelText: loc.rtkSearchBaseLabel,
          ),
        ),
        if (list.isNotEmpty)
          ...list.map(
            (e) => ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(e.name, style: TextStyle(color: scheme.onSurface)),
              subtitle: Text(
                '${e.lat.toStringAsFixed(7)}, ${e.lon.toStringAsFixed(7)}, ${e.alt.toStringAsFixed(2)}m',
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: AgcType.bodySmall),
              ),
              trailing: Wrap(
                spacing: 6,
                children: [
                  TextButton(
                    onPressed: () => _controller.saveBasePosition(e),
                    child: Text(loc.rtkActionUse),
                  ),
                  TextButton(
                    onPressed: () => _controller.removeBasePosition(e.name),
                    child: Text(loc.delete),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _metricTile(ColorScheme scheme, String label, String value) {
    return Container(
      width: 116,
      padding: const EdgeInsets.symmetric(
        horizontal: AgcSpacing.sm + 2,
        vertical: AgcSpacing.sm,
      ),
      decoration: AgcSurface.inputCard(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: AgcType.caption,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: AgcType.body,
              fontWeight: AgcType.semibold,
            ),
          ),
        ],
      ),
    );
  }
}
