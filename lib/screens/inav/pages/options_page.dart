import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../providers/language_provider.dart';
import '../../../services/inav/inav_local_options.dart';
import '../../../services/msp/msp_setting_info_cache.dart';
import '../../../utils/app_text.dart';
import '../widgets/inav_web_metrics.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 应用选项（对应官方 `tabs/options.html`）。
///
/// 官方结构（112 行）：6 个 `options-section`，其中 **4 个有 `gui_box_titlebar`**
/// （Configurator rendering options / Demo Mode / Maintenance / GPS Options），
/// 前 2 个是**无标题**的裸 `gui_box grey`。本页保持同样的 2 无标题 + 4 有标题结构。
///
/// 官方整页是**弹窗**（`#optionsClose` 右上角 X），我方没有弹窗容器，
/// 做成可独立访问的页面，控件与分组一一对应。所有项均为本地偏好，
/// 不写飞控、不走 MSP（官方同样只进 `localStorage`）。
class InavOptionsPage extends StatefulWidget {
  const InavOptionsPage({super.key});

  @override
  State<InavOptionsPage> createState() => _InavOptionsPageState();
}

class _InavOptionsPageState extends State<InavOptionsPage> {
  final _proxyUrlCtrl = TextEditingController();
  final _proxyLayerCtrl = TextEditingController();
  final _tokenCtrl = TextEditingController();
  bool _synced = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncFromStore());
  }

  @override
  void dispose() {
    _proxyUrlCtrl.dispose();
    _proxyLayerCtrl.dispose();
    _tokenCtrl.dispose();
    super.dispose();
  }

  /// 偏好是异步读的，控件文本必须等 `isLoaded` 之后再灌一次，
  /// 否则会被空串覆盖（用户看到输入框永远空的）。
  Future<void> _syncFromStore() async {
    if (!mounted) return;
    final o = context.read<InavLocalOptions>();
    if (!o.isLoaded) await o.load();
    if (!mounted) return;
    _proxyUrlCtrl.text = o.proxyUrl;
    _proxyLayerCtrl.text = o.proxyLayer;
    _tokenCtrl.text = o.assistNowToken;
    setState(() => _synced = true);
  }

  @override
  Widget build(BuildContext context) {
    final o = context.watch<InavLocalOptions>();

    return InavWebPage(
      title: AppText.tr('应用选项', 'Application Options'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // —— 官方第 1 个 section（无标题）
          _plainBox(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _check(
                  AppText.tr('应用有新版本时接收通知',
                      'Receive notification when the application updates'),
                  o.notificationsEnabled,
                  o.setNotifications,
                ),
                _check(
                  AppText.tr('禁用 3D 加速（本应用无 3D 模型，暂不生效）',
                      'Disable 3D Acceleration (no 3D models in this app; '
                          'currently has no effect)'),
                  o.disable3dAcceleration,
                  o.setDisable3d,
                  enabled: false,
                ),
                _check(
                  AppText.tr('高亮切换电池/控制配置时会变化的参数（暂不生效）',
                      'Highlight parameters that change when switching battery '
                          'or control profiles (no effect yet)'),
                  o.highlightProfileParams,
                  o.setHighlightProfile,
                  enabled: false,
                ),
                _check(
                  AppText.tr('CLI 高级自动补全', 'Advanced CLI AutoComplete'),
                  o.cliAutocomplete,
                  o.setCliAutocomplete,
                ),
                const SizedBox(height: 10),
                _labelled(
                  AppText.tr('语言', 'Language'),
                  _languageSelect(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: InavWebMetrics.sectionGap),

          // —— 官方第 2 个 section（无标题）：地图源与 MapProxy
          _plainBox(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _labelled(
                  AppText.tr('地图源', 'Map Provider'),
                  DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: o.mapProvider,
                      isExpanded: true,
                      isDense: true,
                      style: _fieldStyle,
                      items: const [
                        DropdownMenuItem(value: 'osm', child: Text('OpenStreetMap')),
                        DropdownMenuItem(value: 'esri', child: Text('Esri World Imagery')),
                        DropdownMenuItem(value: 'mapproxy', child: Text('MapProxy')),
                      ],
                      onChanged: (v) {
                        if (v != null) o.setMapProvider(v);
                      },
                    ),
                  ),
                  active: o.mapProvider == 'mapproxy',
                ),
                const SizedBox(height: 10),
                _labelled(
                  AppText.tr('MapProxy 地址', 'MapProxy URL'),
                  _textField(_proxyUrlCtrl, 'http://127.0.0.1:8080',
                      (v) => o.setProxyUrl(v),
                      enabled: o.mapProvider == 'mapproxy' && _synced),
                ),
                const SizedBox(height: 10),
                _labelled(
                  AppText.tr('MapProxy 图层', 'MapProxy Layer'),
                  _textField(_proxyLayerCtrl, 'osm',
                      (v) => o.setProxyLayer(v),
                      enabled: o.mapProvider == 'mapproxy' && _synced),
                ),
              ],
            ),
          ),
          const SizedBox(height: InavWebMetrics.sectionGap),

          // —— 官方第 3 个 section：Configurator rendering options
          InavWebSection(
            title: AppText.tr('界面渲染选项', 'Configurator rendering options'),
            child: _labelled(
              AppText.tr('单位显示方式（仅影响配置器显示）',
                  'Set how the units render on the configurator only'),
              DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: o.unitType,
                  isExpanded: true,
                  isDense: true,
                  style: _fieldStyle,
                  items: [
                    DropdownMenuItem(value: 'none', child: Text(AppText.tr('不转换', 'None'))),
                    DropdownMenuItem(value: 'OSD', child: Text(AppText.tr('跟随 OSD', 'OSD'))),
                    DropdownMenuItem(value: 'imperial', child: Text(AppText.tr('英制', 'Imperial'))),
                    DropdownMenuItem(value: 'metric', child: Text(AppText.tr('公制', 'Metric'))),
                  ],
                  onChanged: (v) {
                    if (v != null) o.setUnitType(v);
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: InavWebMetrics.sectionGap),

          // —— 官方第 4 个 section：Demo Mode
          InavWebSection(
            title: AppText.tr('演示模式', 'Demo Mode'),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: 200,
                height: 28,
                child: OutlinedButton(
                  onPressed: () async {
                    await o.resetAll();
                    if (!mounted) return;
                    await _syncFromStore();
                    if (!mounted) return;
                    _toast(AppText.tr('演示数据已重置', 'Demo mode data reset'));
                  },
                  style: _btnStyle,
                  child: Text(AppText.tr('重置演示模式数据', 'Reset Demo Mode'),
                      style: const TextStyle(fontSize: AgcType.bodySmall)),
                ),
              ),
            ),
          ),
          const SizedBox(height: InavWebMetrics.sectionGap),

          // —— 官方第 5 个 section：Maintenance
          InavWebSection(
            title: AppText.tr('维护', 'Maintenance'),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: 200,
                height: 28,
                child: OutlinedButton(
                  onPressed: () async {
                    // 官方 flushSettingsCache 清的是 settings 元信息缓存
                    // （`js/settingsCache.js`），我方对应 `MspSettingInfoCache`
                    // 的内存 + 磁盘双层缓存，两者都要清。
                    MspSettingInfoCache.clear();
                    await MspSettingInfoCache.wipeDisk();
                    if (!mounted) return;
                    _toast(AppText.tr('设置缓存已清空', 'Settings cache flushed'));
                  },
                  style: _btnStyle,
                  child: Text(AppText.tr('清空设置缓存', 'Flush settings cache'),
                      style: const TextStyle(fontSize: AgcType.bodySmall)),
                ),
              ),
            ),
          ),
          const SizedBox(height: InavWebMetrics.sectionGap),

          // —— 官方第 6 个 section：GPS Options
          InavWebSection(
            title: AppText.tr('GPS 选项', 'GPS Options'),
            child: _labelled(
              AppText.tr('AssistNow 令牌', 'AssistNow Token'),
              _textField(_tokenCtrl, '', (v) => o.setAssistNowToken(v),
                  enabled: _synced, obscure: true),
            ),
          ),
        ],
      ),
    );
  }

  Widget _languageSelect(BuildContext context) {
    // LanguageProvider 在应用根部注册；这里用「可空查询」，
    // 万一 INAV 屏被放到不带该 provider 的作用域（或被单独预览）也不会整页崩掉。
    final lang = context.watch<LanguageProvider?>();
    if (lang == null) {
      return Text(
        AppText.tr('语言由应用设置统一管理', 'Managed in app settings'),
        style: const TextStyle(fontSize: AgcType.bodySmall, color: InavWebColors.textSecondary),
      );
    }
    final codes = LanguageProvider.supportedLocales
        .map((l) => l.toLanguageTag())
        .toSet()
        .toList();
    final current = lang.locale.toLanguageTag();
    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: codes.contains(current) ? current : codes.first,
        isExpanded: true,
        isDense: true,
        style: _fieldStyle,
        items: [
          for (final c in codes)
            DropdownMenuItem(value: c, child: Text(_languageName(c))),
        ],
        onChanged: (v) {
          if (v == null) return;
          final parts = v.split('-');
          lang.setLocale(parts.length > 1
              ? Locale(parts[0], parts[1])
              : Locale(parts[0]));
        },
      ),
    );
  }

  String _languageName(String tag) {
    switch (tag) {
      case 'zh-CN':
      case 'zh':
        return '简体中文';
      case 'zh-TW':
        return '繁體中文';
      case 'en':
        return 'English';
      default:
        return tag;
    }
  }

  static const _fieldStyle = TextStyle(
      fontSize: AgcType.bodySmall, color: InavWebColors.textPrimary);

  static final _btnStyle = OutlinedButton.styleFrom(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    side: const BorderSide(color: InavWebColors.panelBorder),
    foregroundColor: InavWebColors.textPrimary,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
  );

  /// 官方前两个 section 是**无标题**的 `gui_box grey`，不带 titlebar。
  /// 为保持 `grep -c gui_box_titlebar` 与官方一致（4 个），这里不套 [InavWebSection]。
  Widget _plainBox(Widget child) {
    return Container(
      padding: const EdgeInsets.all(InavWebMetrics.sectionPadding),
      decoration: BoxDecoration(
        color: InavWebColors.panelBg,
        border: Border.all(color: InavWebColors.panelBorder),
        borderRadius: BorderRadius.circular(InavWebMetrics.radius + 1),
      ),
      child: child,
    );
  }

  Widget _check(String label, bool value, Future<void> Function(bool) onChanged,
      {bool enabled = true}) {
    return InkWell(
      onTap: enabled ? () => onChanged(!value) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            SizedBox(
              width: 26,
              height: 26,
              child: Checkbox(
                value: value,
                onChanged:
                    enabled ? (v) => onChanged(v ?? false) : null,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: AgcType.bodySmall,
                  height: 1.35,
                  color: enabled
                      ? InavWebColors.textPrimary
                      : InavWebColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 官方 `.select` 结构：控件在上、label 在下。
  Widget _labelled(String label, Widget control, {bool active = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        control,
        const SizedBox(height: 3),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            height: 1.4,
            color: active
                ? InavWebColors.textPrimary
                : InavWebColors.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _textField(
    TextEditingController ctrl,
    String hint,
    void Function(String) onChanged, {
    bool enabled = true,
    bool obscure = false,
  }) {
    return SizedBox(
      height: 30,
      child: TextField(
        controller: ctrl,
        enabled: enabled,
        obscureText: obscure,
        onChanged: onChanged,
        style: _fieldStyle,
        decoration: InavWebInputDecorations.flat(hint: hint),
      ),
    );
  }

  void _toast(String msg) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }
}
