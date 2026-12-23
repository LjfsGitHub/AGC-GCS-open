import 'package:flutter/material.dart';

import '../../../models/inav/inav_adsb_models.dart';
import '../../../utils/app_text.dart';
import 'inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 官方 `tabs/gps.html:176-195` 的 `.adsb_info_block`。
///
/// 结构是 `gui_box_titlebar` + `spacer_box GPS_stat` + `cf_table` 两行，
/// 标签列写死 `width: 85px`，值列靠左。字段来自
/// `MSP2_ADSB_VEHICLE_LIST`（`MSPHelper.js:248-249` 的两个 u32 计数器）。
///
/// 官方把整块放在 `if (firmware >= 8.0.0 && 有 TELEMETRY_MAVLINK 串口)` 里
/// （`gps.js:616-626`），是否渲染由调用方判断；本组件只负责内容。
class InavAdsbBlock extends StatelessWidget {
  final InavAdsbStatus? status;

  const InavAdsbBlock({super.key, this.status});

  @override
  Widget build(BuildContext context) {
    return Table(
      columnWidths: const {0: FixedColumnWidth(85), 1: FlexColumnWidth(1)},
      children: [
        _row(
          AppText.tr('载具消息', 'Vehicle msgs'),
          '${status?.vehiclePacketCount ?? 0}',
        ),
        _row(
          AppText.tr('心跳消息', 'Heartbeat msgs'),
          '${status?.heartbeatPacketCount ?? 0}',
        ),
      ],
    );
  }

  TableRow _row(String label, String value) {
    return TableRow(
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 8, bottom: 8),
          child: Text(label,
              style: const TextStyle(
                  color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall)),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(value,
              style: const TextStyle(
                  color: InavWebColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500)),
        ),
      ],
    );
  }
}
