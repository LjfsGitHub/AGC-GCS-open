import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../constants/param_import_policy.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 参数导入前的过滤结果确认弹窗。
///
/// 展示「将导入多少项 / 跳过多少项 / 跳过原因分类」，
/// 让用户明白校准类参数不会被写进本机飞控。
class ParamImportFilterPreviewDialog extends StatelessWidget {
  final ParamImportFilterResult result;

  /// 配置文件解析出的原始参数条数（含被跳过的）
  final int sourceTotal;

  const ParamImportFilterPreviewDialog({
    super.key,
    required this.result,
    required this.sourceTotal,
  });

  String _t(BuildContext context, String zh, String en) =>
      AppText.pick(context, zh: zh, en: en);

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    final byCategory = result.skippedByCategory;
    // 内容可能包含多个接线分类 + 多个跳过分类，窗口较矮时不能整列溢出：
    // 按可用高度限制内容区并整体滚动（标题/按钮始终可见）。
    final screenHeight = MediaQuery.sizeOf(context).height;
    final maxContentHeight = (screenHeight - 220).clamp(220.0, 520.0);

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
      contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      title: Row(
        children: [
          Icon(
            result.frameMismatch ? Icons.warning_amber_rounded : Icons.filter_alt_outlined,
            size: 20,
            color: result.frameMismatch ? const Color(0xFFE6A23C) : glass.textSecondary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _t(context, '确认导入参数', 'Confirm parameter import'),
              style: TextStyle(color: glass.textPrimary, fontSize: 16),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxContentHeight),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Text(
              _t(
                context,
                '配置文件共 $sourceTotal 项，将导入 ${result.acceptedCount} 项，'
                    '自动跳过 ${result.skippedCount} 项。',
                '$sourceTotal parameters in file, ${result.acceptedCount} will be imported, '
                    '${result.skippedCount} skipped.',
              ),
              style: TextStyle(color: glass.textPrimary, fontSize: 14, height: 1.5),
            ),
            if (result.frameMismatch) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFE6A23C).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                ),
                child: Text(
                  _t(
                    context,
                    '检测到机型（FRAME_CLASS / FRAME_TYPE）与本机不一致。'
                        '机型与接线类参数仍会导入，导入后请重点核对舵机功能分配、'
                        '串口功能分配和机架类型。',
                    'Airframe type differs from this vehicle. Frame and wiring '
                        'parameters will still be imported; verify servo functions, '
                        'serial assignments and frame type afterwards.',
                  ),
                  style: const TextStyle(
                      color: Color(0xFFB88230), fontSize: 13, height: 1.5),
                ),
              ),
            ],
            if (result.highRiskCount > 0) ...[
              const SizedBox(height: 14),
              Text(
                _t(context, '将一并改写（接线 / 机型）', 'Will also overwrite (wiring / frame)'),
                style: TextStyle(
                    color: glass.textSecondary,
                    fontSize: AgcType.bodySmall,
                    fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 6),
              for (final entry in result.highRiskByCategory.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Icon(Icons.edit_outlined,
                          size: 13, color: glass.textSecondary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(entry.key,
                            style: TextStyle(
                                color: glass.textPrimary, fontSize: 13)),
                      ),
                      Text(
                        _t(context, '${entry.value} 项', '${entry.value}'),
                        style:
                            TextStyle(color: glass.textSecondary, fontSize: 13),
                      ),
                    ],
                  ),
                ),
            ],
            if (byCategory.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                _t(context, '已跳过内容', 'Skipped'),
                style: TextStyle(
                    color: glass.textSecondary,
                    fontSize: AgcType.bodySmall,
                    fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 6),
              // 直接铺平在整体滚动区里，避免外层滚动 + 内层 ListView 嵌套
              for (var i = 0; i < byCategory.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    color: glass.textSecondary.withValues(alpha: 0.12),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(byCategory.keys.elementAt(i),
                            style: TextStyle(
                                color: glass.textPrimary, fontSize: 13)),
                      ),
                      Text(
                        _t(
                            context,
                            '${byCategory.values.elementAt(i)} 项',
                            '${byCategory.values.elementAt(i)}'),
                        style: TextStyle(
                            color: glass.textSecondary, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ],
            const SizedBox(height: 12),
            Text(
              _t(
                context,
                '罗盘、IMU、遥控器行程、舵机行程、电池分压比等属于个体校准数据，'
                    '必须在本机重新校准，跨机导入会导致罗盘异常、定位失败或电压读数错误。',
                'Compass, IMU, RC travel, servo travel and battery scaling are per-aircraft '
                    'calibration data. They must be calibrated on this vehicle; importing them '
                    'causes compass errors, GPS issues or wrong voltage readings.',
              ),
              style: TextStyle(
                  color: glass.textSecondary, fontSize: AgcType.bodySmall, height: 1.5),
            ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(_t(context, '取消', 'Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(_t(context, '继续导入', 'Import')),
        ),
      ],
    );
  }
}
