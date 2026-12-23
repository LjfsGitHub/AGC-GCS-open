import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../../models/inav/inav_geo_layer.dart';
import '../../../models/inav/inav_mission_models.dart';
import '../../../models/inav/inav_mission_multi.dart';
import '../../../providers/inav/mission_provider.dart';
import '../../../providers/inav_capabilities_provider.dart';
import '../../../services/storage_service.dart';
import '../../../screens/map_settings_screen.dart' show MapSourceType;
import '../../../utils/map_tile_layers.dart';
import '../widgets/inav_web_widgets.dart';
import '../widgets/inav_web_metrics.dart';
import '../widgets/inav_map_tile_error.dart';
import '../widgets/inav_mission_action_info.dart';
import '../widgets/inav_mission_elevation_chart.dart';
import '../widgets/inav_mission_home_section.dart';
import '../widgets/inav_mission_layers.dart';
import '../widgets/inav_mission_multi_section.dart';
import '../widgets/inav_mission_point_edit.dart';
import '../widgets/inav_mission_safehome_geozone.dart';
import '../widgets/inav_mission_settings_section.dart';
import '../../../utils/app_text.dart';
import '../../../theme/agc_tokens.dart';

String _missionText(BuildContext context,
    {required String zh, required String en}) {
  final isZh =
      Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
  return isZh ? zh : en;
}

class InavMissionPage extends StatefulWidget {
  const InavMissionPage({super.key});

  @override
  State<InavMissionPage> createState() => _InavMissionPageState();
}

class _InavMissionPageState extends State<InavMissionPage> {
  final MapController _missionMapController = MapController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final p = context.read<InavMissionProvider>();
      p.load(fromEeprom: false);
      // 官方启动时从 store 恢复 `custom_overlay_list`（mission_control.js:2722）。
      p.loadGeoLayersFromDisk();
      // 默认设置同样是本地偏好（官方 `loadSettings()`，mission_control.js:633-645）。
      p.loadDefaults();
    });
  }

  @override
  void dispose() {
    // MapController 内部持有 StreamController 与地图状态，不释放会随每次进入
    // 任务控制页累积（flutter_map 要求与 FlutterMap 同生命周期）。
    _missionMapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 键名需与 InavCapabilitiesProvider 写入的一致（mission_control）
    final cap =
        context.watch<InavCapabilitiesProvider>().stateOf('mission_control');
    final readOnly = cap.isReadOnly;

    return Consumer<InavMissionProvider>(
      builder: (context, p, _) {
        // 官方左栏（`mission_control.html:6` 的 `.cf_column.fourth`）自顶向下：
        // 动作菜单 → 总览信息 → 图层 → 默认设置 → 多任务 → 家 → 安全点 →
        // 围栏 → 航点编辑（`#MPeditPoint`，420-604）。我方左栏已落第 1、2、9 块；
        // 图层/默认设置/多任务/家/安全点/围栏暂挂在页面底部（各自独立区块）。
        // 航点列表是我方超集，放最后不改变官方区块顺序。
        final actionSection = InavMissionActionSection(
          readOnly: readOnly,
          busy: p.isLoading,
          onLoadFile: () => _loadMissionFile(context, p, readOnly: readOnly),
          onSaveFile: () => _saveMissionFile(context, p),
          onLoadFc: () => _loadFromFc(context, p),
          onSaveFc: () => _saveToFc(context, p, eeprom: false),
          onLoadEeprom: () => _loadFromFc(context, p, eeprom: true),
          onSaveEeprom: () => _saveToFc(context, p, eeprom: true),
          onRemoveAll: () => _removeAll(context, p),
          onSearchAddress: () => _searchAddress(context),
          onCenterOnDrone: () => _centerOnDrone(context, p),
        );
        final infoSection = InavMissionTotalInfoSection(
          filename: p.filename,
          distanceText: p.missionDistanceText,
          availablePointsText: p.availablePointsText,
          missionValid: p.missionValid,
          showGeozoneMissionWarning: p.showGeozoneMissionWarning,
          geozoneIssues: p.geozoneIssues,
        );

        // 官方第 3 块：图层管理（mission_control.html:91-110）。
        final layersSection = InavMissionLayersSection(provider: p);

        // 官方第 4 块：默认设置（`#missionPlannerSettings`，:112-142）。
        // 纯本地偏好，未连飞控也能改（官方同一面板离线可用）。
        final settingsSection =
            InavMissionSettingsSection(provider: p, readOnly: false);

        // 官方第 5 块：多任务（`#missionPlannerMultiMission`，:144-182）。
        final multiSection =
            InavMissionMultiSection(provider: p, readOnly: readOnly);

        // 官方第 6 块：计划起飞点（`#missionPlannerHome`，:184-220）。
        final homeSection = InavMissionHomeSection(
          provider: p,
          readOnly: false,
          onUseMapCenter: () => _useMapCenterForHome(p),
        );

        // 官方右侧地图下方的「高度剖面图」（`#missionPlannerElevation`，:610-622）。
        final elevationSection = InavMissionElevationSection(provider: p);

        // 多任务「ALL」视图下官方 `disableMarkerEdit = true`
        // （`mission_control.js:1345-1352`）：航点只能看，不能改。
        final editLocked = readOnly || !p.missionEditEnabled;

        // 官方第 9 块：航点编辑。未选中航点时整块不渲染
        // （官方 `#MPeditPoint` 初始 `display:none`）。
        final pointEditSection = InavMissionPointEditSection(
          provider: p,
          readOnly: editLocked,
        );

        // 航点列表：官方没有这一块（官方用左栏「航点编辑」逐点改），
        // 保留我方列表便于快速巡检，写在总览块下方不改变官方区块顺序。
        final listSection = InavWebSection(
          title: _missionText(
              context, zh: AppText.tr('航点', 'Waypoint'), en: 'Waypoints'),
          child: SizedBox(
            height: InavLayout.of(context).chartHeight(320, min: 160),
            child: p.waypoints.isEmpty
                ? Center(
                    child: Text(
                      p.isLoading ? '加载中…' : AppText.ui('暂无航点'),
                      style: const TextStyle(
                          color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall),
                    ),
                  )
                : ListView.separated(
                    itemCount: p.waypoints.length,
                    separatorBuilder: (_, __) => Divider(
                        height: 1,
                        color:
                            InavWebColors.panelBorder.withValues(alpha: 0.7)),
                    itemBuilder: (context, i) {
                      final wp = p.waypoints[i];
                      final selected = p.selectedNumber == wp.number;
                      // JUMP/SET_HEAD/RTH 是「附加点」（官方挂在父点下的
                      // waypointOptionsTable 里），列表里加缩进前缀区分，
                      // 免得用户以为它们是独立航点。
                      final attached = p.isAttachedAction(wp.action);
                      return ListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        // 点击行 = 选中该点，值回填到上方「编辑航点」区块
                        // （官方是在地图上点 marker，我方列表是超集入口）。
                        selected: selected,
                        selectedTileColor:
                            InavWebColors.accent.withValues(alpha: 0.12),
                        onTap: () => p.selectWaypoint(selected ? null : wp.number),
                        title: Text(
                          '${attached ? '↳ ' : ''}${_missionText(context, zh: AppText.tr('航点', 'Waypoint'), en: 'WP')}${wp.number}  ${_missionText(context, zh: AppText.tr('动作', 'Action'), en: 'action')}=${_actionName(wp.action)}',
                          style: const TextStyle(
                              color: InavWebColors.textPrimary, fontSize: AgcType.bodySmall),
                        ),
                        subtitle: Text(
                          '${wp.latDeg.toStringAsFixed(6)}, ${wp.lonDeg.toStringAsFixed(6)}  ${wp.altCm}cm',
                          style: const TextStyle(
                              color: InavWebColors.textSecondary,
                              fontSize: 11),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: Icon(
                                Icons.delete_outline,
                                size: 16,
                                color: editLocked
                                    ? InavWebColors.textSecondary
                                        .withValues(alpha: 0.35)
                                    : const Color(0xFFC44A2F),
                              ),
                              onPressed: editLocked
                                  ? null
                                  : () => p.removeWaypoint(i),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        );

        final mapSection = InavWebSection(
          title: _missionText(context, zh: AppText.tr('地图', 'Map'), en: 'Map'),
          child: _InavMissionMap(
            mapController: _missionMapController,
            waypoints: p.waypoints,
            geoLayers: p.geoLayers,
            readOnly: editLocked,
            homeLat: p.homeIsSet ? p.homeLatDeg : null,
            homeLon: p.homeIsSet ? p.homeLonDeg : null,
            geozones: p.geozones,
            safehomes: p.safehomes,
            onMapTap: (lat, lon) {
              if (!editLocked && !p.isLoading) {
                p.addWaypointAt(lat, lon);
              }
            },
            // 官方地图点击 marker 即 `selectedMarker = ...` 并回填编辑表单
            // （mission_control.js:2820-2900）；再点一次取消选中。
            onWaypointTap: (index) {
              final n = p.waypoints[index].number;
              p.selectWaypoint(p.selectedNumber == n ? null : n);
            },
          ),
        );

        return InavWebPage(
          title: _missionText(context,
              zh: AppText.tr('任务控制', 'Mission control'),
              en: 'Mission Control'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (readOnly) ...[
                const SizedBox(height: 8),
                InavWebInfoBlock(text: '${AppText.ui('只读：')}${cap.reason}'),
              ],
              // 多任务「全部」视图下官方禁用航点编辑（只灰控件不解释），
              // 这里补一句说明，免得以为是程序卡住。
              if (!readOnly && !p.missionEditEnabled) ...[
                const SizedBox(height: 8),
                InavWebInfoBlock(
                  text: _missionText(
                    context,
                    zh: '当前显示全部任务，航点编辑已锁定；在「多任务」里选择某一段后可编辑。',
                    en: 'All missions are displayed, so waypoint editing is locked. Pick a single mission in "Multi Missions" to edit.',
                  ),
                ),
              ],
              if (p.error != null) ...[
                const SizedBox(height: 8),
                InavWebInfoBlock(text: '${AppText.ui('错误：')}${p.error}'),
              ],
              const SizedBox(height: 8),
              LayoutBuilder(
                builder: (context, c) {
                  final wide = InavLayout.fitsTwoColumn(context, c.maxWidth);
                  if (!wide) {
                    // 手机/窄平板：官方左栏在 DOM 里先于地图，窄屏下就是「先区块后地图」。
                    // 区块顺序严格照官方 DOM：动作 → 总览 → 图层 → 默认设置 →
                    // 多任务 → 起飞点 → 航点编辑（:6-604）。
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        actionSection,
                        const SizedBox(
                            height: InavWebMetrics.sectionGap),
                        infoSection,
                        const SizedBox(
                            height: InavWebMetrics.sectionGap),
                        layersSection,
                        const SizedBox(
                            height: InavWebMetrics.sectionGap),
                        settingsSection,
                        const SizedBox(
                            height: InavWebMetrics.sectionGap),
                        multiSection,
                        const SizedBox(
                            height: InavWebMetrics.sectionGap),
                        homeSection,
                        if (p.selectedWaypoint != null) ...[
                          const SizedBox(
                              height: InavWebMetrics.sectionGap),
                          pointEditSection,
                        ],
                        const SizedBox(
                            height: InavWebMetrics.sectionGap),
                        mapSection,
                        const SizedBox(
                            height: InavWebMetrics.sectionGap),
                        elevationSection,
                        const SizedBox(
                            height: InavWebMetrics.sectionGap),
                        listSection,
                      ],
                    );
                  }
                  // 桌面：官方 `.cf_column.fourth` 占 25%，右侧 `threefourth_left`
                  // 放地图。这里用 25% 并夹在 260~360 之间，避免 1280 下过宽、
                  // 1000 附近过窄导致 4 个图标按钮换行错位。
                  final leftWidth =
                      (c.maxWidth * 0.25).clamp(260.0, 360.0).toDouble();
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: leftWidth,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            actionSection,
                            const SizedBox(
                                height: InavWebMetrics.sectionGap),
                            infoSection,
                            const SizedBox(
                                height: InavWebMetrics.sectionGap),
                            layersSection,
                            const SizedBox(
                                height: InavWebMetrics.sectionGap),
                            settingsSection,
                            const SizedBox(
                                height: InavWebMetrics.sectionGap),
                            multiSection,
                            const SizedBox(
                                height: InavWebMetrics.sectionGap),
                            homeSection,
                            if (p.selectedWaypoint != null) ...[
                              const SizedBox(
                                  height: InavWebMetrics.sectionGap),
                              pointEditSection,
                            ],
                            const SizedBox(
                                height: InavWebMetrics.sectionGap),
                            listSection,
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            mapSection,
                            const SizedBox(height: InavWebMetrics.sectionGap),
                            elevationSection,
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),
              InavMissionSafehomeSection(
                provider: p,
                readOnly: readOnly,
              ),
              const SizedBox(height: 8),
              InavMissionGeozoneSection(
                provider: p,
                readOnly: readOnly,
                currentCenter: () => _missionMapController.camera.center,
              ),
              const SizedBox(height: 8),
              InavMissionFwApproachSection(
                provider: p,
                readOnly: readOnly,
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // 动作菜单的事件实现（官方 `mission_control.js:3893-4160`）
  // ---------------------------------------------------------------------------

  void _toast(BuildContext context, String msg) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg, style: const TextStyle(fontSize: AgcType.bodySmall)),
        duration: const Duration(seconds: 2),
      ));
  }

  /// 官方「Do you really want to delete all points?」（`confirm_delete_all_points`）。
  Future<bool> _confirmClear(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_missionText(context,
            zh: '确认清空航点', en: 'Confirm clearing waypoints')),
        content: Text(
          _missionText(context,
              zh: '确实要删除全部航点吗？', en: 'Do you really want to delete all points?'),
          style: const TextStyle(fontSize: AgcType.bodySmall),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(AppText.ui('取消'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(AppText.ui('确定'))),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _loadMissionFile(BuildContext context, InavMissionProvider p,
      {required bool readOnly}) async {
    if (readOnly || p.isLoading) return;
    if (p.waypoints.isNotEmpty && !await _confirmClear(context)) return;
    final ok = await p.loadMissionFileFromDisk();
    if (!context.mounted) return;
    if (!ok) {
      if (p.error != null) {
        _toast(context,
            '${_missionText(context, zh: '读取任务文件失败：', en: 'Failed to read mission file: ')}${p.error}');
      }
      return;
    }
    _toast(
        context,
        _missionText(context,
            zh: '已载入 ${p.filename ?? ''}',
            en: 'Loaded ${p.filename ?? ''}'));
  }

  Future<void> _saveMissionFile(
      BuildContext context, InavMissionProvider p) async {
    if (p.waypoints.isEmpty) {
      _toast(
          context,
          _missionText(context,
              zh: '没有可保存的航点！', en: 'No waypoints to save !'));
      return;
    }
    LatLng? center;
    double? zoom;
    try {
      center = _missionMapController.camera.center;
      zoom = _missionMapController.camera.zoom;
    } catch (_) {
      // 地图尚未挂载（手机端首屏在布局阶段）时忽略，文件里就不写 cx/cy/zoom。
    }
    final name = await p.saveMissionFileToDisk(
        centerLat: center?.latitude,
        centerLon: center?.longitude,
        zoom: zoom?.round());
    if (!context.mounted) return;
    if (name != null) {
      _toast(
          context,
          _missionText(
              context, zh: '已保存 $name', en: 'Saved $name'));
    } else if (p.error != null) {
      _toast(context,
          '${_missionText(context, zh: '写入任务文件失败：', en: 'Failed to write mission file: ')}${p.error}');
    }
  }

  Future<void> _loadFromFc(BuildContext context, InavMissionProvider p,
      {bool eeprom = false}) async {
    if (p.isLoading) return;
    if (p.waypoints.isNotEmpty && !await _confirmClear(context)) return;
    await p.load(fromEeprom: eeprom);
  }

  Future<void> _saveToFc(BuildContext context, InavMissionProvider p,
      {required bool eeprom}) async {
    if (p.waypoints.isEmpty) {
      _toast(
          context,
          _missionText(context,
              zh: '没有可保存的航点！', en: 'No waypoints to save !'));
      return;
    }
    await p.save(toEeprom: eeprom);
    if (!context.mounted) return;
    if (p.error == null) {
      _toast(
          context,
          _missionText(context,
              zh: '已写入飞控', en: 'Saved to flight controller'));
    }
  }

  Future<void> _removeAll(BuildContext context, InavMissionProvider p) async {
    if (p.waypoints.isEmpty) return;
    if (!await _confirmClear(context)) return;
    if (!context.mounted) return;
    p.removeAllWaypoints();
  }

  /// 「地图居中到飞机」。官方用遥测里最后一次 GPS fix（`mission_control.js:3992-3999`），
  /// 我方按需读一次 `MSP_RAW_GPS`（`mission_provider.currentPosition()`），
  /// 不做后台轮询，避免和任务页的串口队列抢带宽。
  Future<void> _centerOnDrone(
      BuildContext context, InavMissionProvider p) async {
    final pos = await p.currentPosition();
    if (!context.mounted) return;
    if (pos == null) {
      _toast(
          context,
          _missionText(context,
              zh: '尚未取得 GPS 定位', en: 'No GPS fix available yet'));
      return;
    }
    _missionMapController.move(
        LatLng(pos.latE7 / 10000000.0, pos.lonE7 / 10000000.0),
        _missionMapController.camera.zoom);
  }

  /// 「居中对齐到地图中心」设置计划起飞点（官方 `mission_control.js:3839-3845`：
  /// 读 `map.getView().getCenter()` 写进 HOME，再重画并重画剖面）。
  Future<void> _useMapCenterForHome(InavMissionProvider p) async {
    LatLng center;
    try {
      center = _missionMapController.camera.center;
    } catch (_) {
      return; // 地图还没挂载（首帧）时忽略
    }
    await p.setHomePosition(
        latDeg: center.latitude, lonDeg: center.longitude);
    if (!mounted) return;
    _toast(
        context,
        _missionText(context,
            zh: '起飞点已设为地图中心', en: 'Home set to map center'));
  }

  /// 地址搜索。官方弹窗里直接 query Nominatim（`mission_control.js:3911-3990`），
  /// 命中后 `map.getView().setCenter(...)`，不弹航点。
  Future<void> _searchAddress(BuildContext context) async {
    final controller = TextEditingController();
    final query = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_missionText(context,
            zh: '搜索地址', en: 'Search for location')),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InavWebInputDecorations.outlined(
              labelText: _missionText(context,
                  zh: '地址、城市或坐标', en: 'Address, city or coordinates')),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(AppText.ui('取消'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text),
              child: Text(_missionText(context, zh: '搜索', en: 'Search'))),
        ],
      ),
    );
    controller.dispose();
    final q = query?.trim() ?? '';
    if (q.isEmpty) return;

    LatLng? hit;
    String? label;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8);
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'format': 'json',
        'q': q,
        'limit': '1',
      });
      final req = await client.getUrl(uri);
      // Nominatim 使用条款要求带可识别的 UA。
      req.headers.set('User-Agent', 'AGC-GroundControl/1.0');
      final resp = await req.close();
      final body = await resp.transform(utf8.decoder).join();
      final list = jsonDecode(body);
      if (list is List && list.isNotEmpty) {
        final first = list.first as Map<String, dynamic>;
        final lat = double.tryParse('${first['lat']}');
        final lon = double.tryParse('${first['lon']}');
        if (lat != null && lon != null) {
          hit = LatLng(lat, lon);
          label = first['display_name']?.toString();
        }
      }
    } catch (_) {
      if (context.mounted) {
        _toast(
            context,
            _missionText(context,
                zh: '搜索失败，请检查网络', en: 'Search failed, check your connection'));
      }
      return;
    } finally {
      client.close(force: true);
    }
    if (!context.mounted) return;
    if (hit == null) {
      _toast(context,
          _missionText(context, zh: '未找到该地址', en: 'Address not found'));
      return;
    }
    _missionMapController.move(hit, _missionMapController.camera.zoom);
    _toast(
        context,
        '${_missionText(context, zh: '找到：', en: 'Found: ')}${label ?? ''}');
  }

  /// 官方 `MWNP.WPTYPE` 名称（`js/mwnp.js:6-15`）。
  ///
  /// 之前这里 4/8 写反了（4 是 RTH、8 是 LAND），列表里「降落」点显示成 RTH，
  /// 本轮随航点编辑区块一起按 mwnp.js 校正。
  static String _actionName(int action) {
    switch (action) {
      case 1:
        return 'WAYPOINT';
      case 3:
        return 'PH_TIME';
      case 4:
        return 'RTH';
      case 5:
        return 'POI';
      case 6:
        return 'JUMP';
      case 7:
        return 'SET_HEAD';
      case 8:
        return 'LAND';
      default:
        return action.toString();
    }
  }
}

class _InavMissionMap extends StatefulWidget {
  final MapController mapController;
  final List<InavWaypoint> waypoints;
  final bool readOnly;
  final List<InavGeoLayer> geoLayers;
  final void Function(double lat, double lon)? onMapTap;
  final void Function(int index)? onWaypointTap;

  /// 计划起飞点（官方 `HOME`，`mission_control.js:1243-1300 renderHomeOnMap()`）。
  /// 为 null 表示还没设（官方此时也不画）。
  final double? homeLat;
  final double? homeLon;

  /// 地理围栏（官方 `mission_control.js:1038-1083` 的 geozone 图层）。
  final List<InavGeozone> geozones;

  /// 返航点（官方 `:845-901` 的 safehome 图标 + 双虚线圆）。
  final List<InavSafehome> safehomes;

  const _InavMissionMap({
    required this.mapController,
    required this.waypoints,
    required this.readOnly,
    this.geoLayers = const [],
    this.onMapTap,
    this.onWaypointTap,
    this.homeLat,
    this.homeLon,
    this.geozones = const [],
    this.safehomes = const [],
  });

  @override
  State<_InavMissionMap> createState() => _InavMissionMapState();
}

class _InavMissionMapState extends State<_InavMissionMap> {
  static const LatLng _defaultCenter = LatLng(39.9042, 116.4074);

  /// 瓦片 provider 跨 rebuild 复用（同 GPS 页）：任务页每次航点变更/遥测刷新
  /// 都会重建地图，不传 cache 就会每次新建一套 `CachedTileProvider`
  /// （各带 Dio 与瓦片缓存），内存会随操作次数一路涨。
  final Map<String, TileProvider> _tileProviders = {};

  List<TileLayer>? _cachedLayers;
  MapSourceType? _cachedSource;
  int? _cachedLayerType;

  List<TileLayer> _tileLayers() {
    final source =
        loadMapSourceFromStorage(StorageService().getMapSourceIndex());
    final layerType =
        loadMapLayerTypeFromStorage(StorageService().getMapLayerType());
    final cached = _cachedLayers;
    if (cached != null &&
        source == _cachedSource &&
        layerType == _cachedLayerType) {
      return cached;
    }
    _cachedSource = source;
    _cachedLayerType = layerType;
    return _cachedLayers = buildStandardMapTileLayers(
      mapSource: source,
      mapLayerType: layerType,
      layerKeyPrefix: 'mission',
      tileProviderCache: _tileProviders,
    );
  }

  /// OpenLayers 默认矢量样式的描边色（`ol/style/Stroke` 默认 `#3399CC`，
  /// 填充 `rgba(255,255,255,0.2)`）。官方图层没有独立的颜色字段
  /// （`saveLayerToDisk()` 只存 name/layer_data/visible），所以统一用它。
  static const Color _layerStroke = Color(0xFF3399CC);
  static const Color _layerFill = Color(0x33FFFFFF);

  /// 把用户图层拆成 flutter_map 的各绘制层。
  List<Widget> _buildGeoLayers() {
    final polygons = <Polygon>[];
    final lines = <Polyline>[];
    final points = <LatLng>[];
    for (final layer in widget.geoLayers) {
      if (!layer.visible) continue;
      for (final f in layer.features) {
        switch (f.geometry) {
          case InavGeoGeometry.polygon:
            if (f.points.length >= 3) {
              polygons.add(Polygon(
                points: f.points,
                color: _layerFill,
                borderColor: _layerStroke,
                borderStrokeWidth: 1.5,
              ));
            }
          case InavGeoGeometry.line:
            if (f.points.length >= 2) {
              lines.add(Polyline(
                points: f.points,
                color: _layerStroke,
                strokeWidth: 1.5,
              ));
            }
          case InavGeoGeometry.point:
            points.addAll(f.points);
        }
      }
    }
    return [
      if (polygons.isNotEmpty) PolygonLayer(polygons: polygons),
      if (lines.isNotEmpty) PolylineLayer(polylines: lines),
      if (points.isNotEmpty)
        MarkerLayer(
          markers: [
            for (final p in points)
              Marker(
                point: p,
                width: 8,
                height: 8,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    color: _layerStroke,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
    ];
  }

  /// 圆周近似点（半径单位米）。
  static List<LatLng> _circlePoints(double lat, double lon, double meters,
      {int segments = 64}) {
    const earth = 6378137.0;
    final dLat = meters / earth * 180 / math.pi;
    final dLon = dLat / math.cos(lat * math.pi / 180).abs().clamp(0.01, 1.0);
    return [
      for (var i = 0; i < segments; i++)
        LatLng(
          lat + dLat * math.cos(2 * math.pi * i / segments),
          lon + dLon * math.sin(2 * math.pi * i / segments),
        ),
    ];
  }

  /// 地理围栏 + 返航点图层。
  ///
  /// 官方配色（`mission_control.js:1057 / 1077`）：排他 `#E62121`、
  /// 包容 `#1DBE0A`，线宽 3；safehome 用 `#88CC3E`。之前我方地图上
  /// **一张围栏都看不到**，规划结果不可视。
  List<Widget> _buildFlightPlanLayers() {
    final polygons = <Polygon>[];
    final markers = <Marker>[];

    for (final z in widget.geozones) {
      final color = z.type == InavGeozoneType.exclusive
          ? const Color(0xFFE62121)
          : const Color(0xFF1DBE0A);
      final pts = z.vertices
          .where((v) => v.latE7 != 0 || v.lonE7 != 0)
          .map((v) => LatLng(v.latDeg, v.lonDeg))
          .toList();
      if (z.shape == InavGeozoneShape.circular) {
        if (pts.isEmpty || z.radius <= 0) continue;
        // 固件里的 radius 是厘米（`navigation_geozone.c` 与 cm 距离比较）。
        polygons.add(Polygon(
          points: _circlePoints(pts.first.latitude, pts.first.longitude,
              z.radius / 100.0),
          color: color.withValues(alpha: 0.06),
          borderColor: color,
          borderStrokeWidth: 3,
        ));
      } else {
        if (pts.length < 3) continue;
        polygons.add(Polygon(
          points: pts,
          color: color.withValues(alpha: 0.06),
          borderColor: color,
          borderStrokeWidth: 3,
        ));
      }
      if (pts.isNotEmpty) {
        markers.add(Marker(
          point: pts.first,
          width: 20,
          height: 20,
          child: Text(
            '${z.index + 1}',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: color,
              shadows: const [Shadow(color: Colors.white, blurRadius: 2)],
            ),
          ),
        ));
      }
    }

    for (final s in widget.safehomes) {
      if (s.isBlank || (s.latE7 == 0 && s.lonE7 == 0)) continue;
      markers.add(Marker(
        point: LatLng(s.latDeg, s.lonDeg),
        width: 26,
        height: 26,
        child: Tooltip(
          message: 'Safehome ${s.index + 1}',
          child: Icon(
            Icons.flight_land,
            size: 22,
            color: const Color(0xFF88CC3E),
            shadows: const [Shadow(color: Colors.white, blurRadius: 2)],
          ),
        ),
      ));
    }

    return [
      if (polygons.isNotEmpty) PolygonLayer(polygons: polygons),
      if (markers.isNotEmpty) MarkerLayer(markers: markers),
    ];
  }

  /// 按 0xA5 分段后逐段连线（每段至少 2 个有效坐标才画）。
  List<Polyline> _segmentPolylines() {
    final out = <Polyline>[];
    for (final seg in inavSplitMissions(widget.waypoints)) {
      final pts = seg
          .where((w) => w.latE7 != 0 || w.lonE7 != 0)
          .map((w) => LatLng(w.latDeg, w.lonDeg))
          .toList();
      if (pts.length < 2) continue;
      out.add(Polyline(
        points: pts,
        strokeWidth: 2.5,
        color: InavWebColors.accent.withValues(alpha: 0.8),
      ));
    }
    return out;
  }

  LatLng _computeCenter() {
    final valid =
        widget.waypoints.where((w) => w.latE7 != 0 || w.lonE7 != 0).toList();
    if (valid.isEmpty) return _defaultCenter;
    double sumLat = 0, sumLon = 0;
    for (final w in valid) {
      sumLat += w.latDeg;
      sumLon += w.lonDeg;
    }
    return LatLng(sumLat / valid.length, sumLon / valid.length);
  }

  @override
  Widget build(BuildContext context) {
    final center = _computeCenter();
    return ClipRRect(
      borderRadius: BorderRadius.circular(AgcRadius.sm),
      child: SizedBox(
        height: InavLayout.of(context).chartHeight(320, min: 200),
        child: Stack(
          children: [
            Positioned.fill(
              key: ValueKey('mission-map-$_mapEpoch'),
              child: _buildMap(context, center),
            ),
            // 底图连续失败时把原因画出来（同 GPS 页）。
            Positioned(
              left: 8,
              bottom: 8,
              child: InavMapTileErrorBanner(
                onRetry: () => setState(() => _mapEpoch++),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 点「重试」时自增，用来给地图换 key 强制重建（重新发起瓦片请求）。
  int _mapEpoch = 0;

  Widget _buildMap(BuildContext context, LatLng center) {
    return FlutterMap(
          mapController: widget.mapController,
          options: MapOptions(
            initialCenter: center,
            initialZoom: 14,
            minZoom: 3,
            maxZoom: 18,
            interactionOptions:
                const InteractionOptions(flags: InteractiveFlag.all),
            onTap: (tapPosition, point) {
              if (!widget.readOnly && widget.onMapTap != null) {
                widget.onMapTap!(point.latitude, point.longitude);
              }
            },
          ),
          children: [
            // 官方 mission_control.js 用 OSM；国内直连 tile.openstreetmap.org
            // 经常返回 400/超时导致整块底图空白。改用与主地图一致的、用户在
            // 「地图设置」里选的源（默认天地图），并复用同一套瓦片缓存。
            ..._tileLayers(),
            // 官方 `map.addLayer(vectorLayer)` 把用户图层追加在底图之上；
            // 航点/航线仍画在最上层，避免被轨迹覆盖。
            ..._buildGeoLayers(),
            // 围栏 / 返航点（官方图层顺序：geozone → safehome → 航线 → 航点）。
            ..._buildFlightPlanLayers(),
            // 航线按**任务段**分别连线：多任务时若把全部航点串成一条线，
            // 会在第 N 段末点与第 N+1 段首点之间画出一条并不存在的航段
            // （官方 `mission_control.js:1235-1300` 每个任务段的 marker 各自成层）。
            if (_segmentPolylines().isNotEmpty)
              PolylineLayer(polylines: _segmentPolylines()),
            // 计划起飞点（官方 `renderHomeOnMap()`，`:1243-1250`）。
            if (widget.homeLat != null && widget.homeLon != null)
              MarkerLayer(
                markers: [
                  Marker(
                    point: LatLng(widget.homeLat!, widget.homeLon!),
                    width: 28,
                    height: 28,
                    child: const Tooltip(
                      message: 'Home',
                      child: Icon(
                        Icons.home,
                        size: 24,
                        color: Color(0xFF2E7D32),
                        shadows: [
                          Shadow(color: Colors.white, blurRadius: 2),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            MarkerLayer(
              markers: [
                for (int i = 0; i < widget.waypoints.length; i++)
                  if (widget.waypoints[i].latE7 != 0 ||
                      widget.waypoints[i].lonE7 != 0)
                    Marker(
                      point: LatLng(widget.waypoints[i].latDeg,
                          widget.waypoints[i].lonDeg),
                      width: 32,
                      height: 32,
                      child: GestureDetector(
                        onTap: () => widget.onWaypointTap?.call(i),
                        child: Container(
                          decoration: BoxDecoration(
                            color: InavWebColors.accent,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                            boxShadow: [
                              BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.3),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2)),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '${widget.waypoints[i].number}',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: AgcType.bodySmall,
                                fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          ],
        );
  }
}
