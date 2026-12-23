import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../providers/inav_capabilities_provider.dart';
import 'inav_web_widgets.dart';

/// 固件能力不足时的**页内**提示条。
///
/// 官方从不因某条 MSP 命令 unsupported 而禁掉 tab（`js/configurator_main.js:135-152`
/// 只按连接状态放行；`js/msp.js:226-235` 的 unsupported 标志不参与 UI）。
/// 我方此前把探测失败做成「整页封禁」，用户进不去也看不到原因，这里改成
/// 侧栏照常可点、页面照常渲染，只在顶部摊开 `CapabilityState.reason`。
///
/// 「不支持」的探测结果统一降级为 [CapabilityVisibility.readOnly]，所以横幅
/// 用 warning 配色；[CapabilityVisibility.hidden] 分支只为兼容历史状态保留。
class InavCapabilityBanner extends StatelessWidget {
  final String pageId;

  const InavCapabilityBanner({super.key, required this.pageId});

  @override
  Widget build(BuildContext context) {
    final cap = context.watch<InavCapabilitiesProvider>().stateOf(pageId);
    if (cap.reason.isEmpty ||
        cap.visibility == CapabilityVisibility.supported) {
      return const SizedBox.shrink();
    }
    final legacyHidden = cap.visibility == CapabilityVisibility.hidden;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: InavWebColors.warningBg,
        border: Border(
          bottom: BorderSide(color: InavWebColors.warningBorder),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(legacyHidden ? Icons.error_outline : Icons.lock_outline,
              size: 14, color: InavWebColors.warningText),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              cap.reason,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 11, color: InavWebColors.warningText),
            ),
          ),
        ],
      ),
    );
  }
}
