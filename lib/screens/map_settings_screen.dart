import 'package:flutter/material.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../models/map_offline_mode.dart';
import '../services/storage_service.dart';
import '../theme/agc_tokens.dart';
import '../utils/custom_alert.dart';
import '../utils/map_tile_layers.dart';
import '../utils/quick_i18n.dart';
import '../widgets/agc/agc.dart';
import 'offline_map_download_screen.dart';
import '../utils/app_text.dart';

/// 地图源类型
enum MapSourceType {
  tianditu, // 天地图
  google, // 谷歌地图
  gaode, // 高德地图
}

/// 地图设置界面
class MapSettingsScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final bool embedded;
  final MapSourceType? initialMapSource;
  final int? initialMapLayerType;
  final Function(MapSourceType)? onMapSourceChanged;
  final Function(int)? onMapLayerTypeChanged;

  const MapSettingsScreen({
    super.key,
    this.onBack,
    this.embedded = true,
    this.initialMapSource,
    this.initialMapLayerType,
    this.onMapSourceChanged,
    this.onMapLayerTypeChanged,
  });

  @override
  State<MapSettingsScreen> createState() => _MapSettingsScreenState();
}

class _MapSettingsScreenState extends State<MapSettingsScreen> {
  MapSourceType _selectedMapSource = MapSourceType.tianditu;
  late int _selectedMapLayerType; // 0=影像图, 1=矢量图
  late bool _isCacheEnabled;
  late MapOfflineMode _offlineMode;
  final StorageService _storageService = StorageService();

  static const _accent = AgcPalette.mission;

  @override
  void initState() {
    super.initState();
    _selectedMapLayerType =
        loadMapLayerTypeFromStorage(widget.initialMapLayerType);
    _isCacheEnabled = _storageService.isMapCacheEnabled();
    _offlineMode = _storageService.getMapOfflineMode();
    if (widget.initialMapSource != null) {
      _selectedMapSource = widget.initialMapSource!;
    }
    _loadMapSource();
  }

  Future<void> _loadMapSource() async {
    final savedIndex = _storageService.getMapSourceIndex();
    MapSourceType savedSource;
    if (savedIndex != null &&
        savedIndex >= 0 &&
        savedIndex < MapSourceType.values.length) {
      savedSource = MapSourceType.values[savedIndex];
    } else {
      savedSource = MapSourceType.tianditu;
    }
    if (!mounted) return;
    setState(() {
      _selectedMapSource = widget.initialMapSource ?? savedSource;
    });
  }

  Future<void> _saveMapSource(MapSourceType source) async {
    await _storageService.saveMapSource(source.index);
  }

  void _onMapSourceSelected(MapSourceType source) {
    setState(() => _selectedMapSource = source);
    _saveMapSource(source);
    widget.onMapSourceChanged?.call(source);
  }

  void _onMapLayerTypeSelected(int layerType) {
    setState(() => _selectedMapLayerType = layerType);
    widget.onMapLayerTypeChanged?.call(layerType);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    final content = ListView(
      padding: widget.embedded
          ? const EdgeInsets.fromLTRB(
              AgcSpacing.sm, AgcSpacing.sm, AgcSpacing.sm, AgcSpacing.lg)
          : EdgeInsets.zero,
      children: [
        AgcSettingsSection(
          title: l10n.mapSource,
          accentColor: _accent,
          children: [
            AgcSettingsTile(
              title: l10n.tiandituMap,
              subtitle: l10n.tiandituMapDescription,
              icon: Icons.public,
              accentColor: _accent,
              isSelected: _selectedMapSource == MapSourceType.tianditu,
              showRadio: true,
              onTap: () => _onMapSourceSelected(MapSourceType.tianditu),
            ),
            AgcSettingsTile(
              title: l10n.googleMap,
              subtitle: l10n.googleMapDescription,
              icon: Icons.map_outlined,
              accentColor: _accent,
              isSelected: _selectedMapSource == MapSourceType.google,
              showRadio: true,
              onTap: () => _onMapSourceSelected(MapSourceType.google),
            ),
            AgcSettingsTile(
              title: l10n.gaodeMap,
              subtitle: l10n.gaodeMapDescription,
              icon: Icons.terrain_outlined,
              accentColor: _accent,
              isSelected: _selectedMapSource == MapSourceType.gaode,
              showRadio: true,
              onTap: () => _onMapSourceSelected(MapSourceType.gaode),
            ),
          ],
        ),
        AgcSettingsSection(
          title: l10n.layerType,
          accentColor: _accent,
          children: [
            AgcSettingsTile(
              title: l10n.satelliteImage,
              subtitle: l10n.satelliteImageDescription,
              icon: Icons.satellite_alt_outlined,
              accentColor: _accent,
              isSelected: _selectedMapLayerType == 0,
              showRadio: true,
              onTap: () => _onMapLayerTypeSelected(0),
            ),
            AgcSettingsTile(
              title: l10n.vectorMap,
              subtitle: l10n.vectorMapDescription,
              icon: Icons.layers_outlined,
              accentColor: _accent,
              isSelected: _selectedMapLayerType == 1,
              showRadio: true,
              onTap: () => _onMapLayerTypeSelected(1),
            ),
          ],
        ),
        AgcSettingsSection(
          title: l10n.cacheSettings,
          accentColor: _accent,
          children: [
            AgcSwitchTile(
              title: l10n.enableOfflineMapCache,
              subtitle: _isCacheEnabled
                  ? l10n.offlineMapCacheEnabled
                  : l10n.offlineMapCacheDisabled,
              icon: Icons.offline_pin,
              accentColor: _accent,
              value: _isCacheEnabled,
              onChanged: (value) {
                setState(() => _isCacheEnabled = value);
                _storageService.setMapCacheEnabled(value);
                CustomAlert.showInfo(
                  context,
                  value
                      ? l10n.offlineMapCacheEnabledMessage
                      : l10n.offlineMapCacheDisabledMessage,
                  duration: const Duration(seconds: 2),
                );
              },
            ),
          ],
        ),
        AgcSettingsSection(
          title: tr(context, AppText.ui('离线工作模式'), 'Offline mode'),
          accentColor: _accent,
          children: [
            AgcSettingsTile(
              title: tr(context, AppText.ui('智能（推荐）'), 'Auto (recommended)'),
              subtitle: tr(
                context,
                AppText.ui('有公网时网络优先；检测到无公网（如仅连图传/飞控热点）自动切本地缓存，避免卡顿'),
                'Network first when online; auto switch to cache when no internet detected (e.g. drone hotspot)',
              ),
              icon: Icons.auto_mode,
              accentColor: _accent,
              isSelected: _offlineMode == MapOfflineMode.auto,
              showRadio: true,
              onTap: () {
                setState(() => _offlineMode = MapOfflineMode.auto);
                _storageService.setMapOfflineMode(MapOfflineMode.auto);
              },
            ),
            AgcSettingsTile(
              title: tr(context, AppText.ui('在线优先'), 'Online first'),
              subtitle: tr(
                context,
                AppText.ui('始终网络优先，失败再回退缓存'),
                'Always try network first, fall back to cache',
              ),
              icon: Icons.cloud_outlined,
              accentColor: _accent,
              isSelected: _offlineMode == MapOfflineMode.onlineFirst,
              showRadio: true,
              onTap: () {
                setState(() => _offlineMode = MapOfflineMode.onlineFirst);
                _storageService.setMapOfflineMode(MapOfflineMode.onlineFirst);
              },
            ),
            AgcSettingsTile(
              title: tr(context, AppText.ui('仅离线'), 'Offline only'),
              subtitle: tr(
                context,
                AppText.ui('只读本地缓存，永不联网，秒出图不卡顿'),
                'Cache only, never use network, instant and smooth',
              ),
              icon: Icons.cloud_off_outlined,
              accentColor: _accent,
              isSelected: _offlineMode == MapOfflineMode.offlineOnly,
              showRadio: true,
              onTap: () {
                setState(() => _offlineMode = MapOfflineMode.offlineOnly);
                _storageService.setMapOfflineMode(MapOfflineMode.offlineOnly);
              },
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, AgcSpacing.lg),
          child: FilledButton.icon(
            onPressed: () {
              Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(
                  builder: (context) => const OfflineMapDownloadScreen(),
                ),
              );
            },
            icon: const Icon(Icons.download_for_offline_outlined, size: 20),
            label: Text(l10n.offlineMapDownload),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              backgroundColor: _accent,
              foregroundColor: Colors.white,
            ),
          ),
        ),
      ],
    );

    return AgcPageScaffold(
      title: l10n.mapSettings,
      onBack: widget.onBack,
      embedded: widget.embedded,
      accentColor: _accent,
      body: content,
    );
  }
}
