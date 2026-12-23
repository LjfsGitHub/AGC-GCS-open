import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../models/inav/inav_geo_layer.dart';
import '../../../providers/inav/mission_provider.dart';
import 'inav_web_theme.dart';
import 'inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 任务规划页「地图图层」区块（官方 `mission_control.html:91-110` +
/// `mission_control.js:1546-1710`）。
///
/// 官方 DOM：
/// ```
/// #missionPlannerLayers.gui_box.grey
///   .gui_box_titlebar  "Map Layers" + .btnMenuIcon(show/hide)
///   #layerContent.spacer
///     .btn.save_btn > a#loadGeoFileButton.ic_loadFromFile   ← 载入 KML/GeoJSON/GPX…
///     <hr>
///     #layerListContainer                                    ← 勾选框 + 文件名 + 删除
///     <hr>
///     center 灰字 "or drag & drop GEO files onto the map"
/// ```
class InavMissionLayersSection extends StatefulWidget {
  const InavMissionLayersSection({super.key, required this.provider});

  final InavMissionProvider provider;

  @override
  State<InavMissionLayersSection> createState() =>
      _InavMissionLayersSectionState();
}

class _InavMissionLayersSectionState extends State<InavMissionLayersSection> {
  bool _collapsed = false;
  bool _busy = false;
  String? _notice;

  String _t(BuildContext context, {required String zh, required String en}) {
    final isZh = Localizations.localeOf(context)
        .languageCode
        .toLowerCase()
        .startsWith('zh');
    return isZh ? zh : en;
  }

  Future<void> _pickFiles() async {
    setState(() {
      _busy = true;
      _notice = null;
    });
    String? errorKey;
    var loaded = 0;
    try {
      // 官方过滤器（`mission_control.js:4166-4171`）：GEO Files + All Files；
      // allowMultiple 让用户一次能选多个轨迹文件。
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: inavGeoExtensions,
        allowMultiple: true,
        dialogTitle: 'Load GEO File',
      );
      if (result == null || result.files.isEmpty) return;
      for (final f in result.files) {
        final path = f.path;
        if (path == null) continue;
        final err = await widget.provider.importGeoLayer(File(path));
        if (err != null) {
          errorKey = err;
        } else {
          loaded++;
        }
      }
    } catch (_) {
      errorKey = 'loadError';
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _notice = errorKey;
        });
      }
    }
    if (loaded > 0 && mounted) {
      // 图层加进 map 后立刻把列表刷新出来，跟官方 `updateLayerListUI()` 一致。
      setState(() {});
    }
  }

  Future<void> _confirmRemove(InavGeoLayer layer) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(_t(context,
            zh: '确定要删除这个图层吗？', en: 'Are you sure you want to delete this layer?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_t(context, zh: '取消', en: 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              _t(context, zh: '删除', en: 'Delete'),
              style: const TextStyle(color: Color(0xFFDB250E)),
            ),
          ),
        ],
      ),
    );
    if (ok == true) widget.provider.removeGeoLayer(layer.name);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.provider;
    final layers = p.geoLayers;

    return InavWebSection(
      title: _t(context, zh: '地图图层', en: 'Map Layers'),
      // 官方标题条右侧的 show/hide（`setupShowHidePanel('showHideLayersButton')`）。
      // 标题条只有 27px，只能塞 22px 的紧凑按钮。
      trailing: SizedBox(
        width: 22,
        height: 22,
        child: IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 22, height: 22),
          iconSize: 14,
          tooltip: _t(context,
              zh: _collapsed ? '显示' : '隐藏', en: _collapsed ? 'Show' : 'Hide'),
          icon: Icon(
            _collapsed ? Icons.visibility_off : Icons.visibility,
            color: InavWebColors.textSecondary,
          ),
          onPressed: () => setState(() => _collapsed = !_collapsed),
        ),
      ),
      child: _collapsed
          ? const SizedBox.shrink()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 官方 `.btn.save_btn > a.ic_loadFromFile`：只是图标按钮，
                // 带 title 提示，margin-bottom 10px。
                Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    height: 28,
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _pickFiles,
                      icon: const Icon(Icons.folder_open, size: 15),
                      label: Text(
                        _t(context, zh: '载入 GEO 文件', en: 'Load GEO File'),
                        style: const TextStyle(fontSize: AgcType.bodySmall),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        minimumSize: const Size(0, 28),
                        side: const BorderSide(color: InavWebColors.panelBorder),
                        foregroundColor: InavWebColors.textPrimary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Divider(height: 1, color: InavWebColors.panelBorder),
                if (layers.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      _t(context, zh: '未载入图层', en: 'No layers loaded'),
                      style: const TextStyle(
                        color: Color(0xFF888888),
                        fontSize: AgcType.bodySmall,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  )
                else
                  for (final layer in layers) _row(context, layer),
                if (_notice != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _notice == 'loadError'
                        ? _t(context,
                            zh: '载入 GEO 文件失败，请检查文件格式。',
                            en: 'Error loading GEO file. Please check the file format.')
                        : _t(context,
                            zh: '解析 GEO 文件失败：格式不支持或数据损坏。',
                            en:
                                'Error parsing GEO file. Unsupported format or corrupted data.'),
                    style: const TextStyle(color: Color(0xFFDB250E), fontSize: 11),
                  ),
                ],
                const Divider(height: 1, color: InavWebColors.panelBorder),
                const SizedBox(height: 8),
                // 官方 `layerDragDropHint`
                Text(
                  _t(context,
                      zh: '也可以把 GEO 文件拖到地图上',
                      en: 'or drag & drop GEO files onto the map'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFF888888), fontSize: 11),
                ),
              ],
            ),
    );
  }

  /// 单行图层：勾选框 + 文件名（超长省略） + 删除按钮。
  /// 官方行样式 `padding: 8px 5px; border-bottom: 1px solid #444`。
  Widget _row(BuildContext context, InavGeoLayer layer) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: InavWebColors.panelBorder)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: Checkbox(
              value: layer.visible,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onChanged: (_) => widget.provider.toggleGeoLayer(layer.name),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Tooltip(
              message: '${layer.name}  ·  ${layer.features.length}',
              waitDuration: const Duration(milliseconds: 600),
              child: Text(
                layer.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: AgcType.bodySmall, color: InavWebColors.textPrimary),
              ),
            ),
          ),
          SizedBox(
            width: 24,
            height: 24,
            child: IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 24, height: 24),
              iconSize: 15,
              tooltip: _t(context, zh: '删除图层', en: 'Delete layer'),
              icon: const Icon(Icons.delete_outline,
                  color: Color(0xFFDB250E)),
              onPressed: () => _confirmRemove(layer),
            ),
          ),
        ],
      ),
    );
  }
}
