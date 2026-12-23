import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_theme.dart';
import '../../../providers/inav_settings_provider.dart';
import '../../../services/msp/msp_settings_models.dart';
import '../../../widgets/agc/agc_center_sheet.dart';
import 'inav_web_widgets.dart';
import '../../../utils/app_text.dart';
import '../../../theme/agc_tokens.dart';

String _swText(BuildContext context, {required String zh, required String en}) {
  final isZh =
      Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
  return isZh ? zh : en;
}

typedef InavSettingFilter = bool Function(MspSettingInfo info, String query);

/// INAV Web 风格的参数浏览页（用于 Outputs / PID / OSD / LED 等）。
///
/// - 页头：加载/保存/重启 + 搜索
/// - 内容：参数列表（点击打开编辑弹层）
/// - 仅做“看起来像 INAV”的布局与交互骨架；不强制全项目统一
class InavWebSettingBrowser extends StatefulWidget {
  final String title;
  final String hint;
  final InavSettingFilter filter;

  const InavWebSettingBrowser({
    super.key,
    required this.title,
    required this.hint,
    required this.filter,
  });

  @override
  State<InavWebSettingBrowser> createState() => _InavWebSettingBrowserState();
}

class _InavWebSettingBrowserState extends State<InavWebSettingBrowser> {
  final TextEditingController _search = TextEditingController();
  String _query = '';
  bool _working = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<InavSettingsProvider>(
      builder: (context, p, _) {
        final settings =
            p.settings.where((s) => widget.filter(s, _query)).toList();

        final actions = <Widget>[
          InavWebOutlinedButton(
            label: AppText.tr('加载参数', 'Load parameters'),
            icon: Icons.download,
            onPressed: (p.isLoadingCatalog || _working)
                ? null
                : () => p.loadCatalog(maxItems: 2000),
          ),
          const SizedBox(width: 8),
          InavWebOutlinedButton(
            label: _swText(context, zh: AppText.tr('保存到 EEPROM', 'Save to EEPROM'), en: 'Save EEPROM'),
            icon: Icons.save_outlined,
            onPressed:
                (p.isLoadingCatalog || _working) ? null : () => _commit(p),
          ),
          const SizedBox(width: 8),
          InavWebPrimaryButton(
            label: AppText.tr('保存并重启', 'Save and reboot'),
            icon: Icons.restart_alt,
            onPressed: (p.isLoadingCatalog || _working)
                ? null
                : () => _commitAndReboot(p),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: InavLayout.of(context).isPhone ? 180 : 360,
            child: TextField(
              controller: _search,
              onChanged: (v) => setState(() => _query = v.trim()),
              decoration: InavWebInputDecorations.outlined(
                labelText: _swText(context, zh: AppText.tr('搜索', 'Search'), en: 'Search'),
                hintText: widget.hint,
                prefixIcon: const Icon(Icons.search),
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (p.isLoadingCatalog || _working)
            const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: InavWebColors.accent)),
        ];

        return InavWebPage(
          title: widget.title,
          actions: actions,
          scroll: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (p.isLoadingCatalog || p.catalogProgress > 0) ...[
                LinearProgressIndicator(
                  value: p.isLoadingCatalog
                      ? (p.catalogProgress == 0 ? null : p.catalogProgress)
                      : 1.0,
                  minHeight: 6,
                  color: InavWebColors.accent,
                  backgroundColor:
                      InavWebColors.panelBorder.withValues(alpha: 0.35),
                ),
                const SizedBox(height: 6),
              ],
              if (p.error != null) ...[
                InavWebWarning(text: p.error!),
                const SizedBox(height: 6),
              ],
              Expanded(
                child: InavWebSection(
                  title: _swText(
                      context,
                      zh: AppText.ui('参数列表（Settings）'),
                      en: 'Parameter list (Settings)'),
                  child: settings.isEmpty
                      ? Center(
                          child: Text(
                            p.isLoadingCatalog ? '正在加载…' : AppText.ui('未找到匹配项（先点“加载参数”）'),
                            style: const TextStyle(
                                color: InavWebColors.textSecondary),
                          ),
                        )
                      : ListView.separated(
                          itemCount: settings.length,
                          separatorBuilder: (_, __) => const Divider(
                              height: 1, color: InavWebColors.panelBorder),
                          itemBuilder: (context, idx) {
                            final s = settings[idx];
                            return ListTile(
                              dense: true,
                              title: Text(s.name,
                                  style: const TextStyle(
                                      color: InavWebColors.textPrimary,
                                      fontSize: 13)),
                              subtitle: Text(
                                _swText(
                                  context,
                                  zh: '${AppText.ui('索引=')}${s.index}${AppText.ui('  参数组=')}${s.pgId}${AppText.ui('  类型=')}${s.type.name}',
                                  en: 'index=${s.index}  pg=${s.pgId}  type=${s.type.name}',
                                ),
                                style: const TextStyle(
                                    color: InavWebColors.textSecondary,
                                    fontSize: 11),
                              ),
                              trailing: const Icon(Icons.edit, size: 18),
                              onTap: () => _openEditor(context, s),
                            );
                          },
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openEditor(BuildContext context, MspSettingInfo info) async {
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
        return Container(
          decoration: BoxDecoration(
            color: InavWebColors.panelBg,
            border: Border.all(color: InavWebColors.panelBorder),
            borderRadius: BorderRadius.circular(AgcRadius.md),
          ),
          padding: const EdgeInsets.all(10),
          child: _InavWebSettingEditor(
            info: info,
            initialValue: current,
            error: error,
            onSave: (value) async => provider.writeValue(info, value),
          ),
        );
      },
    );
  }

  Future<void> _commit(InavSettingsProvider settings) async {
    setState(() => _working = true);
    try {
      await settings.commit();
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _commitAndReboot(InavSettingsProvider settings) async {
    setState(() => _working = true);
    try {
      await settings.commit();
      await settings.reboot();
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }
}

class _InavWebSettingEditor extends StatefulWidget {
  final MspSettingInfo info;
  final dynamic initialValue;
  final String? error;
  final Future<void> Function(dynamic value) onSave;

  const _InavWebSettingEditor({
    required this.info,
    required this.initialValue,
    required this.error,
    required this.onSave,
  });

  @override
  State<_InavWebSettingEditor> createState() => _InavWebSettingEditorState();
}

class _InavWebSettingEditorState extends State<_InavWebSettingEditor> {
  late dynamic _value = widget.initialValue;
  late final TextEditingController _text =
      TextEditingController(text: widget.initialValue?.toString() ?? '');
  bool _saving = false;
  String? _localError;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.info.name,
                style: const TextStyle(
                    color: InavWebColors.textPrimary,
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
          _swText(
            context,
            zh: '${AppText.ui('类型=')}${widget.info.type.name}${AppText.ui('  范围=[')}${widget.info.min}${', '}${widget.info.max}${AppText.ui(']  索引=')}${widget.info.index}',
            en: 'type=${widget.info.type.name}  range=[${widget.info.min}, ${widget.info.max}]  index=${widget.info.index}',
          ),
          style:
              const TextStyle(color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall),
        ),
        const SizedBox(height: 8),
        if (widget.error != null)
          Text(widget.error!,
              style: const TextStyle(
                  color: InavWebColors.warningText, fontSize: AgcType.bodySmall)),
        if (_localError != null)
          Text(_localError!,
              style: const TextStyle(
                  color: InavWebColors.warningText, fontSize: AgcType.bodySmall)),
        const SizedBox(height: 8),
        _buildEditor(),
        const SizedBox(height: 8),
        Row(
          children: [
            const Spacer(),
            InavWebPrimaryButton(
              label: _saving ? '写入中…' : AppText.ui('写入'),
              icon: Icons.save,
              onPressed: _saving ? null : _save,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEditor() {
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
        decoration: InavWebInputDecorations.outlined(
            labelText: _swText(context, zh: AppText.tr('选择', 'Select'), en: 'Select')),
      );
    }

    return TextField(
      controller: _text,
      decoration: InavWebInputDecorations.outlined(
          labelText: _swText(context, zh: '值', en: 'Value')),
      keyboardType: (widget.info.type == MspSettingType.string)
          ? TextInputType.text
          : const TextInputType.numberWithOptions(decimal: true, signed: true),
      onChanged: (_) => _value = _text.text,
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
          if (out == null) throw Exception('请输入合法小数');
        } else {
          out = int.tryParse(_text.text.trim());
          if (out == null) throw Exception('请输入合法整数');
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
