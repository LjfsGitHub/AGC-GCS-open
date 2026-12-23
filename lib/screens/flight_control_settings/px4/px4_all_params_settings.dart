import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../../providers/telemetry_provider.dart';
import '../../../services/fc_settings_param_manifest.dart';
import '../../../services/parameter_metadata_service.dart';
import '../../../utils/app_text.dart';
import 'px4_param_tile.dart';
import 'px4_settings_scaffold.dart';
import '../../../theme/agc_tokens.dart';

/// PX4 全部参数页（独立分支）。
///
/// 与 AP 版的关键差异：
/// - AP 版含参数导入/导出、位掩码编辑器、AP 根参数树、`SERVOn_FUNCTION` 专表；
/// - PX4 版只做「搜索 + 分组浏览 + 单条编辑」，避免引入 AP 专属语义。
/// 元数据统一走 [ParameterMetadataService]，PX4 不回退到 AP 同名参数
/// （该判断已在 service 内以 `autopilotType == 12` 实现）。
class Px4AllParamsSettings extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;

  const Px4AllParamsSettings({super.key, required this.setParameterSync});

  @override
  State<Px4AllParamsSettings> createState() => _Px4AllParamsSettingsState();
}

class _Px4AllParamsSettingsState extends State<Px4AllParamsSettings> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Px4SettingsScaffold(
      screenId: FcSettingsScreenId.allParameters,
      renderWhenEmpty: false,
      build: (context, params, mavType) {
        final loc = AppLocalizations.of(context)!;
        final scheme = Theme.of(context).colorScheme;

        final q = _query.trim().toUpperCase();
        final names = params.keys
            .map((e) => e.toString())
            .where((n) => q.isEmpty || n.toUpperCase().contains(q))
            .toList()
          ..sort();

        return Column(
          children: [
            // 搜索框
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
              child: TextField(
                controller: _search,
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search, size: 18),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _search.clear();
                            setState(() => _query = '');
                          },
                        ),
                  hintText: AppText.tr('搜索参数名', 'Search parameter name'),
                  border: const OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),

            // 统计
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              child: Row(
                children: [
                  Text(
                    q.isEmpty
                        ? AppText.tr('共 ${names.length} 个参数', '${names.length} parameters')
                        : AppText.tr(
                            '匹配 ${names.length} / ${params.length}',
                            '${names.length} of ${params.length} matched',
                          ),
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: AgcType.bodySmall,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () {
                      final p = Provider.of<TelemetryProvider>(context, listen: false);
                      if (!p.isConnected) return;
                      p.requestParameterList(force: true);
                    },
                    icon: const Icon(Icons.refresh, size: 16),
                    label: Text(
                      loc.refreshParameters,
                      style: const TextStyle(fontSize: AgcType.bodySmall),
                    ),
                  ),
                ],
              ),
            ),

            const Divider(height: 1),

            // 参数列表（虚拟滚动，避免千级参数卡顿）
            Expanded(
              child: names.isEmpty
                  ? Center(
                      child: Text(
                        AppText.tr('无匹配参数', 'No matching parameter'),
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    )
                  : ListView.builder(
                      itemCount: names.length,
                      itemBuilder: (context, index) {
                        final name = names[index];
                        return Px4ParamTile(
                          paramName: name,
                          parameters: params,
                          mavType: mavType,
                          autopilotType: kPx4Autopilot,
                          setParameterSync: widget.setParameterSync,
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
