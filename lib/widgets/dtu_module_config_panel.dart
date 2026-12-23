import 'dart:async';

import 'package:flutter/material.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../theme/agc_tokens.dart';
import '../providers/dtu_tracking_provider.dart';
import '../services/dtu_cloud_api_service.dart';
import '../utils/dtu_link_health.dart';
import '../utils/dtu_cloud_error_localization.dart';
import '../utils/app_text.dart';

/// 银尔达 MG100 定位器化模块面板（60s 自动刷新）。
class DtuModuleConfigPanel extends StatefulWidget {
  final String imei;
  final DtuImeiBinding? binding;
  final bool compact;
  final bool bareLayout;

  const DtuModuleConfigPanel({
    super.key,
    required this.imei,
    this.binding,
    this.compact = false,
    this.bareLayout = false,
  });

  @override
  State<DtuModuleConfigPanel> createState() => _DtuModuleConfigPanelState();
}

class _DtuModuleConfigPanelState extends State<DtuModuleConfigPanel> {
  final DtuCloudApiService _api = DtuCloudApiService();
  late final TextEditingController _getCmdController;
  late final TextEditingController _setCmdController;

  DtuModuleTelemetry? _telemetry;
  DtuImeiStatus? _status;
  bool _loading = false;
  bool _modulePolling = false;
  String? _cmdResult;
  DateTime? _lastRefreshAt;
  Timer? _autoRefreshTimer;
  Timer? _initialTelemetryPollTimer;
  bool _refreshingCached = false;
  bool _pollingTelemetryRequest = false;
  bool _advancedExpanded = false;

  /// 命令失败后强制显示管理通道不可用，直到下次成功 refresh/status。
  bool? _mgmtReadyOverride;

  static const _rebootCmd = 'config,set,reboot';

  int _commandTimeoutMs(String cmd) {
    final lower = cmd.trim().toLowerCase();
    if (lower.startsWith('config,get,vbat') ||
        lower.startsWith('rrpc,getvbatt')) {
      return 15000;
    }
    if (lower.startsWith('config,set,') || lower.startsWith('config,get,')) {
      return 12000;
    }
    if (lower.startsWith('rrpc,reboot') || lower == 'config,set,reboot') {
      return 30000;
    }
    return 12000;
  }

  @override
  void initState() {
    super.initState();
    _api.init();
    _getCmdController = TextEditingController(text: 'config,get,vbat');
    _setCmdController = TextEditingController();
    _seedFromTrackingProvider();
    unawaited(_refreshAll(silent: true));
    _initialTelemetryPollTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) unawaited(_pollModuleTelemetry());
    });
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted) unawaited(_refreshAll(silent: true));
    });
  }

  void _seedFromTrackingProvider() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final p = context.read<DtuTrackingProvider>();
      if (p.selectedImei != widget.imei) return;
      final cached = p.moduleTelemetry;
      if (cached == null) return;
      setState(() => _telemetry = cached);
    });
  }

  /// 云服缓存（毫秒级）：状态 + 最近遥测。
  Future<void> _refreshCached({bool showSpinner = false}) async {
    if (widget.imei.length != 15) return;
    if (_refreshingCached) return;
    _refreshingCached = true;
    if (showSpinner && mounted) setState(() => _loading = true);
    try {
      final results = await Future.wait([
        _api.getTelemetry(widget.imei, refresh: false),
        _api.getStatus(widget.imei),
      ]);
      if (!mounted) return;
      setState(() {
        _telemetry = results[0] as DtuModuleTelemetry;
        _status = results[1] as DtuImeiStatus;
        _lastRefreshAt = DateTime.now();
        if (_status?.mgmtReady == true && _telemetry?.mgmtReady == true) {
          _mgmtReadyOverride = null;
        }
      });
    } catch (e) {
      if (!mounted || !showSpinner) return;
      _showError(_formatError(e));
    } finally {
      _refreshingCached = false;
      if (mounted && showSpinner) setState(() => _loading = false);
    }
  }

  /// 向模块实时拉 CSQ/VBAT（`refresh=1`，可能数十秒；后台执行）。
  Future<void> _pollModuleTelemetry() async {
    if (widget.imei.length != 15) return;
    if (_pollingTelemetryRequest) return;
    _pollingTelemetryRequest = true;
    if (mounted) setState(() => _modulePolling = true);
    try {
      final fresh = await _api.getTelemetry(widget.imei, refresh: true);
      if (!mounted) return;
      setState(() {
        _telemetry = fresh;
        _lastRefreshAt = DateTime.now();
        if (fresh.mgmtReady == true) {
          _mgmtReadyOverride = null;
        }
      });
    } catch (_) {
      // 保留缓存数据即可
    } finally {
      _pollingTelemetryRequest = false;
      if (mounted) setState(() => _modulePolling = false);
    }
  }

  Future<void> _refreshAll({bool silent = false}) async {
    await _refreshCached(showSpinner: !silent);
    if (!silent) {
      unawaited(_pollModuleTelemetry());
    }
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    _initialTelemetryPollTimer?.cancel();
    _getCmdController.dispose();
    _setCmdController.dispose();
    super.dispose();
  }

  String _formatError(Object e) {
    return localizeDtuCloudError(AppLocalizations.of(context)!, e);
  }

  bool? _resolveMgmtReady({
    DtuModuleTelemetry? telemetry,
    DtuImeiStatus? status,
    DtuImeiBinding? binding,
  }) {
    if (_mgmtReadyOverride == false) return false;
    if (_modulePolling) return false;
    final fromStatus = status?.mgmtReady;
    final fromTelemetry = telemetry?.mgmtReady;
    if (fromStatus == false || fromTelemetry == false) return false;
    // /status 每次 ResyncMgmtForDTU，优先于 telemetry 缓存
    if (fromStatus == true) {
      return fromTelemetry == false ? false : true;
    }
    return fromTelemetry ?? binding?.mgmtReady;
  }

  Future<void> _waitForModulePolling() async {
    while (_modulePolling && mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  void _markMgmtUnavailableFromError(Object e) {
    if (e is! DtuCloudApiException) return;
    final code = e.code?.toUpperCase();
    if (code == 'MGMT_OFFLINE' ||
        code == 'MGMT_BUSY' ||
        code == 'UNAVAILABLE' ||
        code == 'TIMEOUT') {
      _mgmtReadyOverride = false;
    }
  }

  bool _mgmtCommandsReady({
    required bool mgmtOnline,
    required bool dtuOnline,
    required bool dtuStale,
    DtuModuleTelemetry? telemetry,
    DtuImeiStatus? status,
    DtuImeiBinding? binding,
  }) {
    return DtuLinkHealth.mgmtCommandsLikelyReady(
      mgmtReady: _resolveMgmtReady(
        telemetry: telemetry,
        status: status,
        binding: binding,
      ),
      mgmtOnline: mgmtOnline,
      dtuOnline: dtuOnline,
      dtuStale: dtuStale,
    );
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _showSuccess(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _runGet(String cmd) async {
    final trimmed = cmd.trim();
    if (trimmed.isEmpty) return;
    setState(() => _loading = true);
    try {
      final result = await _api.sendCommand(
        widget.imei,
        trimmed,
        timeoutMs: _commandTimeoutMs(trimmed),
      );
      if (!mounted) return;
      setState(() => _cmdResult = result.raw);
      if (trimmed.startsWith('config,get,')) {
        unawaited(_refreshAll(silent: true));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _cmdResult = _formatError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _runSet(String cmd) async {
    final trimmed = cmd.trim();
    if (trimmed.isEmpty) return false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppText.tr('发送设置命令', 'Send settings command')),
        content: Text(AppText.tr('确认向 DTU 模块发送 AT 设置？', 'Send the AT settings to the DTU module?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppText.tr('取消', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppText.tr('确认', 'Confirm')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return false;

    setState(() => _loading = true);
    try {
      final result = await _api.sendCommand(
        widget.imei,
        trimmed,
        timeoutMs: _commandTimeoutMs(trimmed),
      );
      if (!mounted) return false;
      setState(() => _cmdResult = result.raw);
      if (!result.ok) {
        _showError(result.raw.isNotEmpty ? result.raw : AppText.ui('命令未成功'));
        return false;
      }
      _showSuccess(AppText.ui('设置命令已发送'));
      return true;
    } catch (e) {
      if (!mounted) return false;
      _showError(_formatError(e));
      setState(() => _cmdResult = _formatError(e));
      return false;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _rebootModule() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppText.tr('远程重启 DTU', 'Remotely reboot DTU')),
        content: Text(AppText.tr('确认通过云端重启该 DTU 模块？', 'Reboot this DTU module from the cloud?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppText.tr('取消', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppText.tr('确认', 'Confirm')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _loading = true);
    try {
      await _waitForModulePolling();
      await _refreshCached(showSpinner: false);
      if (!mounted) return;

      final l10n = AppLocalizations.of(context)!;
      final s = _status ?? DtuImeiStatus(imei: widget.imei);
      final dtuOn = s.dtuOnline || (widget.binding?.dtuOnline ?? false);
      final mgmtOn = _telemetry?.mgmtOnline ??
          s.mgmtOnline ??
          widget.binding?.mgmtOnline ??
          false;
      if (!_mgmtCommandsReady(
        mgmtOnline: mgmtOn,
        dtuOnline: dtuOn,
        dtuStale: s.dtuStale,
        telemetry: _telemetry,
        status: s,
        binding: widget.binding,
      )) {
        _showError(l10n.dtuModuleMgmtOfflineHint);
        return;
      }

      final result = await _api.sendCommand(
        widget.imei,
        _rebootCmd,
        timeoutMs: 30000,
      );
      if (!mounted) return;
      setState(() => _cmdResult = result.raw);
      if (!result.ok) {
        _showError(result.raw.isNotEmpty ? result.raw : AppText.ui('重启未成功'));
        return;
      }
      _showSuccess(AppText.ui('模块正在重启，约 30 秒后管理通道将恢复'));
    } catch (e) {
      if (!mounted) return;
      _markMgmtUnavailableFromError(e);
      _showError(_formatError(e));
      setState(() => _cmdResult = _formatError(e));
      unawaited(_refreshCached(showSpinner: false));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// MG100 单节锂电约 3.3V–4.2V 映射为 0–100%。
  int _vbatPercent(int mv) {
    const minMv = 3300;
    const maxMv = 4200;
    final pct = (mv - minMv) * 100 / (maxMv - minMv);
    return pct.round().clamp(0, 100);
  }

  Widget _row(
    String label,
    String value, {
    required Color labelColor,
    required Color valueColor,
    Color? subtitleColor,
    String? subtitle,
  }) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: widget.compact ? 1 : 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: widget.compact ? 72 : 92,
            child: Text(
              label,
              style: TextStyle(
                color: labelColor,
                fontSize: widget.compact ? 10 : 12,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    color: valueColor,
                    fontSize: widget.compact ? 10 : 12,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: subtitleColor ?? labelColor,
                      fontSize: widget.compact ? 9 : 10,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    final scheme = Theme.of(context).colorScheme;
    final compact = widget.compact;
    final bare = widget.bareLayout;
    final labelColor = bare
        ? AgcSurface.textSecondary(context)
        : (compact ? scheme.onSurfaceVariant : glass.textSecondary);
    final valueColor = bare
        ? AgcSurface.textPrimary(context)
        : (compact ? scheme.onSurface : glass.textPrimary);
    final sectionColor = bare
        ? AgcSurface.textPrimary(context)
        : (compact ? scheme.onSurface : glass.textPrimary);
    final hintColor = bare
        ? AgcSurface.textTertiary(context)
        : (compact ? scheme.onSurfaceVariant : glass.textSecondary);
    final borderColor = bare
        ? AgcSurface.line(context)
        : (compact
            ? scheme.outlineVariant.withValues(alpha: 0.45)
            : glass.panelBorder.withValues(alpha: 0.3));
    final fieldFill = bare
        ? AgcSurface.carbon(context)
        : (compact
            ? scheme.surfaceContainerHighest.withValues(alpha: 0.5)
            : glass.panelBackground);
    final iconColor = bare
        ? AgcSurface.textSecondary(context)
        : (compact ? scheme.onSurfaceVariant : glass.iconColor);
    final t = _telemetry;
    final s = _status ?? DtuImeiStatus(imei: widget.imei);
    final binding = widget.binding;

    final dtuOn = s.dtuOnline || (binding?.dtuOnline ?? false);
    final mgmtReported =
        t?.mgmtOnline ?? s.mgmtOnline ?? binding?.mgmtOnline ?? false;
    final mgmtReady = _mgmtCommandsReady(
      mgmtOnline: mgmtReported,
      dtuOnline: dtuOn,
      dtuStale: s.dtuStale,
      telemetry: t,
      status: s,
      binding: binding,
    );
    // 高级命令仍需管理通道就绪；但用户可见的「在线/重启」只按在线状态判断，不再暴露管理通道概念。
    final canWrite = mgmtReady && !_loading && !_modulePolling;
    final canReboot = dtuOn && !_loading && !_modulePolling;

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!bare)
          Row(
            children: [
              Expanded(
                child: Text(
                  AppText.ui('DTU 模块状态 (4G)'),
                  style: TextStyle(
                    color: sectionColor,
                    fontSize: compact ? 11 : 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 12),
                  textStyle: TextStyle(fontSize: compact ? 10 : 14),
                  foregroundColor: compact ? scheme.primary : null,
                ),
                onPressed:
                    (_loading || _modulePolling) ? null : () => _refreshAll(),
                icon: (_loading || _modulePolling)
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: iconColor,
                        ),
                      )
                    : Icon(Icons.refresh,
                        size: compact ? 14 : 16, color: iconColor),
                label: Text(_modulePolling && !_loading ? AppText.tr('刷新中…', 'Refreshing…') : AppText.tr('刷新', 'Refresh')),
              ),
            ],
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AgcSpacing.lg,
              AgcSpacing.sm,
              AgcSpacing.lg,
              0,
            ),
            child: Row(
              children: [
                const Expanded(
                  child: SizedBox.shrink(),
                ),
                TextButton.icon(
                  onPressed:
                      (_loading || _modulePolling) ? null : () => _refreshAll(),
                  icon: (_loading || _modulePolling)
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh, size: 16),
                  label: Text(_modulePolling && !_loading ? AppText.tr('刷新中…', 'Refreshing…') : AppText.tr('刷新', 'Refresh')),
                ),
              ],
            ),
          ),
        if (_lastRefreshAt != null)
          Text(
            '${AppText.ui('最后刷新: ')}${_lastRefreshAt!.toLocal().toString().substring(0, 19)}',
            style: TextStyle(color: hintColor, fontSize: compact ? 9 : 11),
          ),
        if (s.lastSeenAt != null)
          Text(
            '${AppText.ui('最后在线: ')}${s.lastSeenAt!.toLocal().toString().substring(0, 19)}',
            style: TextStyle(color: hintColor, fontSize: compact ? 9 : 11),
          ),
        SizedBox(height: compact ? 4 : 6),
        _row(
          AppText.ui('在线状态'),
          dtuOn ? '在线' : AppText.ui('离线'),
          labelColor: labelColor,
          valueColor: valueColor,
        ),
        if (s.gpsStale == true)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              AppText.ui('GPS 位置已过期'),
              style: TextStyle(
                color: Colors.orange.shade800,
                fontSize: compact ? 9 : 11,
              ),
            ),
          ),
        _row(
          AppText.ui('信号 CSQ'),
          t?.csq?.toString() ?? AppText.ui('无数据'),
          labelColor: labelColor,
          valueColor: valueColor,
        ),
        if (t?.vbatMv != null)
          _row(
            AppText.ui('电池电压'),
            '${_vbatPercent(t!.vbatMv!)}% (${(t.vbatMv! / 1000).toStringAsFixed(2)}V)',
            labelColor: labelColor,
            valueColor: valueColor,
            subtitle: '${t.vbatMv} mV',
            subtitleColor: hintColor,
          )
        else
          _row(
            AppText.ui('电池电压'),
            AppText.ui('无数据'),
            labelColor: labelColor,
            valueColor: valueColor,
          ),
        if (t?.iccid.isNotEmpty == true)
          _row(
            'ICCID',
            t!.iccid,
            labelColor: labelColor,
            valueColor: valueColor,
          ),
        _row(
          'IMEI',
          widget.imei,
          labelColor: labelColor,
          valueColor: valueColor,
        ),
        if (s.lat != null && s.lon != null)
          _row(
            AppText.ui('GPS 位置'),
            '${s.lat!.toStringAsFixed(6)}, ${s.lon!.toStringAsFixed(6)}',
            labelColor: labelColor,
            valueColor: valueColor,
          ),
        SizedBox(height: compact ? 6 : 8),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 10 : 16,
              vertical: compact ? 4 : 8,
            ),
            textStyle: TextStyle(fontSize: compact ? 10 : 14),
          ),
          onPressed: canReboot ? _rebootModule : null,
          icon: Icon(Icons.restart_alt, size: compact ? 16 : 18),
          label: Text(AppText.tr('远程重启模块', 'Remotely reboot module')),
        ),
        if (_modulePolling)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              AppText.ui('正在向模块拉取 CSQ/电压，请稍候再下发命令'),
              style: TextStyle(
                color: Colors.orange.shade800,
                fontSize: compact ? 9 : 11,
              ),
            ),
          ),
        SizedBox(height: compact ? 6 : 8),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          title: Text(
            AppText.ui('高级命令 (AT)'),
            style: TextStyle(color: hintColor, fontSize: compact ? 10 : 12),
          ),
          initiallyExpanded: _advancedExpanded,
          onExpansionChanged: (v) => setState(() => _advancedExpanded = v),
          children: [
            TextField(
              style: TextStyle(color: valueColor, fontSize: compact ? 11 : 13),
              decoration: InputDecoration(
                hintText: AppText.tr('输入 AT 查询命令，如 ATI', 'Enter an AT query command, e.g. ATI'),
                filled: true,
                fillColor: fieldFill,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(compact ? 6 : 8),
                ),
                isDense: true,
              ),
              controller: _getCmdController,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed:
                    _loading ? null : () => _runGet(_getCmdController.text),
                child: Text(AppText.tr('发送查询', 'Send query')),
              ),
            ),
            TextField(
              style: TextStyle(color: valueColor, fontSize: compact ? 11 : 13),
              decoration: InputDecoration(
                hintText: AppText.tr('输入 AT 设置命令，如 AT+XXX=1', 'Enter an AT settings command, e.g. AT+XXX=1'),
                filled: true,
                fillColor: fieldFill,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(compact ? 6 : 8),
                ),
                isDense: true,
              ),
              controller: _setCmdController,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed:
                    canWrite ? () => _runSet(_setCmdController.text) : null,
                child: Text(AppText.tr('发送设置', 'Send settings')),
              ),
            ),
          ],
        ),
        if (_cmdResult != null && _cmdResult!.isNotEmpty) ...[
          SizedBox(height: compact ? 6 : 8),
          Text(
            AppText.ui('命令结果'),
            style: TextStyle(color: hintColor, fontSize: compact ? 10 : 12),
          ),
          SelectableText(
            _cmdResult!,
            style: TextStyle(color: valueColor, fontSize: compact ? 10 : 11),
          ),
        ],
      ],
    );

    if (bare) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: AgcSpacing.lg),
        child: body,
      );
    }

    return Container(
      padding: EdgeInsets.all(compact ? 8 : 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(compact ? 6 : 8),
        border: Border.all(color: borderColor),
      ),
      child: body,
    );
  }
}
