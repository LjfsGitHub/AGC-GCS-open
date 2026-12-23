import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../services/aet_datalink_service.dart';
import '../theme/agc_tokens.dart';
import '../utils/app_text.dart';

/// 飞蛋数传（AET-DL）维护：状态、对频、LoRa 档、组网成员。
class AetDatalinkScreen extends StatefulWidget {
  const AetDatalinkScreen({super.key});

  @override
  State<AetDatalinkScreen> createState() => _AetDatalinkScreenState();
}

class _AetDatalinkScreenState extends State<AetDatalinkScreen> {
  late final AetDatalinkService _datalinkService;
  @override
  void initState() {
    super.initState();
    // dispose 阶段 element 已停用，不能再 context.read（会抛
    // 「Looking up a deactivated widget's ancestor」并被 catch 吞掉，
    // 结果 setActive(false) 根本没执行，数传页面退出后仍在活动状态）。
    _datalinkService = context.read<AetDatalinkService>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _datalinkService.setActive(true);
    });
  }

  @override
  void dispose() {
    _datalinkService.setActive(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final svc = context.watch<AetDatalinkService>();
    final st = svc.status;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _sectionTitle(context, loc.aetDatalinkConnection),
                _card(
                  context,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        svc.isConnected
                            ? (svc.connectionLabel ?? loc.aetDatalinkConnected)
                            : loc.aetDatalinkNotConnected,
                        style: TextStyle(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (st?.wifiSsid != null && st!.wifiSsid!.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '${loc.aetDatalinkWifiSsid}: ${st.wifiSsid}',
                            style: TextStyle(
                              color: scheme.onSurfaceVariant,
                              fontSize: AgcType.bodySmall,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _sectionTitle(context, loc.aetDatalinkStatus),
                _card(
                  context,
                  child: st == null
                      ? Text(
                          loc.aetDatalinkNoStatus,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _kv(loc.aetDatalinkFieldVersion, st.firmwareVersion),
                            _kv(loc.aetDatalinkFieldLora,
                                _loraLabel(loc, st.loraMode)),
                            _kv(loc.aetDatalinkFieldMode, '${st.mode}'),
                            _kv(loc.aetDatalinkFieldNid, st.networkIdHex),
                            _kv(
                              loc.aetDatalinkFieldFreq,
                              st.frequencyMhz != null
                                  ? loc.aetDatalinkFreqMhz(
                                      st.frequencyMhz!.toStringAsFixed(1))
                                  : null,
                            ),
                            _kv(
                              loc.aetDatalinkFieldSlot,
                              st.slotActive == true
                                  ? '${loc.aetDatalinkSlotActive} · ${loc.aetDatalinkRoleLabel} ${st.slotRole ?? "-"}'
                                  : loc.aetDatalinkSlotIdle,
                            ),
                            _kv(
                              loc.aetDatalinkFieldFrames,
                              loc.aetDatalinkFramesTxRx(
                                '${st.txFrames ?? "-"}',
                                '${st.rxFrames ?? "-"}',
                              ),
                            ),
                            _kv(
                              loc.aetDatalinkFieldUsb,
                              st.usbConnected == true
                                  ? loc.aetDatalinkUsbStats(
                                      '${st.usbTxOk ?? 0}',
                                      '${st.usbTxDrop ?? 0}',
                                    )
                                  : loc.aetDatalinkUsbDisconnected,
                            ),
                          ],
                        ),
                ),
                const SizedBox(height: 12),
                _sectionTitle(context, loc.aetDatalinkPairing),
                Text(
                  loc.aetDatalinkPairingHint,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: AgcType.bodySmall,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      onPressed: svc.busy || !svc.isConnected
                          ? null
                          : () => svc.pair(),
                      child: Text(loc.aetDatalinkPairStart),
                    ),
                    OutlinedButton(
                      onPressed: svc.busy || !svc.isConnected
                          ? null
                          : () => svc.clearNet(),
                      child: Text(loc.aetDatalinkClearNet),
                    ),
                    OutlinedButton(
                      onPressed: svc.busy || !svc.isConnected
                          ? null
                          : () => svc.work(),
                      child: Text(loc.aetDatalinkWork),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _sectionTitle(context, loc.aetDatalinkLoraTitle),
                Text(
                  loc.aetDatalinkLoraLongWarning,
                  style: const TextStyle(
                    color: AgcStatus.warning,
                    fontSize: AgcType.bodySmall,
                  ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(
                      value: 'FAST',
                      label: Text(loc.aetDatalinkLoraFast),
                    ),
                    ButtonSegment(
                      value: 'BALANCED',
                      label: Text(loc.aetDatalinkLoraBalanced),
                    ),
                    ButtonSegment(
                      value: 'LONG',
                      label: Text(loc.aetDatalinkLoraLong),
                    ),
                  ],
                  selected: {st?.loraMode?.toUpperCase() ?? 'FAST'},
                  onSelectionChanged: svc.busy || !svc.isConnected
                      ? null
                      : (sel) {
                          if (sel.isEmpty) return;
                          svc.setLora(sel.first).then((_) => svc.refreshStatus());
                        },
                ),
                const SizedBox(height: 12),
                _sectionTitle(context, loc.aetDatalinkPeers),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        st?.peersSummary != null
                            ? _localizeMaintLine(loc, st!.peersSummary!)
                            : loc.aetDatalinkPeersEmpty,
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: AgcType.bodySmall,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: svc.busy || !svc.isConnected
                          ? null
                          : () => svc.peers(),
                      child: Text(loc.aetDatalinkRefreshPeers),
                    ),
                  ],
                ),
                if (svc.lastError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      loc.aetDatalinkErrorTimeout,
                      style: const TextStyle(
                        color: AgcStatus.danger,
                        fontSize: AgcType.bodySmall,
                      ),
                    ),
                  ),
                if (svc.lastActionMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      _localizeMaintLine(loc, svc.lastActionMessage!),
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ExpansionTile(
                  title: Text(loc.aetDatalinkAdvanced),
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: svc.busy || !svc.isConnected
                              ? null
                              : () => svc.mute(),
                          child: Text(loc.aetDatalinkMute),
                        ),
                        OutlinedButton(
                          onPressed: svc.busy || !svc.isConnected
                              ? null
                              : () => svc.unmute(),
                          child: Text(loc.aetDatalinkUnmute),
                        ),
                        OutlinedButton(
                          onPressed: svc.busy || !svc.isConnected
                              ? null
                              : () => svc.ping(),
                          child: Text(loc.aetDatalinkPing),
                        ),
                        OutlinedButton(
                          onPressed: svc.busy || !svc.isConnected
                              ? null
                              : () => svc.refreshStatus(),
                          child: Text(loc.aetDatalinkRefreshStatus),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            loc.aetDatalinkFooterBrand,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Widget _sectionTitle(BuildContext context, String text) {
    // 与 AgcSettingsSection 的标题同一口径：品牌强调色 + 前置竖条
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, AgcSpacing.sm, 4, AgcSpacing.sm),
      child: Row(
        children: [
          Container(
            width: AgcSpacing.sm,
            height: AgcSpacing.sm,
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(AgcRadius.xs),
            ),
          ),
          const SizedBox(width: AgcSpacing.sm),
          Text(
            text,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, {required Widget child}) {
    // 原来是实色 panel + 12 圆角，和设置页的玻璃卡不是一套
    return Container(
      decoration: agcGlassCard(context, radius: AgcRadius.lg),
      padding: const EdgeInsets.all(AgcSpacing.md),
      child: child,
    );
  }

  Widget _kv(String label, String? value) {
    if (value == null || value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: AgcType.bodySmall,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: AgcType.bodySmall,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _loraLabel(AppLocalizations loc, String? mode) {
  if (mode == null || mode.isEmpty) return '';
  switch (mode.toUpperCase()) {
    case 'FAST':
      return loc.aetDatalinkLoraFast;
    case 'BALANCED':
      return loc.aetDatalinkLoraBalanced;
    case 'LONG':
      return loc.aetDatalinkLoraLong;
    default:
      return mode;
  }
}

String _localizeMaintLine(AppLocalizations loc, String line) {
  final t = line.trim();
  switch (t) {
    case 'PAIR started':
      return loc.aetDatalinkMsgPairStarted;
    case 'CLR ok':
      return loc.aetDatalinkMsgClrOk;
    case 'MUTE ok':
      return loc.aetDatalinkMsgMuteOk;
    case 'UNMUTE ok':
      return loc.aetDatalinkMsgUnmuteOk;
    case 'WORK ignored':
      return loc.aetDatalinkMsgWorkIgnored;
  }
  if (t.startsWith('LORA ok')) {
    final parts = t.split(' ');
    if (parts.length >= 3) {
      return '${loc.aetDatalinkFieldLora}：${_loraLabel(loc, parts[2])}';
    }
  }
  if (t.startsWith('LORA fail')) {
    final detail = t.replaceFirst('LORA fail ', '').trim();
    return loc.aetDatalinkLoraSwitchFailed(detail);
  }
  if (t.startsWith('PEERS ')) {
    return _localizePeersLine(loc, t);
  }
  return line;
}

String _localizePeersLine(AppLocalizations loc, String line) {
  var s = line;
  if (s.contains('kind=p2p')) {
    s = s.replaceFirst('kind=p2p', loc.aetDatalinkPeersKindP2p);
  } else if (s.contains('kind=p2m')) {
    s = s.replaceFirst('kind=p2m', loc.aetDatalinkPeersKindP2m);
  } else if (s.contains('kind=none')) {
    s = s.replaceFirst('kind=none', loc.aetDatalinkPeersKindNone);
  }
  s = s
      .replaceAll('mask=', '${loc.aetDatalinkFieldNid}${AppText.ui('掩码=')}')
      .replaceAll('addrs=', AppText.ui('地址列表='))
      .replaceAll('my_addr=', AppText.ui('本机地址='))
      .replaceAll('nid=', '${loc.aetDatalinkFieldNid}=')
      .replaceAll('freq=', '${loc.aetDatalinkFieldFreq}=')
      .replaceAll('slot=', '${loc.aetDatalinkFieldSlot}=')
      .replaceAll('role=', '${loc.aetDatalinkRoleLabel}=');
  return s;
}
