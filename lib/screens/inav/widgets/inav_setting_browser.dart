import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_theme.dart';
import '../../../providers/inav_settings_provider.dart';
import '../../../services/msp/msp_settings_models.dart';
import '../../../widgets/agc/agc.dart';
import '../../../theme/agc_tokens.dart';

typedef SettingFilter = bool Function(MspSettingInfo info, String query);

class InavSettingBrowser extends StatefulWidget {
  final String title;
  final String hint;
  final SettingFilter filter;

  const InavSettingBrowser({
    super.key,
    required this.title,
    required this.hint,
    required this.filter,
  });

  @override
  State<InavSettingBrowser> createState() => _InavSettingBrowserState();
}

class _InavSettingBrowserState extends State<InavSettingBrowser> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return Consumer<InavSettingsProvider>(
      builder: (context, p, _) {
        final settings =
            p.settings.where((s) => widget.filter(s, _query)).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ElevatedButton.icon(
                  onPressed: p.isLoadingCatalog
                      ? null
                      : () => p.loadCatalog(maxItems: 2000),
                  icon: const Icon(Icons.download, size: 16),
                  label: Text(l10n.inavSettingsLoadCatalog),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: p.isLoadingCatalog ? null : () => p.commit(),
                  icon: const Icon(Icons.save, size: 16),
                  label: Text(l10n.inavSettingsSaveEeprom),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: p.isLoadingCatalog ? null : () => p.reboot(),
                  icon: const Icon(Icons.restart_alt, size: 16),
                  label: Text(l10n.inavSettingsReboot),
                ),
                const Spacer(),
                SizedBox(
                  width: 360,
                  child: TextField(
                    controller: _search,
                    onChanged: (v) => setState(() => _query = v.trim()),
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon: const Icon(Icons.search),
                      hintText: widget.hint,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (p.isLoadingCatalog || p.catalogProgress > 0)
              LinearProgressIndicator(
                value: p.isLoadingCatalog
                    ? (p.catalogProgress == 0 ? null : p.catalogProgress)
                    : 1.0,
                minHeight: 6,
                color: AppTheme.accentColor,
                backgroundColor: glass.outlineVariant.withValues(alpha: 0.3),
              ),
            if (p.error != null) ...[
              const SizedBox(height: 8),
              Text(p.error!,
                  style: const TextStyle(
                      color: AppTheme.warningColor, fontSize: AgcType.bodySmall)),
            ],
            const SizedBox(height: 6),
            Text(widget.title,
                style: TextStyle(
                    color: glass.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Expanded(
              child: settings.isEmpty
                  ? Center(
                      child: Text(
                        p.isLoadingCatalog
                            ? l10n.inavSettingsLoading
                            : l10n.inavSettingsNoSearchMatch,
                        style: TextStyle(color: glass.onSurfaceVariant),
                      ),
                    )
                  : ListView.separated(
                      itemCount: settings.length,
                      separatorBuilder: (_, __) => Divider(
                          height: 1,
                          color: glass.outlineVariant.withValues(alpha: 0.25)),
                      itemBuilder: (context, idx) {
                        final s = settings[idx];
                        return ListTile(
                          dense: true,
                          title: Text(s.name,
                              style: TextStyle(
                                  color: glass.onSurface, fontSize: 13)),
                          subtitle: Text(
                              l10n.inavSettingsRowMeta(
                                  '${s.index}', '${s.pgId}', s.type.name),
                              style: TextStyle(
                                  color: glass.onSurfaceVariant, fontSize: 11)),
                          trailing: const Icon(Icons.edit),
                          onTap: () => _openEditor(context, s),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openEditor(BuildContext context, MspSettingInfo info) async {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final provider = context.read<InavSettingsProvider>();
    dynamic current;
    String? error;
    try {
      current = await provider.readValue(info);
    } catch (e) {
      error = e.toString();
    }
    if (!context.mounted) return;

    await showAgcCenterSheet(
      context: context,
      backgroundTransparent: true,
      builder: (ctx) {
        return AgcFlatContainer(
          borderRadius: BorderRadius.circular(AgcRadius.md),
          backgroundColor: glass.surface,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: _SettingEditor(
              info: info,
              initialValue: current,
              error: error,
              onSave: (value) async => provider.writeValue(info, value),
            ),
          ),
        );
      },
    );
  }
}

class _SettingEditor extends StatefulWidget {
  final MspSettingInfo info;
  final dynamic initialValue;
  final String? error;
  final Future<void> Function(dynamic value) onSave;

  const _SettingEditor({
    required this.info,
    required this.initialValue,
    required this.error,
    required this.onSave,
  });

  @override
  State<_SettingEditor> createState() => _SettingEditorState();
}

class _SettingEditorState extends State<_SettingEditor> {
  late final TextEditingController _text =
      TextEditingController(text: widget.initialValue?.toString() ?? '');
  dynamic _value;
  bool _saving = false;
  String? _localError;

  @override
  void initState() {
    super.initState();
    _value = widget.initialValue;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.info.name,
                style: TextStyle(
                    color: glass.onSurface,
                    fontSize: 15,
                    fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              onPressed: _saving ? null : () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          AppLocalizations.of(context)!.inavSettingsEditorMeta(
            widget.info.type.name,
            '${widget.info.min}',
            '${widget.info.max}',
            '${widget.info.index}',
          ),
          style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
        ),
        const SizedBox(height: 6),
        if (widget.error != null)
          Text(widget.error!,
              style:
                  const TextStyle(color: AppTheme.warningColor, fontSize: AgcType.bodySmall)),
        if (_localError != null)
          Text(_localError!,
              style:
                  const TextStyle(color: AppTheme.warningColor, fontSize: AgcType.bodySmall)),
        const SizedBox(height: 8),
        _buildEditor(),
        const SizedBox(height: 8),
        Row(
          children: [
            const Spacer(),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(AppLocalizations.of(context)!.inavSettingsEditorWrite),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEditor() {
    final l10n = AppLocalizations.of(context)!;
    if (widget.info.isLookup) {
      final values = widget.info.lookupValues!;
      final current =
          (_value is String) ? _value as String : (_value?.toString() ?? '');
      final selected = values.contains(current)
          ? current
          : (values.isNotEmpty ? values.first : null);
      return DropdownButtonFormField<String>(
        value: selected,
        dropdownColor: AppTheme.dropdownMenuBackground(context),
        items: values
            .map((v) => DropdownMenuItem(value: v, child: Text(v)))
            .toList(),
        onChanged: (v) => setState(() => _value = v),
        decoration: InputDecoration(
            border: const OutlineInputBorder(),
            labelText: l10n.inavSettingsEditorSelect),
      );
    }

    return TextField(
      controller: _text,
      decoration: InputDecoration(
          border: const OutlineInputBorder(),
          labelText: l10n.inavSettingsEditorValue),
      keyboardType: (widget.info.type == MspSettingType.string)
          ? TextInputType.text
          : const TextInputType.numberWithOptions(decimal: true, signed: true),
    );
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _localError = null;
    });

    try {
      dynamic out = _value;
      if (!widget.info.isLookup) {
        if (widget.info.type == MspSettingType.string) {
          out = _text.text;
        } else if (widget.info.type == MspSettingType.float32) {
          out = double.tryParse(_text.text.trim());
          if (out == null)
            throw Exception(
                AppLocalizations.of(context)!.inavSettingsEnterValidDecimal);
        } else {
          out = int.tryParse(_text.text.trim());
          if (out == null)
            throw Exception(
                AppLocalizations.of(context)!.inavSettingsEnterValidInteger);
        }
      }

      await widget.onSave(out);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      setState(() => _localError = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
