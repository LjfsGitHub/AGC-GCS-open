import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../models/inav/inav_mixer_presets.dart';
import '../providers/msp_provider.dart';
import '../services/connection_service.dart';
import '../services/inav/inav_model_selection_helper.dart';
import '../widgets/agc/agc.dart';
import '../l10n/app_localizations.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// INAV 未选机型时先引导用户选择平台类型与混音预设，再进入配置器。
/// 与官方 INAV Configurator 的“先选机型”流程一致。
class InavModelSelectScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final VoidCallback onDone;

  const InavModelSelectScreen({
    super.key,
    this.onBack,
    required this.onDone,
  });

  @override
  State<InavModelSelectScreen> createState() => _InavModelSelectScreenState();
}

class _InavModelSelectScreenState extends State<InavModelSelectScreen> {
  int _platformType = InavMixerPlatforms.multirotor;
  int _presetId = 3; // Quad X 默认
  bool _isSaving = false;
  String? _error;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  List<InavMixerPreset> get _presets =>
      InavMixerPresets.byPlatform(_platformType);

  Future<void> _applyAndContinue() async {
    if (_isSaving) return;
    final cs = ConnectionService();
    if (!cs.isConnected) {
      setState(() => _error = _t(zh: '未连接，无法写入', en: 'Not connected, cannot write'));
      return;
    }
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      await inavApplyPresetOnly(
        cs: cs,
        platformType: _platformType,
        presetId: _presetId,
        commitAndReboot: true,
      );
      // 写混控 + 存 EEPROM + 重启之后链路已断，必须立刻重连：下一页
      // （InavConfiguratorScreen）只会在 initState 里等一次探测，不重连的话
      // 要等连接监控的「无数据」兜底（USB+MSP 阈值 180s）才会活过来。
      await MspProvider().reconnectAfterReboot();
      if (!mounted) return;
      widget.onDone();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isSaving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;

    return AgcFlatContainer(
      borderRadius: BorderRadius.zero,
      backgroundColor: glass.surface,
      child: Column(
        children: [
          // 顶部栏：返回 + 标题
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Row(
              children: [
                if (widget.onBack != null)
                  IconButton(
                    icon: const Icon(Icons.arrow_back),
                    onPressed: _isSaving ? null : widget.onBack,
                  ),
                Expanded(
                  child: Text(
                    _t(zh: '选择机型', en: 'Select model'),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: glass.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _t(
                        zh: AppText.ui('请先选择机型（平台类型与混音预设）以继续使用 INAV 配置。'),
                        en:
                            'Please select a model (platform type and mixer preset) before continuing with INAV configuration.'),
                    style: TextStyle(
                      fontSize: 14,
                      color: glass.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 20),
                  // 平台类型
                  Text(
                    l10n.inavPlatformType,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: glass.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int>(
                    value: _platformType,
                    dropdownColor: AppTheme.dropdownMenuBackground(context),
                    decoration: InputDecoration(
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AgcRadius.sm),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                    ),
                    items: [
                      for (final (id, label) in InavMixerPlatforms.list)
                        DropdownMenuItem(value: id, child: Text(label)),
                    ],
                    onChanged: _isSaving
                        ? null
                        : (v) {
                            if (v == null) return;
                            setState(() {
                              _platformType = v;
                              final presets = InavMixerPresets.byPlatform(v);
                              _presetId = presets.isNotEmpty
                                  ? presets.first.id
                                  : _presetId;
                            });
                          },
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _t(zh: '混音预设', en: 'Mixer preset'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: glass.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (_presets.isEmpty)
                    Text(
                      _t(zh: '该平台暂无预设', en: 'No presets for this platform'),
                      style:
                          TextStyle(fontSize: 13, color: glass.onSurfaceVariant),
                    )
                  else
                    ..._presets.map((p) {
                      final selected = p.id == _presetId;
                      return ListTile(
                        dense: true,
                        title: Text(p.name),
                        trailing: selected
                            ? const Icon(Icons.check,
                                color: AppTheme.accentColor, size: 20)
                            : null,
                        selected: selected,
                        onTap: _isSaving
                            ? null
                            : () => setState(() => _presetId = p.id),
                      );
                    }),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(AgcRadius.sm),
                        border: Border.all(color: Colors.orange.shade200),
                      ),
                      child: Text(
                        _error!,
                        style: TextStyle(
                            fontSize: 13, color: Colors.orange.shade900),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  Text(
                    _t(
                        zh: AppText.ui('应用后将保存并重启飞控，连接可能短暂断开，请稍后重新连接继续配置。'),
                        en:
                            'Applying will save and reboot the flight controller. The connection may briefly disconnect; reconnect shortly to continue setup.'),
                    style: TextStyle(
                        fontSize: AgcType.bodySmall, color: glass.onSurfaceVariant, height: 1.3),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed:
                    (_isSaving || _presets.isEmpty) ? null : _applyAndContinue,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.accentColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                child: _isSaving
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : Text(_t(zh: '应用并继续', en: 'Apply and continue')),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
