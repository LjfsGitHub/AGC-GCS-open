import 'package:flutter/material.dart';
import '../../../services/parameter_metadata_service.dart';
import '../../../theme/agc_tokens.dart';
import '../../../widgets/flight_control/fc_settings_ui.dart';
import 'px4_fc_param_helpers.dart';

/// 单参数行（PX4 专属页复用）。
///
/// 视觉对齐 ArduPilot 设置页：左侧参数名 + 中文说明，右侧值胶囊或下拉，
/// 整行可点击编辑。数值项用 [AgcSurface.inputCard] 底，枚举项用下拉。
class Px4ParamTile extends StatelessWidget {
  final String paramName;
  final Map<String, dynamic> parameters;
  final int mavType;
  final int autopilotType;
  final Future<bool> Function(String, double) setParameterSync;

  const Px4ParamTile({
    super.key,
    required this.paramName,
    required this.parameters,
    required this.mavType,
    required this.autopilotType,
    required this.setParameterSync,
  });

  @override
  Widget build(BuildContext context) {
    if (!px4HasParam(parameters, paramName)) {
      return const SizedBox.shrink();
    }

    final scheme = Theme.of(context).colorScheme;
    final locale = Localizations.localeOf(context);
    final meta = ParameterMetadataService.instance.getParameterMetadata(
      paramName,
      mavType: mavType,
      autopilotType: autopilotType,
      locale: locale,
    );
    final desc = meta?.description ??
        px4ParamDescription(
          context,
          paramName,
          mavType: mavType,
          autopilotType: autopilotType,
        );
    final v = px4ParamInt(parameters, paramName);
    final enums = meta?.enumValues;

    // 枚举型：右侧下拉，直接选
    if (enums != null && enums.isNotEmpty) {
      final current = v ?? enums.keys.first;
      final safeValue = enums.containsKey(current) ? current : enums.keys.first;
      return Padding(
        padding: const EdgeInsets.only(bottom: AgcSpacing.sm),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AgcSpacing.md,
            vertical: AgcSpacing.sm,
          ),
          decoration: AgcSurface.inputCard(context),
          child: Row(
            children: [
              Expanded(child: _label(context, paramName, desc)),
              const SizedBox(width: AgcSpacing.sm),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 220),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    isExpanded: true,
                    isDense: true,
                    value: safeValue,
                    dropdownColor: scheme.surfaceContainerHigh,
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: AgcType.body,
                    ),
                    items: enums.entries
                        .map((e) => DropdownMenuItem<int>(
                              value: e.key,
                              child: Text(
                                e.value,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: scheme.onSurface),
                              ),
                            ))
                        .toList(),
                    onChanged: (nv) {
                      if (nv != null) setParameterSync(paramName, nv.toDouble());
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // 数值型：点击整行弹窗编辑
    final display =
        v?.toString() ?? parameters[paramName]?.toString() ?? '—';
    return Padding(
      padding: const EdgeInsets.only(bottom: AgcSpacing.sm),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          onTap: () => _editNumeric(
            context,
            paramName: paramName,
            current: v,
            description: desc,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AgcSpacing.md,
              vertical: AgcSpacing.sm,
            ),
            decoration: AgcSurface.inputCard(context),
            child: Row(
              children: [
                Expanded(child: _label(context, paramName, desc)),
                const SizedBox(width: AgcSpacing.sm),
                _ValuePill(value: display),
                const SizedBox(width: 6),
                Icon(Icons.edit_outlined,
                    size: 14, color: scheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _label(BuildContext context, String name, String? desc) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: scheme.onSurface,
            fontSize: AgcType.body,
            fontWeight: AgcType.semibold,
          ),
        ),
        if (desc != null && desc.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              desc,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: AgcType.caption,
                height: 1.25,
              ),
            ),
          ),
      ],
    );
  }

  /// 数值参数编辑：弹窗输入后写回。
  ///
  /// PX4 大量参数是纯数值（`BAT1_V_DIV`、`MPC_XY_P` 等），只读展示等于不可用。
  Future<void> _editNumeric(
    BuildContext context, {
    required String paramName,
    required int? current,
    String? description,
  }) async {
    final controller = TextEditingController(
      text: current?.toString() ?? parameters[paramName]?.toString() ?? '',
    );
    final original = controller.text;
    final result = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(paramName),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (description != null && description.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(description, style: const TextStyle(fontSize: AgcType.bodySmall)),
              ),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                  decimal: true, signed: true),
              decoration: const InputDecoration(labelText: '值'),
              onSubmitted: (text) {
                final parsed = double.tryParse(text.trim());
                if (parsed != null) Navigator.of(dialogContext).pop(parsed);
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () {
              final parsed = double.tryParse(controller.text.trim());
              if (parsed != null) Navigator.of(dialogContext).pop(parsed);
            },
            child: const Text('写入'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null) return;
    // 值没变就不发，避免无谓的写入与回读
    if (double.tryParse(original) == result) return;
    await setParameterSync(paramName, result);
  }
}

/// 值胶囊：与 AP 设置页右侧的数值展示一致。
class _ValuePill extends StatelessWidget {
  final String value;
  const _ValuePill({required this.value});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.25)),
      ),
      child: Text(
        value,
        style: TextStyle(
          color: scheme.primary,
          fontSize: AgcType.body,
          fontWeight: AgcType.semibold,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// PX4 参数分组卡片：标题带图标方块 + 强调色，与 AP 设置页视觉一致。
///
/// 空组自动隐藏，避免页面出现大量空壳卡片。
class Px4ParamGroup extends StatelessWidget {
  final String title;
  final List<String> names;
  final Map<String, dynamic> parameters;
  final int mavType;
  final int autopilotType;
  final Future<bool> Function(String, double) setParameterSync;
  final String? emptyMessage;
  final IconData? icon;
  final Color? accentColor;
  final String? subtitle;

  const Px4ParamGroup({
    super.key,
    required this.title,
    required this.names,
    required this.parameters,
    required this.mavType,
    required this.autopilotType,
    required this.setParameterSync,
    this.emptyMessage,
    this.icon,
    this.accentColor,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final visible = names.where((n) => px4HasParam(parameters, n)).toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    return FcSettingsSectionCard(
      title: title,
      icon: icon,
      accentColor: accentColor,
      subtitle: subtitle,
      showTitle: true,
      children: [
        for (final n in visible)
          Px4ParamTile(
            paramName: n,
            parameters: parameters,
            mavType: mavType,
            autopilotType: autopilotType,
            setParameterSync: setParameterSync,
          ),
      ],
    );
  }
}

/// 参数行列表（兼容旧调用点）；新代码请直接用 [Px4ParamGroup]。
List<Widget> px4ParamTiles(
  BuildContext context, {
  required List<String> names,
  required Map<String, dynamic> parameters,
  required int mavType,
  required int autopilotType,
  required Future<bool> Function(String, double) setParameterSync,
  String? emptyMessage,
}) {
  final visible = names.where((n) => px4HasParam(parameters, n)).toList();
  if (visible.isEmpty) {
    final scheme = Theme.of(context).colorScheme;
    return [
      Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          emptyMessage ?? '—',
          style: TextStyle(color: scheme.onSurfaceVariant),
        ),
      ),
    ];
  }
  return visible
      .map((n) => Px4ParamTile(
            paramName: n,
            parameters: parameters,
            mavType: mavType,
            autopilotType: autopilotType,
            setParameterSync: setParameterSync,
          ))
      .toList();
}
