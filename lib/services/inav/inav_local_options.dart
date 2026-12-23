import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// INAV 配置器的**本地**选项（对应官方 `tabs/options.html`）。
///
/// 官方这一页 4 个 `gui_box` 全部是配置器自身偏好，存在浏览器 `localStorage`，
/// 既不写飞控也不走 MSP。我方落在 `SharedPreferences`，统一 `inav_opt_` 前缀。
///
/// 字段与官方控件一一对应（见 `options.html` 的 id）：
/// - `notificationsOptions`      → [notificationsEnabled]
/// - `disable3dAcceleration`     → [disable3dAcceleration]
/// - `showProfileParameters`     → [highlightProfileParams]
/// - `cliAutocomplete`           → [cliAutocomplete]
/// - `languageOption`            → 走项目已有的 LanguageProvider，不在此重复
/// - `map-provider-type`         → [mapProvider]
/// - `proxyurl` / `proxylayer`   → [proxyUrl] / [proxyLayer]
/// - `ui-unit-type`              → [unitType]
/// - `assistnow-api-key`         → [assistNowToken]
///
/// 其中「3D 加速」「高亮 profile 参数」两项官方是为其 Electron 渲染器与
/// 高亮逻辑服务的，我方当前没有对应实现，控件保留但标注为暂不生效
/// （不静默假装可用，见 docs/inav_dev_plan.md A5）。
class InavLocalOptions extends ChangeNotifier {
  static const _kNotifications = 'inav_opt_notifications';
  static const _kDisable3d = 'inav_opt_disable_3d';
  static const _kHighlightProfile = 'inav_opt_highlight_profile';
  static const _kCliAutocomplete = 'inav_opt_cli_autocomplete';
  static const _kMapProvider = 'inav_opt_map_provider';
  static const _kProxyUrl = 'inav_opt_proxy_url';
  static const _kProxyLayer = 'inav_opt_proxy_layer';
  static const _kUnitType = 'inav_opt_unit_type';
  static const _kAssistNowToken = 'inav_opt_assistnow_token';

  /// 官方 `options.html` 的 `map-provider-type` 三个取值。
  static const mapProviders = <String>['osm', 'esri', 'mapproxy'];

  /// 官方 `options.html` 的 `ui-unit-type` 四个取值。
  static const unitTypes = <String>['none', 'OSD', 'imperial', 'metric'];

  bool notificationsEnabled = true;
  bool disable3dAcceleration = false;
  bool highlightProfileParams = false;
  bool cliAutocomplete = false;
  String mapProvider = 'osm';
  String proxyUrl = '';
  String proxyLayer = '';
  String unitType = 'none';
  String assistNowToken = '';

  bool _loaded = false;

  bool get isLoaded => _loaded;

  /// 读取本地偏好。测试环境没有 SharedPreferences 插件时会抛异常，
  /// 此处静默降级为默认值（与 `MspSettingInfoCache` 的降级策略一致）。
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      notificationsEnabled = prefs.getBool(_kNotifications) ?? true;
      disable3dAcceleration = prefs.getBool(_kDisable3d) ?? false;
      highlightProfileParams = prefs.getBool(_kHighlightProfile) ?? false;
      cliAutocomplete = prefs.getBool(_kCliAutocomplete) ?? false;
      final mp = prefs.getString(_kMapProvider) ?? 'osm';
      mapProvider = mapProviders.contains(mp) ? mp : 'osm';
      proxyUrl = prefs.getString(_kProxyUrl) ?? '';
      proxyLayer = prefs.getString(_kProxyLayer) ?? '';
      final ut = prefs.getString(_kUnitType) ?? 'none';
      unitType = unitTypes.contains(ut) ? ut : 'none';
      assistNowToken = prefs.getString(_kAssistNowToken) ?? '';
    } catch (_) {
      // 插件不可用（测试/受限环境）：保持默认值。
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> setNotifications(bool value) async {
    notificationsEnabled = value;
    notifyListeners();
    await _put(_kNotifications, value);
  }

  Future<void> setDisable3d(bool value) async {
    disable3dAcceleration = value;
    notifyListeners();
    await _put(_kDisable3d, value);
  }

  Future<void> setHighlightProfile(bool value) async {
    highlightProfileParams = value;
    notifyListeners();
    await _put(_kHighlightProfile, value);
  }

  Future<void> setCliAutocomplete(bool value) async {
    cliAutocomplete = value;
    notifyListeners();
    await _put(_kCliAutocomplete, value);
  }

  Future<void> setMapProvider(String value) async {
    if (!mapProviders.contains(value)) return;
    mapProvider = value;
    notifyListeners();
    await _put(_kMapProvider, value);
  }

  Future<void> setProxyUrl(String value) async {
    proxyUrl = value;
    notifyListeners();
    await _put(_kProxyUrl, value);
  }

  Future<void> setProxyLayer(String value) async {
    proxyLayer = value;
    notifyListeners();
    await _put(_kProxyLayer, value);
  }

  Future<void> setUnitType(String value) async {
    if (!unitTypes.contains(value)) return;
    unitType = value;
    notifyListeners();
    await _put(_kUnitType, value);
  }

  Future<void> setAssistNowToken(String value) async {
    assistNowToken = value;
    notifyListeners();
    await _put(_kAssistNowToken, value);
  }

  /// 对应官方「SITL Demo Mode → Reset Demo Mode」按钮。
  ///
  /// 官方清的是 demo 模式写入 `localStorage` 的假数据；我方没有 demo 模式，
  /// 这里清掉本页所有 `inav_opt_` 偏好，语义上等价于「把配置器选项恢复默认」。
  Future<void> resetAll() async {
    notificationsEnabled = true;
    disable3dAcceleration = false;
    highlightProfileParams = false;
    cliAutocomplete = false;
    mapProvider = 'osm';
    proxyUrl = '';
    proxyLayer = '';
    unitType = 'none';
    assistNowToken = '';
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final k in const [
        _kNotifications,
        _kDisable3d,
        _kHighlightProfile,
        _kCliAutocomplete,
        _kMapProvider,
        _kProxyUrl,
        _kProxyLayer,
        _kUnitType,
        _kAssistNowToken,
      ]) {
        await prefs.remove(k);
      }
    } catch (_) {}
  }

  Future<void> _put(String key, Object value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (value is bool) {
        await prefs.setBool(key, value);
      } else {
        await prefs.setString(key, value.toString());
      }
    } catch (_) {
      // 写失败不影响内存态，UI 已更新。
    }
  }
}
