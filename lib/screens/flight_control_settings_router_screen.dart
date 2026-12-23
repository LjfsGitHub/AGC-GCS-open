import 'dart:convert';

import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

import '../providers/telemetry_provider.dart';
import '../services/connection_service.dart';
import '../services/storage_service.dart';
import '../services/inav/inav_model_selection_helper.dart';
import '../services/msp/msp_codes.dart';
import 'bf_configurator_screen.dart';
import 'flight_control_settings_screen.dart';
import 'inav_configurator_screen.dart';
import 'inav_model_select_screen.dart';

/// 飞控设置路由页：根据当前协议决定进入 MAVLink 设置页或 INAV/MSP 配置器。
///
/// 设计目标：
/// - 协议已识别：直接进入对应页面
/// - 协议未知：先短暂等待Auto detect；若仍未知，主动发送一次 MSP_API_VERSION 触发回包完成识别
class FlightControlSettingsRouterScreen extends StatefulWidget {
  final VoidCallback? onBack;

  /// MAVLink 飞控设置页初始子页（如快速设置）。
  final String? initialScreenId;

  /// 打开目标子页后需要触发的一次性动作。
  final String? initialAction;

  /// USB/INAV 等场景：MSP 探测失败时仍进入 INAV 配置器。
  final bool preferMsp;

  const FlightControlSettingsRouterScreen({
    super.key,
    this.onBack,
    this.initialScreenId,
    this.initialAction,
    this.preferMsp = false,
  });

  @override
  State<FlightControlSettingsRouterScreen> createState() =>
      _FlightControlSettingsRouterScreenState();
}

class _FlightControlSettingsRouterScreenState
    extends State<FlightControlSettingsRouterScreen> {
  Widget? _resolved;
  String? _hint;

  @override
  void initState() {
    super.initState();
    // 不得在 initState 同步阶段调用 AppLocalizations.of(context)（_resolve 首行即依赖 l10n）。
    // 否则在父级重建等时机会触发：dependOnInheritedWidget... before initState completed，路由永远无法 setState 完成。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _resolve();
    });
  }

  Future<void> _resolve() async {
    final l10n = AppLocalizations.of(context)!;
    final cs = ConnectionService();
    if (!cs.isConnected) {
      setState(() {
        _hint = l10n.fcRouterNotConnectedCannotOpen;
        _resolved = FlightControlSettingsScreen(
          onBack: widget.onBack,
          initialScreenId: widget.initialScreenId,
          initialAction: widget.initialAction,
        );
      });
      return;
    }

    // 自动链路协议时：字节层计分器可能慢于官方解析器（蓝牙分包、同链 CRSF 与 MAVLink 并行等），
    // detectedProtocol 仍可能为 unknown/CRSF，但遥测已从 MAVLink HEARTBEAT 写入 sys/comp。
    // 此处对齐协议，避免误走 MSP 探测或下游按 CRSF 处理；「强制 CRSF」(1) 不覆盖。
    final storage = StorageService();
    await storage.init();
    if (!mounted) return;
    // USB + unknown 且无 MAVLink HEARTBEAT 时（典型 INAV）或 preferMsp 时不根据 sys/comp 强行改 MAVLink。
    final td = TelemetryProvider.instance?.telemetryData;
    final hasMavlinkHeartbeat =
        td != null && td.systemId > 0 && td.componentId > 0;
    final skipMavlinkSyncFromTelemetry = widget.preferMsp ||
        (cs.currentType == ConnectionType.usb &&
            cs.detectedProtocol == ProtocolType.unknown &&
            !hasMavlinkHeartbeat);
    if (storage.getInt('link_protocol_override', 0) != 1 &&
        !skipMavlinkSyncFromTelemetry) {
      final td = TelemetryProvider.instance?.telemetryData;
      if (td != null && td.systemId > 0 && td.componentId > 0) {
        final dp = cs.detectedProtocol;
        if (dp != ProtocolType.mavlink && dp != ProtocolType.mavlink2) {
          cs.forceDetectedProtocol(
              ProtocolType.mavlink2, 'router_autodetect_sync_telemetry');
        }
      }
    }

    // 1) 等待协议Auto detect（多数 MAVLink 会很快发 HEARTBEAT）
    for (var i = 0; i < 10; i++) {
      if (!mounted) return;
      final p = cs.detectedProtocol;
      if (p != ProtocolType.unknown) break;
      await Future.delayed(const Duration(milliseconds: 120));
    }

    if (!mounted) return;
    var proto = cs.detectedProtocol;

    // 2) 仅在协议未知（或调用方明确提示 MSP）时主动探测。
    // 已确认的 CRSF 高频链路不能写入 MSP 探测帧，否则会在同一串口
    // 叠加第二路解析/写入，进入设置瞬间容易造成 ANR、断链或原生串口异常。
    // INAV 可以只把遥测走 MAVLink，但参数必须走 MSP。所以入口判定为 INAV
    // （preferMsp）时，即使协议已经是 mavlink/mavlink2 也要探一次 MSP ——
    // 否则会跳进 AP 参数页，那里在 INAV 上一条参数都没有。
    // 只排除 CRSF 这类高频链路（往里写 MSP 帧会撞车）。
    final bool highRateLinkBitesMspProbe = proto == ProtocolType.crsf;
    final shouldProbeMsp = !highRateLinkBitesMspProbe &&
        proto != ProtocolType.msp &&
        (proto == ProtocolType.unknown || widget.preferMsp);
    if (shouldProbeMsp) {
      setState(() => _hint = l10n.fcRouterProbingMsp);
      final mspOk = await cs.probeMspProtocol();
      await Future.delayed(const Duration(milliseconds: 200));
      if (!mounted) return;
      if (mspOk) {
        cs.forceDetectedProtocol(ProtocolType.msp, 'router');
      } else {
        // 探测失败后立即移除共享数据流订阅，避免后续高频数据继续被 MSP
        // 解析器同步消费。明确的 USB/INAV 入口仍保留原有兜底。
        cs.sharedMspClient.stop();
        if (widget.preferMsp &&
            cs.currentType == ConnectionType.usb &&
            cs.detectedProtocol == ProtocolType.unknown) {
          cs.forceDetectedProtocol(ProtocolType.msp, 'router_usb_inav_hint');
        }
      }
      proto = cs.detectedProtocol;
    }

    if (!mounted) return;
    // MSP：按 fcVariant 分流 —— BTFL -> BF 配置器，INAV（或其它）-> INAV 机型选择 + 配置器
    String? fcVariant;
    if (proto == ProtocolType.msp) {
      final client = cs.sharedMspClient;
      try {
        client.start();
        final r = await client
            .request(
              code: MspCodes.mspFcVariant,
              timeout: const Duration(milliseconds: 800),
              retries: 1,
            )
            .timeout(const Duration(seconds: 2));
        fcVariant =
            ascii.decode(r.payload.take(4).toList(), allowInvalid: true).trim();
      } catch (_) {
        // 读取失败时按 INAV 流程处理，避免阻塞
      }
    }

    bool inavNeedsModel = false;
    if (proto == ProtocolType.msp && fcVariant != 'BTFL') {
      inavNeedsModel = await inavNeedsModelSelection(cs);
      if (!mounted) return;
    }

    setState(() {
      if (proto == ProtocolType.msp) {
        if (fcVariant == 'BTFL') {
          _resolved = BfConfiguratorScreen(onBack: widget.onBack);
        } else if (inavNeedsModel) {
          _resolved = InavModelSelectScreen(
            onBack: widget.onBack,
            onDone: () {
              if (!mounted) return;
              setState(() =>
                  _resolved = InavConfiguratorScreen(onBack: widget.onBack));
            },
          );
        } else {
          _resolved = InavConfiguratorScreen(onBack: widget.onBack);
        }
      } else {
        // 其它协议先走原 MAVLink 飞控设置页（后续可按能力提示不支持）
        _resolved = FlightControlSettingsScreen(
          onBack: widget.onBack,
          initialScreenId: widget.initialScreenId,
          initialAction: widget.initialAction,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_resolved != null) return _resolved!;

    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.surface,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(height: 12),
            Text(
              _hint ?? AppLocalizations.of(context)!.fcRouterDetectingProtocol,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}
