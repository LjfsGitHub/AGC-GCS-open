import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_config.dart';
import '../../../providers/inav/inav_topbar_provider.dart';
import '../../../utils/app_text.dart';
import '../../../theme/agc_tokens.dart';

/// INAV 底部实时状态栏，对齐官方 `MSP / 数据错误 / I2C 错误 / CPU 负载 / 循环时间`。
class InavStatusBar extends StatelessWidget {
  const InavStatusBar({super.key});

  static const double _height = 22;
  static const Color _bg = Color(0xFF2C2C2C);
  static const Color _text = Color(0xFFA8A8A8);
  static const Color _online = Color(0xFF5CC46A);
  static const Color _offline = Color(0xFF8C8C8C);

  String _t(BuildContext context, String zh, String en) =>
      AppText.pick(context, zh: zh, en: en);

  @override
  Widget build(BuildContext context) {
    return Consumer<InavTopBarProvider>(
      builder: (context, topBar, _) {
        final s = topBar.status;
        final online = s != null;
        // 官方 `index.html:419-448` 的 #status-bar 共 10 项：
        // 数据错误 / I2C 错误 / 循环时间 / CPU / MSP version / MSP load /
        // MSP round trip / HW round trip / arming flags / 配置器版本。
        // 窄屏用横向滚动兜住，不再隐藏任何一项。
        return Container(
          height: _height,
          color: _bg,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: online ? _online : _offline,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                online
                    ? _t(context, '已连接', 'Connected')
                    : _t(context, '未连接', 'Disconnected'),
                style: const TextStyle(color: _text, fontSize: AgcType.micro),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _item(_t(context, '数据错误', 'Packet error'),
                          '${topBar.packetErrorCount}'),
                      _item(_t(context, 'I2C 错误', 'I2C error'),
                          '${s?.i2cError ?? 0}'),
                      _item(_t(context, '循环时间', 'Cycle time'),
                          '${s?.cycleTimeUs ?? 0} µs'),
                      _item(_t(context, 'CPU 负载', 'CPU load'),
                          '${s?.cpuLoad ?? 0}%'),
                      _item('MSP version', '${topBar.mspProtocolVersion}'),
                      _item('MSP load', topBar.mspLoad.toStringAsFixed(1)),
                      _item('MSP round trip', '${topBar.mspRoundtripMs} ms'),
                      _item('HW round trip',
                          '${topBar.mspHardwareRoundtripMs} ms'),
                      _item(_t(context, '解锁标志', 'Arming flags'),
                          topBar.armingFlagsText),
                      _item('Version', AppConfig.appVersion),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _item(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(right: 14),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: const TextStyle(color: _text, fontSize: AgcType.micro)),
          const SizedBox(width: 4),
          Text(
            value,
            style: const TextStyle(
              color: Color(0xFFE0E0E0),
              fontSize: AgcType.micro,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
