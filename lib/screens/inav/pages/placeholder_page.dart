import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/inav_capabilities_provider.dart';
import '../../../services/connection_service.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../utils/app_text.dart';
import '../../../theme/agc_tokens.dart';

String _phText(BuildContext context, {required String zh, required String en}) {
  final isZh =
      Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
  return isZh ? zh : en;
}

class InavPlaceholderPage extends StatelessWidget {
  final String tabId;
  final String title;

  const InavPlaceholderPage(
      {super.key, required this.tabId, required this.title});

  @override
  Widget build(BuildContext context) {
    final cap = context.watch<InavCapabilitiesProvider>().stateOf(tabId);
    final cs = ConnectionService();
    final isMspConnected =
        cs.isConnected && cs.detectedProtocol == ProtocolType.msp;

    String hint;
    if (!isMspConnected) {
      hint = AppText.ui('当前未连接 MSP 飞控（该页面在断开连接模式不可用）');
    } else if (cap.isHidden) {
      hint = cap.reason.isEmpty
          ? AppLocalizations.of(context)!.inavPageNotAvailable
          : cap.reason;
    } else {
      hint = AppText.ui('占位：后续按 INAV 原界面布局复刻并接入 MSP 逻辑');
    }

    String layoutHint = AppText.ui('后续按 INAV 原界面布局复刻并接入 MSP/Setting。');
    if (tabId == 'gps') {
      layoutHint =
          AppText.ui('INAV GPS：左侧配置区（Feature、Port、波特率、协议、UBX SBAS、Galileo/北斗/格洛纳斯、时区），右侧信息/地图；与 Setting/Port对接。');
    } else if (tabId == 'magnetometer') {
      layoutHint =
          AppText.ui('INAV 罗盘：左侧 3D 姿态/画布 + 航向/俯仰/横滚，右侧板对齐表（align_board_*）、校准按钮；依赖校准数据与板型。');
    } else if (tabId == 'sensors') {
      layoutHint =
          AppText.ui('INAV 传感器：顶部勾选（陀螺/加速度/磁力/气压/声呐/空速/温度/Debug），下方各传感器图表与刷新率/刻度；MSP 原始数据拉取。');
    } else if (tabId == 'programming') {
      layoutHint = AppLocalizations.of(context)!.inavProgrammingPlaceholder;
    }

    return InavWebPage(
      title: title,
      intro: layoutHint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: InavWebSection(
                  title: _phText(context, zh: AppText.tr('提示', 'Notice'), en: 'Tip'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                          '${_phText(context, zh: AppText.tr('标签', 'Tags'), en: 'tabId')}=$tabId',
                          style: const TextStyle(
                              color: InavWebColors.textSecondary,
                              fontSize: AgcType.bodySmall)),
                      const SizedBox(height: 6),
                      Text(
                        hint,
                        style: TextStyle(
                          color: cap.isHidden
                              ? InavWebColors.warningText
                              : InavWebColors.textSecondary,
                          fontSize: 13,
                          height: 1.35,
                        ),
                      ),
                      if (cap.isReadOnly) ...[
                        const SizedBox(height: 8),
                        Text(
                            '${AppLocalizations.of(context)!.inavReadOnly}：${cap.reason}',
                            style: const TextStyle(
                                color: InavWebColors.textSecondary,
                                fontSize: AgcType.bodySmall)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
