import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../../models/inav/inav_mission_models.dart';
import '../../../providers/inav/mission_provider.dart';
import '../../../utils/app_text.dart';
import 'inav_confirm_dialog.dart';
import 'inav_web_metrics.dart';
import 'inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 这些输入框都放在已有标签的表格里，装饰器不要再画浮动 label
/// （否则输入框会被顶高，密度和官方 24px 对不上）。
const InputDecoration _denseDecoration = InputDecoration(
  isDense: true,
  contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
  border: OutlineInputBorder(),
);

/// Safehome 区块（官方 `tabs/mission_control.html#missionPlannerSafehome`）。
///
/// 与航点不同，Safehome **不是** 走任务协议，而是 8 个独立槽位：
/// `MSP2_INAV_SAFEHOME(0x2038)` 逐个读、`MSP2_INAV_SET_SAFEHOME(0x2039)` 逐个写，
/// 最后 `MSP_EEPROM_WRITE` 落盘。所以它有独立的加载/保存按钮，不跟航点混在一起。
class InavMissionSafehomeSection extends StatefulWidget {
  final InavMissionProvider provider;
  final bool readOnly;

  const InavMissionSafehomeSection({
    super.key,
    required this.provider,
    required this.readOnly,
  });

  @override
  State<InavMissionSafehomeSection> createState() =>
      _InavMissionSafehomeSectionState();
}

class _InavMissionSafehomeSectionState
    extends State<InavMissionSafehomeSection> {
  @override
  void initState() {
    super.initState();
    final p = widget.provider;
    if (!p.safehomeLoaded && !p.safehomeBusy) {
      WidgetsBinding.instance.addPostFrameCallback((_) => p.loadSafehomes());
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.provider;

    return InavWebSection(
      title: AppText.ui('返航点（Safehome）'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _toolbar(p),
          const SizedBox(height: 6),
          if (p.safehomeError != null) ...[
            InavWebWarning(text: p.safehomeError!),
            const SizedBox(height: 6),
          ],
          if (p.safehomeBusy)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          if (!p.safehomeLoaded && !p.safehomeBusy)
            Text(
              AppText.tr('尚未读取返航点', 'Safehomes not loaded yet'),
              style: const TextStyle(
                  fontSize: 11, color: InavWebColors.textSecondary),
            )
          else
            InavWebTable(
              columns: [
                AppText.tr('槽位', 'Slot'),
                AppText.tr('启用', 'Enabled'),
                AppText.tr('纬度', 'Latitude'),
                AppText.tr('经度', 'Longitude'),
                '',
              ],
              columnFlex: const [0.5, 0.7, 1.4, 1.4, 1.0],
              rows: [
                for (var i = 0; i < p.safehomes.length; i++)
                  _row(context, i, p.safehomes[i]),
              ],
            ),
          const SizedBox(height: 4),
          Text(
            AppText.tr(
              '返航点用于「最近 Safehome」返航；坐标留空并取消启用即可清空该槽位。',
              'Safehomes are used for nearest-safehome RTH. Clear the '
                  'coordinates and disable the slot to erase it.',
            ),
            style: const TextStyle(
                fontSize: 11, color: InavWebColors.textSecondary),
          ),
        ],
      ),
    );
  }

  /// 按钮放进内容区顶部而不是标题条：标题条只有 27px，塞 28px 按钮会溢出。
  Widget _toolbar(InavMissionProvider p) {
    // 手机 390 宽下 3~4 颗按钮放不进一行，用 Wrap 换行（计划 A6）。
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        InavWebOutlinedButton(
          label: AppText.tr('重新读取', 'Reload'),
          icon: Icons.refresh,
          onPressed: p.safehomeBusy ? null : () => p.loadSafehomes(),
        ),
        InavWebPrimaryButton(
          label: AppText.tr('写入飞控', 'Write to FC'),
          icon: Icons.upload,
          onPressed:
              (widget.readOnly || p.safehomeBusy || !p.hasSafehomeChanges)
                  ? null
                  : () => p.saveSafehomes(),
        ),
        InavWebOutlinedButton(
          label: AppText.tr('写入并保存', 'Write & save'),
          icon: Icons.save,
          onPressed:
              (widget.readOnly || p.safehomeBusy || !p.hasSafehomeChanges)
                  ? null
                  : () => p.saveSafehomes(toEeprom: true),
        ),
        if (p.hasSafehomeChanges) ...[
          const Text('•',
              style: TextStyle(fontSize: 14, color: InavWebColors.warningText)),
          Text(AppText.tr('未保存', 'Unsaved'),
              style: const TextStyle(
                  fontSize: 11, color: InavWebColors.warningText)),
        ],
      ],
    );
  }

  List<Widget> _row(BuildContext context, int i, InavSafehome sh) {
    final p = widget.provider;
    final ro = widget.readOnly || p.safehomeBusy;
    return [
      Text('${sh.index}', style: const TextStyle(fontSize: 11)),
      Checkbox(
        value: sh.enabled,
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        onChanged: ro ? null : (v) => p.updateSafehome(i, sh.copyWith(enabled: v ?? false)),
      ),
      _coordField(
        key: ValueKey('sh-lat-$i-${sh.latE7}'),
        value: sh.latDeg,
        enabled: !ro,
        onChanged: (deg) =>
            p.updateSafehome(i, sh.copyWith(latE7: (deg * 10000000).round())),
      ),
      _coordField(
        key: ValueKey('sh-lon-$i-${sh.lonE7}'),
        value: sh.lonDeg,
        enabled: !ro,
        onChanged: (deg) =>
            p.updateSafehome(i, sh.copyWith(lonE7: (deg * 10000000).round())),
      ),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: AppText.tr('用当前位置', 'Use current position'),
            icon: const Icon(Icons.my_location, size: 16),
            visualDensity: VisualDensity.compact,
            onPressed: ro ? null : () => p.useCurrentPositionForSafehome(i),
          ),
          if (sh.isBlank)
            const Text('—',
                style: TextStyle(
                    fontSize: 11, color: InavWebColors.textSecondary)),
        ],
      ),
    ];
  }

  Widget _coordField({
    required Key key,
    required double value,
    required bool enabled,
    required ValueChanged<double> onChanged,
  }) {
    return SizedBox(
      height: InavWebMetrics.controlHeight,
      child: TextFormField(
        key: key,
        initialValue: value == 0 ? '' : value.toStringAsFixed(7),
        enabled: enabled,
        style: const TextStyle(fontSize: 11),
        keyboardType: const TextInputType.numberWithOptions(
            decimal: true, signed: true),
        decoration: _denseDecoration,
        onChanged: (s) {
          final v = double.tryParse(s.trim());
          if (v != null) onChanged(v);
        },
      ),
    );
  }
}

/// Geozone 区块（官方 `tabs/mission_control.html#missionPlannerGeozones`）。
///
/// 数据通路：`MSP2_INAV_GEOZONE(0x2210)` / `MSP2_INAV_GEOZONE_VERTEX(0x2212)` 读，
/// `MSP2_INAV_SET_GEOZONE(0x2211)` / `MSP2_INAV_SET_GEOZONE_VERTICE(0x2213)` 写。
///
/// 圈位上限 63、顶点总数上限 126（固件 `MAX_GEOZONES_IN_CONFIG` /
/// geozone 顶点池）。**圆形围栏只占 1 个顶点**，半径存在顶点 0 的尾部 4 字节，
/// 固件在 `SET_GEOZONE_VERTEX` 里把 `vertexId+1` 当半径写进去。
class InavMissionGeozoneSection extends StatefulWidget {
  final InavMissionProvider provider;
  final bool readOnly;

  /// 取当前地图中心（新增围栏时把圆心放在用户正在看的位置）。
  /// 官方 `mission_control.js:1183` 用的是 `map.getCenter()`。
  final LatLng? Function()? currentCenter;

  const InavMissionGeozoneSection({
    super.key,
    required this.provider,
    required this.readOnly,
    this.currentCenter,
  });

  @override
  State<InavMissionGeozoneSection> createState() =>
      _InavMissionGeozoneSectionState();
}

class _InavMissionGeozoneSectionState extends State<InavMissionGeozoneSection> {
  @override
  void initState() {
    super.initState();
    final p = widget.provider;
    if (!p.geozoneLoaded && !p.geozoneBusy) {
      WidgetsBinding.instance.addPostFrameCallback((_) => p.loadGeozones());
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.provider;
    final ro = widget.readOnly;
    final usedVertices = p.geozones.fold<int>(0, (a, z) => a + z.vertexCount);

    return InavWebSection(
      title: AppText.ui('地理围栏（Geozone）'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _toolbar(p),
          const SizedBox(height: 6),
          if (p.geozoneError != null) ...[
            InavWebWarning(text: p.geozoneError!),
            const SizedBox(height: 6),
          ],
          Text(
            '${AppText.tr('围栏', 'Zones')}：${p.geozones.length}/'
            '${InavMissionLimits.maxGeozones}    '
            '${AppText.tr('顶点', 'Vertices')}：$usedVertices/'
            '${InavMissionLimits.maxGeozoneVertices}',
            style: const TextStyle(
                fontSize: 11, color: InavWebColors.textSecondary),
          ),
          const SizedBox(height: 4),
          if (p.geozoneBusy)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          if (p.geozoneLoaded && p.geozones.isEmpty)
            Text(
              AppText.tr('飞控里没有围栏', 'No geozones on the flight controller'),
              style: const TextStyle(
                  fontSize: 11, color: InavWebColors.textSecondary),
            ),
          for (var i = 0; i < p.geozones.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: _ZoneCard(
                provider: p,
                index: i,
                zone: p.geozones[i],
                readOnly: ro || p.geozoneBusy,
              ),
            ),
        ],
      ),
    );
  }

  Widget _toolbar(InavMissionProvider p) {
    final ro = widget.readOnly;
    // 手机 390 宽下 4 颗按钮必然溢出，用 Wrap 换行（计划 A6）。
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        InavWebOutlinedButton(
          label: AppText.tr('重新读取', 'Reload'),
          icon: Icons.refresh,
          onPressed: p.geozoneBusy ? null : () => p.loadGeozones(),
        ),
        InavWebOutlinedButton(
          label: AppText.tr('新增围栏', 'Add zone'),
          icon: Icons.add,
          onPressed: (ro ||
                  p.geozoneBusy ||
                  p.geozones.length >= InavMissionLimits.maxGeozones)
              ? null
              : () {
                  final c = widget.currentCenter?.call();
                  p.addGeozone(
                    centerLatE7: c == null ? null : (c.latitude * 1e7).round(),
                    centerLonE7: c == null ? null : (c.longitude * 1e7).round(),
                  );
                },
        ),
        InavWebPrimaryButton(
          label: AppText.tr('写入飞控', 'Write to FC'),
          icon: Icons.upload,
          // 官方 `mission_control.js:3730-3747`：先拒非法围栏，再确认
          // 「是否保存并重启？」，然后 saveGeozones → saveToEeprom(250) → reboot。
          // 之前这里既没确认也没写 EEPROM、更没重启 —— 保存完重启即丢。
          onPressed: (ro || p.geozoneBusy || !p.hasGeozoneChanges)
              ? null
              : () async {
                  final zones = p.geozones;
                  final invalid = zones.any((z) => z.isCircular
                      ? z.radius <= 0
                      : z.vertices.length < 3);
                  if (invalid) {
                    if (!mounted) return;
                    await showDialog<void>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        content: Text(AppText.tr(
                            '无法保存地理区域：无效区域', 'Unable to save: invalid zone')),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            child: Text(AppText.tr('确定', 'OK')),
                          ),
                        ],
                      ),
                    );
                    return;
                  }
                  if (!mounted) return;
                  final ok = await inavConfirm(
                    context,
                    title: AppText.tr('保存围栏', 'Save geozones'),
                    message: AppText.tr(
                        '是否保存并重启？', 'Save to EEPROM and reboot?'),
                  );
                  if (!ok) return;
                  await p.saveGeozones(toEeprom: true);
                  await p.rebootFc();
                },
        ),
        InavWebOutlinedButton(
          label: AppText.tr('写入并保存', 'Write & save'),
          icon: Icons.save,
          onPressed: (ro || p.geozoneBusy || !p.hasGeozoneChanges)
              ? null
              : () => p.saveGeozones(toEeprom: true),
        ),
        if (p.hasGeozoneChanges) ...[
          Text(AppText.tr('未保存', 'Unsaved'),
              style: const TextStyle(
                  fontSize: 11, color: InavWebColors.warningText)),
        ],
      ],
    );
  }
}

class _ZoneCard extends StatelessWidget {
  final InavMissionProvider provider;
  final int index;
  final InavGeozone zone;
  final bool readOnly;

  const _ZoneCard({
    required this.provider,
    required this.index,
    required this.zone,
    required this.readOnly,
  });

  static const List<String> _shapeNames = <String>['圆形', '多边形'];
  static const List<String> _typeNames = <String>['排他（禁止进入）', '包容（限飞出）'];
  static const List<String> _actionNames = <String>['无', '避让', '悬停', '返航'];

  @override
  Widget build(BuildContext context) {
    final v0 = zone.vertices.isNotEmpty
        ? zone.vertices.first
        : const InavGeozoneVertex(number: 0, latE7: 0, lonE7: 0);

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: InavWebColors.panelBorder),
        borderRadius: BorderRadius.circular(InavWebMetrics.radius),
      ),
      padding: const EdgeInsets.all(InavWebMetrics.sectionPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '${AppText.tr('围栏', 'Zone')} ${index + 1}',
                style: const TextStyle(
                    fontSize: AgcType.bodySmall, fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 8),
              Text(
                zone.isCircular
                    ? '${AppText.tr('半径', 'Radius')} ${zone.radius} m'
                    : '${AppText.tr('顶点', 'Vertices')} ${zone.vertexCount}',
                style: const TextStyle(
                    fontSize: 11, color: InavWebColors.textSecondary),
              ),
              const Spacer(),
              IconButton(
                tooltip: AppText.tr('删除围栏', 'Delete zone'),
                icon: const Icon(Icons.delete_outline, size: 16),
                visualDensity: VisualDensity.compact,
                onPressed:
                    readOnly ? null : () => provider.removeGeozone(index),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _dropdown(
                label: AppText.tr('形状', 'Shape'),
                value: zone.shape,
                names: _shapeNames,
                onChanged: readOnly
                    ? null
                    : (v) => provider.updateGeozone(
                          index,
                          v == InavGeozoneShape.circular
                              ? zone.copyWith(
                                  shape: v,
                                  vertices: [v0],
                                  radius: zone.radius == 0 ? 5000 : zone.radius)
                              : zone.copyWith(shape: v, vertices: zone.vertices),
                        ),
              ),
              _dropdown(
                label: AppText.tr('类型', 'Type'),
                value: zone.type,
                names: _typeNames,
                onChanged: readOnly
                    ? null
                    : (v) => provider.updateGeozone(
                        index, zone.copyWith(type: v)),
              ),
              _dropdown(
                label: AppText.tr('触界动作', 'Fence action'),
                value: zone.fenceAction,
                names: _actionNames,
                onChanged: readOnly
                    ? null
                    : (v) => provider.updateGeozone(
                        index, zone.copyWith(fenceAction: v)),
              ),
              _intField(
                key: ValueKey('gz-min-$index-${zone.minAltitude}'),
                // 官方 `locale/zh_CN: geozoneMinAlt` = 「最小高度 (厘米)」。
                // 总线与固件单位都是厘米（`navigation_geozone.c` 直接和
                // `calculateDistance2()` 的 cm 结果比较），标「米」会差 100 倍。
                label: AppText.tr('最小高度（厘米）', 'Min alt (cm)'),
                value: zone.minAltitude,
                enabled: !readOnly,
                onChanged: (v) => provider.updateGeozone(
                    index, zone.copyWith(minAltitude: v)),
              ),
              _intField(
                key: ValueKey('gz-max-$index-${zone.maxAltitude}'),
                label:
                    AppText.tr('最大高度（厘米，0=无限）', 'Max alt (cm, 0 = ∞)'),
                value: zone.maxAltitude,
                enabled: !readOnly,
                onChanged: (v) => provider.updateGeozone(
                    index, zone.copyWith(maxAltitude: v)),
              ),
              // 官方 `tabs/mission_control.html:374-378` 的
              // `#geozoneSeaLevelRef`；读 `mission_control.js:2036`、
              // 写 `:3802-3803` → 围栏载荷 byte 11（`mission_service.dart:353/372`）。
              // 注意别和本文件 FW approach 卡片里的 seaLevelRef 混淆。
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Checkbox(
                    key: ValueKey('gz-sealevel-$index'),
                    value: zone.seaLevelRef != 0,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onChanged: readOnly
                        ? null
                        : (v) => provider.updateGeozone(
                            index,
                            zone.copyWith(seaLevelRef: (v ?? false) ? 1 : 0),
                          ),
                  ),
                  Text(
                    AppText.tr('海拔基准', 'Sea level ref'),
                    style: const TextStyle(
                        fontSize: 11, color: InavWebColors.textSecondary),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (zone.isCircular) ...[
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _intField(
                  key: ValueKey('gz-radius-$index-${zone.radius}'),
                  label: AppText.tr('半径（厘米）', 'Radius (cm)'),
                  value: zone.radius,
                  enabled: !readOnly,
                  onChanged: (v) =>
                      provider.updateGeozone(index, zone.copyWith(radius: v)),
                ),
                _coordField(
                  key: ValueKey('gz-clat-$index-${v0.latE7}'),
                  label: AppText.tr('圆心纬度', 'Center lat'),
                  value: v0.latDeg,
                  enabled: !readOnly,
                  onChanged: (deg) => provider.updateGeozone(
                      index,
                      zone.copyWith(vertices: [
                        v0.copyWith(latE7: (deg * 10000000).round())
                      ])),
                ),
                _coordField(
                  key: ValueKey('gz-clon-$index-${v0.lonE7}'),
                  label: AppText.tr('圆心经度', 'Center lon'),
                  value: v0.lonDeg,
                  enabled: !readOnly,
                  onChanged: (deg) => provider.updateGeozone(
                      index,
                      zone.copyWith(vertices: [
                        v0.copyWith(lonE7: (deg * 10000000).round())
                      ])),
                ),
                InavWebOutlinedButton(
                  label: AppText.tr('用当前位置', 'Use current'),
                  icon: Icons.my_location,
                  onPressed: readOnly
                      ? null
                      : () async {
                          final pos = await provider.currentPosition();
                          if (pos == null) return;
                          provider.updateGeozone(
                              index,
                              zone.copyWith(vertices: [
                                v0.copyWith(latE7: pos.latE7, lonE7: pos.lonE7)
                              ]));
                        },
                ),
              ],
            ),
          ] else
            _PolygonVertices(
              provider: provider,
              index: index,
              zone: zone,
              readOnly: readOnly,
            ),
        ],
      ),
    );
  }

  Widget _dropdown({
    required String label,
    required int value,
    required List<String> names,
    required ValueChanged<int>? onChanged,
  }) {
    return SizedBox(
      width: 150,
      child: Row(
        children: [
          Text('$label ',
              style: const TextStyle(
                  fontSize: 11, color: InavWebColors.textSecondary)),
          Expanded(
            child: SizedBox(
              height: InavWebMetrics.controlHeight,
              child: DropdownButtonFormField<int>(
                // 用 value 而不是 initialValue：形状/类型切换后要跟着 provider
                // 重新渲染，initialValue 只在首帧生效会显示成旧值。
                // ignore: deprecated_member_use
                value: value.clamp(0, names.length - 1),
                isExpanded: true,
                style: const TextStyle(fontSize: 11),
                decoration: _denseDecoration,
                items: [
                  for (var i = 0; i < names.length; i++)
                    DropdownMenuItem<int>(
                        value: i,
                        child: Text(names[i],
                            style: const TextStyle(fontSize: 11),
                            overflow: TextOverflow.ellipsis)),
                ],
                onChanged: onChanged == null
                    ? null
                    : (v) {
                        if (v != null) onChanged(v);
                      },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _intField({
    required Key key,
    required String label,
    required int value,
    required bool enabled,
    required ValueChanged<int> onChanged,
  }) {
    return SizedBox(
      width: 190,
      child: Row(
        children: [
          Text('$label ',
              style: const TextStyle(
                  fontSize: 11, color: InavWebColors.textSecondary)),
          Expanded(
            child: SizedBox(
              height: InavWebMetrics.controlHeight,
              child: TextFormField(
                key: key,
                initialValue: '$value',
                enabled: enabled,
                style: const TextStyle(fontSize: 11),
                keyboardType:
                    const TextInputType.numberWithOptions(signed: true),
                decoration: _denseDecoration,
                onChanged: (s) {
                  final v = int.tryParse(s.trim());
                  if (v != null) onChanged(v);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _coordField({
    required Key key,
    required String label,
    required double value,
    required bool enabled,
    required ValueChanged<double> onChanged,
  }) {
    return SizedBox(
      width: 230,
      child: Row(
        children: [
          Text('$label ',
              style: const TextStyle(
                  fontSize: 11, color: InavWebColors.textSecondary)),
          Expanded(
            child: SizedBox(
              height: InavWebMetrics.controlHeight,
              child: TextFormField(
                key: key,
                initialValue: value == 0 ? '' : value.toStringAsFixed(7),
                enabled: enabled,
                style: const TextStyle(fontSize: 11),
                keyboardType: const TextInputType.numberWithOptions(
                    decimal: true, signed: true),
                decoration: _denseDecoration,
                onChanged: (s) {
                  final v = double.tryParse(s.trim());
                  if (v != null) onChanged(v);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 多边形围栏的顶点表。多边形至少 3 个顶点，官方在少于 3 个点时不允许保存。
class _PolygonVertices extends StatelessWidget {
  final InavMissionProvider provider;
  final int index;
  final InavGeozone zone;
  final bool readOnly;

  const _PolygonVertices({
    required this.provider,
    required this.index,
    required this.zone,
    required this.readOnly,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              '${AppText.tr('顶点', 'Vertices')}（${zone.vertexCount}）',
              style: const TextStyle(fontSize: 11),
            ),
            const SizedBox(width: 8),
            InavWebOutlinedButton(
              label: AppText.tr('加顶点', 'Add vertex'),
              icon: Icons.add,
              onPressed: readOnly ? null : () => _addVertex(),
            ),
            if (zone.vertexCount < 3) ...[
              const SizedBox(width: 8),
              Text(
                AppText.tr('少于 3 个顶点，飞控会拒绝', 'Under 3 vertices is rejected'),
                style: const TextStyle(
                    fontSize: 11, color: InavWebColors.warningText),
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        InavWebTable(
          columns: [
            '#',
            AppText.tr('纬度', 'Latitude'),
            AppText.tr('经度', 'Longitude'),
            '',
          ],
          columnFlex: const [0.4, 1.6, 1.6, 0.6],
          rows: [
            for (var v = 0; v < zone.vertices.length; v++)
              [
                Text('$v', style: const TextStyle(fontSize: 11)),
                _cell(
                  key: ValueKey('gz-$index-v$v-lat-${zone.vertices[v].latE7}'),
                  value: zone.vertices[v].latDeg,
                  onChanged: (deg) => _setVertex(
                      v, zone.vertices[v].copyWith(latE7: (deg * 10000000).round())),
                ),
                _cell(
                  key: ValueKey('gz-$index-v$v-lon-${zone.vertices[v].lonE7}'),
                  value: zone.vertices[v].lonDeg,
                  onChanged: (deg) => _setVertex(
                      v, zone.vertices[v].copyWith(lonE7: (deg * 10000000).round())),
                ),
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline, size: 15),
                  visualDensity: VisualDensity.compact,
                  tooltip: AppText.tr('删除顶点', 'Remove vertex'),
                  onPressed: readOnly || zone.vertexCount <= 3
                      ? null
                      : () => _removeVertex(v),
                ),
              ],
          ],
        ),
      ],
    );
  }

  Widget _cell({
    required Key key,
    required double value,
    required ValueChanged<double> onChanged,
  }) {
    return SizedBox(
      height: InavWebMetrics.controlHeight,
      child: TextFormField(
        key: key,
        initialValue: value == 0 ? '' : value.toStringAsFixed(7),
        enabled: !readOnly,
        style: const TextStyle(fontSize: 11),
        keyboardType:
            const TextInputType.numberWithOptions(decimal: true, signed: true),
        decoration: _denseDecoration,
        onChanged: (s) {
          final v = double.tryParse(s.trim());
          if (v != null) onChanged(v);
        },
      ),
    );
  }

  void _setVertex(int v, InavGeozoneVertex vertex) {
    final list = List<InavGeozoneVertex>.from(zone.vertices);
    if (v < 0 || v >= list.length) return;
    list[v] = vertex;
    provider.updateGeozone(index, zone.copyWith(vertices: list));
  }

  void _addVertex() {
    final used = provider.geozones.fold<int>(0, (a, z) => a + z.vertexCount);
    if (used + 1 > InavMissionLimits.maxGeozoneVertices) return;
    final list = List<InavGeozoneVertex>.from(zone.vertices)
      ..add(InavGeozoneVertex(
          number: zone.vertices.length, latE7: 0, lonE7: 0));
    provider.updateGeozone(index, zone.copyWith(vertices: list));
  }

  void _removeVertex(int v) {
    final list = List<InavGeozoneVertex>.from(zone.vertices)..removeAt(v);
    provider.updateGeozone(index, zone.copyWith(vertices: [
      for (var i = 0; i < list.length; i++) list[i].copyWith(number: i),
    ]));
  }
}

/// 固定翼自动进场（官方 `tabs/mission_control.html` 里 Safehome 卡片内的
/// 「FW landing settings」一组字段）。
///
/// 协议：`MSP2_INAV_FW_APPROACH(0x204A)` 读、`MSP2_INAV_SET_FW_APPROACH(0x204B)` 写，
/// 都是 15 字节，槽位上限 `MAX_SAFE_HOMES + 9 = 17`。
/// 只有装了 `USE_FW_AUTOLAND` 的多旋翼/固定翼固件才有这块，读不到就整块隐藏。
class InavMissionFwApproachSection extends StatefulWidget {
  final InavMissionProvider provider;
  final bool readOnly;

  const InavMissionFwApproachSection({
    super.key,
    required this.provider,
    required this.readOnly,
  });

  @override
  State<InavMissionFwApproachSection> createState() =>
      _InavMissionFwApproachSectionState();
}

class _InavMissionFwApproachSectionState
    extends State<InavMissionFwApproachSection> {
  @override
  void initState() {
    super.initState();
    final p = widget.provider;
    if (!p.fwApproachLoaded && !p.fwApproachBusy) {
      WidgetsBinding.instance.addPostFrameCallback((_) => p.loadFwApproaches());
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.provider;
    final ro = widget.readOnly || p.fwApproachBusy;

    return InavWebSection(
      title: AppText.ui('固定翼进场（FW Approach）'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 三个按钮横排需要约 304px，320 宽的手机窗口（内容 286px）会溢出
          // 18px（sweep 抓到 `RenderFlex overflowed by 18 pixels`）。
          // 改用 Wrap：窄屏自动折成两行，宽屏仍是一行。
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              InavWebOutlinedButton(
                label: AppText.tr('重新读取', 'Reload'),
                icon: Icons.refresh,
                onPressed: p.fwApproachBusy ? null : () => p.loadFwApproaches(),
              ),
              InavWebPrimaryButton(
                label: AppText.tr('写入飞控', 'Write to FC'),
                icon: Icons.upload,
                onPressed: (ro || !p.hasFwApproachChanges)
                    ? null
                    : () => p.saveFwApproaches(),
              ),
              InavWebOutlinedButton(
                label: AppText.tr('写入并保存', 'Write & save'),
                icon: Icons.save,
                onPressed: (ro || !p.hasFwApproachChanges)
                    ? null
                    : () => p.saveFwApproaches(toEeprom: true),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (p.fwApproachError != null) ...[
            InavWebWarning(text: p.fwApproachError!),
            const SizedBox(height: 6),
          ],
          if (p.fwApproachLoaded && p.fwApproaches.isEmpty)
            Text(
              AppText.tr('固件未启用自动进场（USE_FW_AUTOLAND）',
                  'Autoland is not enabled on this firmware'),
              style: const TextStyle(
                  fontSize: 11, color: InavWebColors.textSecondary),
            )
          else if (p.fwApproaches.isNotEmpty)
            InavWebTable(
              columns: [
                '#',
                AppText.tr('进场高度', 'Approach alt'),
                AppText.tr('降落高度', 'Land alt'),
                AppText.tr('方向', 'Direction'),
                AppText.tr('航向 1', 'Heading 1'),
                AppText.tr('航向 2', 'Heading 2'),
                AppText.tr('海拔基准', 'Sea level'),
              ],
              columnFlex: const [0.4, 1.2, 1.1, 0.9, 0.9, 0.9, 0.8],
              rows: [
                for (var i = 0; i < p.fwApproaches.length; i++)
                  _row(i, p.fwApproaches[i], ro),
              ],
            ),
        ],
      ),
    );
  }

  List<Widget> _row(int i, InavFwApproach a, bool ro) {
    final p = widget.provider;
    return [
      Text('$i', style: const TextStyle(fontSize: 11)),
      _num(ValueKey('fw-ap-$i-${a.approachAltitude}'), a.approachAltitude, ro,
          (v) => p.updateFwApproach(i, a.copyWith(approachAltitude: v))),
      _num(ValueKey('fw-ld-$i-${a.landAltitude}'), a.landAltitude, ro,
          (v) => p.updateFwApproach(i, a.copyWith(landAltitude: v))),
      SizedBox(
        height: InavWebMetrics.controlHeight,
        child: DropdownButtonFormField<int>(
          // ignore: deprecated_member_use
          value: a.direction == InavFwApproachDirection.right
              ? InavFwApproachDirection.right
              : InavFwApproachDirection.left,
          isExpanded: true,
          style: const TextStyle(fontSize: 11),
          decoration: _denseDecoration,
          items: [
            DropdownMenuItem<int>(
                value: InavFwApproachDirection.left,
                child: Text(AppText.tr('左', 'Left'),
                    style: const TextStyle(fontSize: 11))),
            DropdownMenuItem<int>(
                value: InavFwApproachDirection.right,
                child: Text(AppText.tr('右', 'Right'),
                    style: const TextStyle(fontSize: 11))),
          ],
          onChanged: ro
              ? null
              : (v) {
                  if (v != null) {
                    p.updateFwApproach(i, a.copyWith(direction: v));
                  }
                },
        ),
      ),
      _num(ValueKey('fw-h1-$i-${a.heading1}'), a.heading1, ro,
          (v) => p.updateFwApproach(i, a.copyWith(heading1: v))),
      _num(ValueKey('fw-h2-$i-${a.heading2}'), a.heading2, ro,
          (v) => p.updateFwApproach(i, a.copyWith(heading2: v))),
      Checkbox(
        value: a.seaLevelRef == 1,
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        onChanged: ro
            ? null
            : (v) => p.updateFwApproach(
                i, a.copyWith(seaLevelRef: (v ?? false) ? 1 : 0)),
      ),
    ];
  }

  Widget _num(Key key, int value, bool ro, ValueChanged<int> onChanged) {
    return SizedBox(
      height: InavWebMetrics.controlHeight,
      child: TextFormField(
        key: key,
        initialValue: '$value',
        enabled: !ro,
        style: const TextStyle(fontSize: 11),
        keyboardType: const TextInputType.numberWithOptions(signed: true),
        decoration: _denseDecoration,
        onChanged: (s) {
          final v = int.tryParse(s.trim());
          if (v != null) onChanged(v);
        },
      ),
    );
  }
}
