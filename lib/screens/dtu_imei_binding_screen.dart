import 'dart:async';

import 'package:flutter/material.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/dtu_cloud_api_service.dart';
import '../theme/agc_tokens.dart';
import '../utils/dtu_cloud_error_localization.dart';
import '../widgets/dtu_module_config_panel.dart';
import '../widgets/agc/agc.dart';
import '../utils/app_text.dart';

class DtuImeiBindingScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final bool embedded;

  const DtuImeiBindingScreen({
    super.key,
    this.onBack,
    this.embedded = false,
  });

  @override
  State<DtuImeiBindingScreen> createState() => _DtuImeiBindingScreenState();
}

class _DtuImeiBindingScreenState extends State<DtuImeiBindingScreen> {
  final DtuCloudApiService _api = DtuCloudApiService();
  List<DtuImeiBinding> _items = [];
  bool _loading = true;
  String? _error;
  String? _expandedImei;
  Timer? _autoRefreshTimer;
  bool _reloading = false;

  @override
  void initState() {
    super.initState();
    _api.init();
    unawaited(_reload());
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && !_loading && !_reloading) {
        unawaited(_reload(silent: true));
      }
    });
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _reload({bool silent = false}) async {
    if (_reloading) return;
    _reloading = true;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final list = await _api.listBindings();
      if (mounted) {
        setState(() {
          _items = list;
          _loading = false;
          if (_expandedImei != null &&
              !list.any((b) => b.imei == _expandedImei)) {
            _expandedImei = null;
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          if (!silent) _error = _formatError(e);
          _loading = false;
        });
      }
    } finally {
      _reloading = false;
    }
  }

  String _formatError(Object e) {
    return localizeDtuCloudError(AppLocalizations.of(context)!, e);
  }

  Future<void> _showAddDialog() async {
    final l10n = AppLocalizations.of(context)!;
    final imeiCtrl = TextEditingController();
    final aliasCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(l10n.dtuImeiAdd),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: imeiCtrl,
                keyboardType: TextInputType.number,
                maxLength: 15,
                decoration: InputDecoration(
                  labelText: l10n.dtuImeiInputHint,
                  counterText: '',
                ),
              ),
              TextField(
                controller: aliasCtrl,
                decoration: InputDecoration(labelText: l10n.dtuImeiAlias),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.confirm),
            ),
          ],
        );
      },
    );
    if (ok != true || !mounted) return;
    try {
      final auth = context.read<AuthProvider>();
      await _api.bindImei(
        imeiCtrl.text,
        alias: aliasCtrl.text,
        nickname: auth.nickname ?? '',
        avatarUrl: auth.avatarUrl ?? '',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.dtuImeiBindSuccess)),
        );
        await _reload();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('${l10n.dtuImeiBindFailed}: ${_formatError(e)}')),
        );
      }
    }
  }

  Future<void> _unbind(DtuImeiBinding item) async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(l10n.dtuImeiUnbindConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _api.unbindImei(item.imei);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.dtuImeiUnbindSuccess)),
        );
        await _reload();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_formatError(e))),
        );
      }
    }
  }

  String _onlineSummary(DtuImeiBinding item, AppLocalizations l10n) {
    // 仅向用户展示在线/离线，不再区分管理通道等复杂状态。
    final parts = <String>[item.dtuOnline ? '在线' : AppText.ui('离线')];
    if (item.lastSeenAt != null) {
      final seen = item.lastSeenAt!.toLocal().toString().substring(0, 16);
      parts.add('${AppText.ui('最后活动 ')}${seen}');
    }
    return parts.join(' · ');
  }

  Color _dtuStatusColor(BuildContext context, DtuImeiBinding item) {
    if (item.dtuStale) return AgcStatus.warning;
    if (item.dtuOnline) return AgcStatus.success;
    return AgcSurface.textSecondary(context);
  }

  List<Widget> _headerActions({bool compact = false}) {
    final l10n = AppLocalizations.of(context)!;
    final iconSize = compact ? 20.0 : 24.0;
    return [
      IconButton(
        icon: Icon(Icons.add, size: iconSize),
        tooltip: l10n.dtuImeiAdd,
        onPressed: _showAddDialog,
      ),
      IconButton(
        icon: Icon(Icons.refresh, size: iconSize),
        onPressed: _loading ? null : () => _reload(),
      ),
    ];
  }

  void _toggleExpanded(String imei) {
    setState(() {
      _expandedImei = _expandedImei == imei ? null : imei;
    });
  }

  Widget _buildBindingRow(
    BuildContext context,
    DtuImeiBinding item,
    AppLocalizations l10n,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final expanded = _expandedImei == item.imei;
    final compact = widget.embedded;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _toggleExpanded(item.imei),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? AgcSpacing.sm : AgcSpacing.lg,
                vertical: compact ? AgcSpacing.sm : AgcSpacing.md,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: compact ? 32 : 40,
                    height: compact ? 32 : 40,
                    decoration: BoxDecoration(
                      color: AgcPalette.badgeBackground(AgcPalette.mission),
                      borderRadius: BorderRadius.circular(AgcRadius.badge),
                      border: Border.all(
                        color: AgcPalette.mission.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Icon(
                      Icons.sim_card_outlined,
                      size: compact ? 16 : 20,
                      color: AgcPalette.mission,
                    ),
                  ),
                  SizedBox(width: compact ? AgcSpacing.sm : AgcSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.displayName,
                          style:
                              Theme.of(context).textTheme.bodyLarge?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: scheme.onSurface,
                                  ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _onlineSummary(item, l10n),
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: _dtuStatusColor(context, item),
                                    height: 1.35,
                                  ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: BoxConstraints(
                      minWidth: compact ? 28 : 36,
                      minHeight: compact ? 28 : 36,
                    ),
                    icon: Icon(
                      expanded ? Icons.expand_less : Icons.expand_more,
                      color: scheme.onSurfaceVariant,
                      size: compact ? 20 : 24,
                    ),
                    tooltip: l10n.dtuModuleTapToExpand,
                    onPressed: () => _toggleExpanded(item.imei),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: BoxConstraints(
                      minWidth: compact ? 28 : 36,
                      minHeight: compact ? 28 : 36,
                    ),
                    icon: Icon(
                      Icons.delete_outline,
                      color: scheme.error,
                      size: compact ? 20 : 24,
                    ),
                    onPressed: () => _unbind(item),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (expanded)
          DtuModuleConfigPanel(
            key: ValueKey(item.imei),
            imei: item.imei,
            binding: item,
            compact: compact,
          ),
      ],
    );
  }

  Widget _buildBody(BuildContext context, AppLocalizations l10n) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }

    if (_error != null) {
      return AgcEmptyState(
        icon: Icons.cloud_off_outlined,
        title: l10n.dtuImeiBindingTitle,
        message: _error,
        actionLabel: l10n.retry,
        onAction: _reload,
      );
    }

    if (_items.isEmpty) {
      return AgcEmptyState(
        icon: Icons.sim_card_outlined,
        title: l10n.dtuCloudNoBinding,
        actionLabel: l10n.dtuImeiAdd,
        onAction: _showAddDialog,
      );
    }

    final sectionTitle = Localizations.localeOf(context)
            .languageCode
            .toLowerCase()
            .startsWith('zh')
        ? AppText.ui('已绑定设备')
        : 'Bound devices';

    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          widget.embedded ? AgcSpacing.xs : 0,
          widget.embedded ? AgcSpacing.xs : AgcSpacing.sm,
          widget.embedded ? AgcSpacing.xs : 0,
          AgcSpacing.lg,
        ),
        children: [
          AgcSettingsSection(
            title: sectionTitle,
            accentColor: AgcPalette.mission,
            subtitle: '${_items.length}',
            children: [
              for (final item in _items) _buildBindingRow(context, item, l10n),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final body = _buildBody(context, l10n);

    if (widget.embedded) {
      return Column(
        children: [
          Padding(
            padding:
                const EdgeInsets.fromLTRB(AgcSpacing.xs, 0, AgcSpacing.xs, 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: _headerActions(compact: true),
            ),
          ),
          Expanded(child: body),
        ],
      );
    }

    return AgcPageScaffold(
      title: l10n.dtuImeiBindingTitle,
      onBack: widget.onBack,
      accentColor: AgcPalette.mission,
      actions: _headerActions(),
      body: body,
    );
  }
}
