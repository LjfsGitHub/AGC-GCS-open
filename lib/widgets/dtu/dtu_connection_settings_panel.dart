import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../../config/app_theme.dart';
import '../../models/dtu_connect_mode.dart';
import '../../providers/auth_provider.dart';
import '../../providers/dtu_tracking_provider.dart';
import '../../services/connection_service.dart';
import '../../services/dtu_cloud_api_service.dart';
import '../../utils/dtu_cloud_error_localization.dart';
import '../../utils/dtu_link_health.dart';
import '../../screens/dtu_imei_binding_screen.dart';
import '../../screens/dtu_remote_assist_screen.dart';
import 'dtu_serial_bridge_panel.dart';
import 'map_marker_icon_picker.dart';
import '../../utils/app_text.dart';

/// 4G 连接 / 绑定设置（追踪 Shell 内设置入口）。
class DtuConnectionSettingsPanel extends StatefulWidget {
  final VoidCallback? onConnected;
  final VoidCallback? onManageImei;
  final VoidCallback? onOpenRemoteAssist;
  final bool compact;

  /// 父级已是 [ListView] 等可滚动容器时为 true，避免嵌套滚动。
  final bool nestedScroll;

  /// 连接设置「添加设备」等精简场景：隐藏地图标记、远程协助、串口桥接。
  final bool showExtras;

  const DtuConnectionSettingsPanel({
    super.key,
    this.onConnected,
    this.onManageImei,
    this.onOpenRemoteAssist,
    this.compact = false,
    this.nestedScroll = false,
    this.showExtras = true,
  });

  @override
  State<DtuConnectionSettingsPanel> createState() =>
      _DtuConnectionSettingsPanelState();
}

class _DtuConnectionSettingsPanelState extends State<DtuConnectionSettingsPanel> {
  final ConnectionService _connectionService = ConnectionService();
  final DtuCloudApiService _dtuApi = DtuCloudApiService();
  bool _connecting = false;
  bool _disconnecting = false;

  Future<void> _connect(DtuTrackingProvider p) async {
    final l10n = AppLocalizations.of(context)!;
    final imei = p.selectedImei;
    if (imei == null || imei.length != 15) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppText.tr('请先绑定 IMEI', 'Bind an IMEI first'))),
      );
      return;
    }

    if (p.connectMode == DtuCloudConnectMode.locatorOnly &&
        p.isImeiLocatorConnected(imei)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppText.tr('该设备已在定位列表中', 'This device is already in the tracking list'))),
      );
      return;
    }

    var replaceExisting = false;
    if (p.connectMode == DtuCloudConnectMode.telemetry && !p.isConnected) {
      try {
        final st = await _dtuApi.getStatus(imei);
        if (st.agcOnline && mounted) {
          final ok = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(AppText.tr('AGC 会话正在使用', 'AGC session in use')),
              content: Text(AppText.tr('该 IMEI 已在其他 AGC 客户端连接，是否强制替换？', 'This IMEI is already connected from another AGC client. Force replace?')),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(AppText.tr('取消', 'Cancel')),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(AppText.tr('替换会话', 'Replace session')),
                ),
              ],
            ),
          );
          if (ok != true) return;
          if (!mounted) return;
          replaceExisting = true;
        }
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() => _connecting = true);
    try {
      var ok = await _connectionService.connectDtuCloud(
        imei,
        mode: p.connectMode,
        replaceExistingAgc: replaceExisting,
      );
      if (!ok &&
          !replaceExisting &&
          _connectionService.lastDtuCloudConnectErrorCode ==
              ConnectionService.dtuCloudErrorImeiInUse) {
        if (!mounted) return;
        final retry = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(AppText.tr('AGC 会话正在使用', 'AGC session in use')),
            content: Text(AppText.tr('该 IMEI 已在其他 AGC 客户端连接，是否强制替换？', 'This IMEI is already connected from another AGC client. Force replace?')),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(AppText.tr('取消', 'Cancel')),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(AppText.tr('替换会话', 'Replace session')),
              ),
            ],
          ),
        );
        if (retry == true) {
          ok = await _connectionService.connectDtuCloud(
            imei,
            mode: p.connectMode,
            replaceExistingAgc: true,
          );
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? (p.connectMode == DtuCloudConnectMode.locatorOnly &&
                        p.connectedLocatorImeis.length > 1
                    ? AppText.ui('已添加定位设备')
                    : AppText.ui('4G/DTU 连接成功'))
                : AppText.ui('4G/DTU 连接失败'),
          ),
        ),
      );
      if (ok) {
        p.notifyConnectionUiChanged();
        widget.onConnected?.call();
      }
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  Future<void> _disconnect(DtuTrackingProvider p) async {
    final l10n = AppLocalizations.of(context)!;
    final wasAssist = _connectionService.isDtuCloudAssistActive;
    setState(() => _disconnecting = true);
    try {
      if (wasAssist) {
        await _connectionService.disconnectDtuCloudAssist();
      } else if (p.isLocatorMode) {
        final imei = p.selectedImei;
        if (imei != null && p.isImeiLocatorConnected(imei)) {
          await _connectionService.disconnectDtuLocator(imei);
        } else {
          await _connectionService.disconnectDtuLocator();
        }
      } else {
        await _connectionService.disconnect();
      }
      if (!mounted) return;
      if (wasAssist) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppText.tr('远程协助已断开', 'Remote assistance disconnected'))),
        );
      }
      p.notifyConnectionUiChanged();
    } finally {
      if (mounted) setState(() => _disconnecting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final auth = context.watch<AuthProvider>();
    final p = context.watch<DtuTrackingProvider>();
    final scheme = Theme.of(context).colorScheme;
    final compact = widget.compact;
    final sectionStyle = TextStyle(
      fontSize: compact ? 11 : 16,
      fontWeight: FontWeight.w600,
      color: scheme.onSurface,
    );
    final labelStyle = TextStyle(
      fontSize: compact ? 10 : 12,
      color: scheme.onSurfaceVariant,
    );

    if (!auth.isLoggedIn) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(compact ? 12 : 24),
          child: Text(
            AppText.ui('请先登录云账号以使用 4G/DTU 功能'),
            style: TextStyle(color: scheme.onSurface, fontSize: compact ? 11 : 14),
          ),
        ),
      );
    }

    final locatorAddMode = p.isLocatorMode &&
        p.isConnected &&
        !p.isSelectedImeiLocatorConnected;
    final locatorDisconnectSelected =
        p.isLocatorMode && p.isSelectedImeiLocatorConnected;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(AppText.tr('4G / DTU 连接', '4G / DTU connection'), style: sectionStyle),
            ),
            SizedBox(
              height: compact ? 30 : 36,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 16),
                  textStyle: TextStyle(fontSize: compact ? 11 : 14),
                ),
                onPressed: (p.isConnected && !locatorAddMode) ||
                        locatorDisconnectSelected
                    ? (_disconnecting ? null : () => _disconnect(p))
                    : (_connecting ? null : () => _connect(p)),
                child: Text(
                  locatorDisconnectSelected
                      ? AppText.ui('断开该设备')
                      : locatorAddMode
                          ? AppText.ui('添加定位')
                          : p.isConnected
                              ? (_disconnecting
                                  ? l10n.disconnecting
                                  : (_connectionService.isDtuCloudAssistActive
                                      ? AppText.ui('断开远程协助')
                                      : l10n.disconnect))
                              : (_connecting ? l10n.connecting : l10n.connect),
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: compact ? 8 : 12),
        if (p.loadingBindings)
          const LinearProgressIndicator(minHeight: 2)
        else
          DropdownButtonFormField<String>(
            value: p.bindings.any((b) => b.imei == p.selectedImei)
                ? p.selectedImei
                : null,
            isExpanded: true,
            dropdownColor: AppTheme.dropdownMenuBackground(context),
            iconEnabledColor: scheme.onSurfaceVariant,
            style: TextStyle(
              fontSize: compact ? 11 : 14,
              color: scheme.onSurface,
            ),
            decoration: InputDecoration(
              labelText: AppText.tr('选择 DTU IMEI', 'Select DTU IMEI'),
              labelStyle: labelStyle,
              filled: true,
              fillColor: scheme.surfaceContainerLow,
              isDense: compact,
              contentPadding: EdgeInsets.symmetric(
                horizontal: compact ? 8 : 12,
                vertical: compact ? 8 : 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(compact ? 6 : 8),
                borderSide: BorderSide(color: scheme.outlineVariant),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(compact ? 6 : 8),
                borderSide: BorderSide(color: scheme.outlineVariant),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(compact ? 6 : 8),
                borderSide: BorderSide(color: scheme.primary),
              ),
            ),
            selectedItemBuilder: (context) => p.bindings
                .map(
                  (b) => Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${b.displayName} · ${DtuLinkHealth.fromBinding(dtuOnline: b.dtuOnline, dtuStale: b.dtuStale).label(l10n)}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: compact ? 11 : 14,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                )
                .toList(),
            items: p.bindings
                .map(
                  (b) => DropdownMenuItem(
                    value: b.imei,
                    child: Text(
                      '${b.displayName} · ${DtuLinkHealth.fromBinding(dtuOnline: b.dtuOnline, dtuStale: b.dtuStale).label(l10n)}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: compact ? 11 : 14,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                )
                .toList(),
            onChanged: p.bindings.isEmpty ? null : p.selectImei,
          ),
        if (p.bindingsError != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              localizeDtuCloudError(l10n, p.bindingsError!),
              style: TextStyle(
                color: Colors.orange.shade700,
                fontSize: compact ? 10 : 12,
              ),
            ),
          ),
        if (p.bindings.isEmpty &&
            !p.loadingBindings &&
            p.bindingsError == null)
          Padding(
            padding: EdgeInsets.only(top: compact ? 6 : 8),
            child: Text(
              AppText.ui('暂无已绑定模块，请点击下方「绑定 4G 模块」'),
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: compact ? 10 : 12,
              ),
            ),
          ),
        SizedBox(height: compact ? 8 : 12),
        Text(AppText.tr('连接模式', 'Connection mode'), style: labelStyle),
        SizedBox(height: compact ? 4 : 6),
        SegmentedButton<DtuCloudConnectMode>(
          style: SegmentedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            textStyle: TextStyle(fontSize: compact ? 10 : 12),
          ),
          segments: [
            ButtonSegment(
              value: DtuCloudConnectMode.telemetry,
              label: Text(AppText.tr('遥测+定位', 'Telemetry + tracking')),
              icon: Icon(Icons.swap_horiz, size: compact ? 14 : 16),
            ),
            ButtonSegment(
              value: DtuCloudConnectMode.locatorOnly,
              label: Text(AppText.tr('仅定位', 'Tracking only')),
              icon: Icon(Icons.location_on, size: compact ? 14 : 16),
            ),
          ],
          selected: {p.connectMode},
          onSelectionChanged: p.isConnected
              ? null
              : (s) {
                  if (s.isEmpty) return;
                  p.setConnectMode(s.first);
                },
        ),
        if (p.isLocatorMode && p.connectedLocatorImeis.isNotEmpty) ...[
          SizedBox(height: compact ? 8 : 12),
          Text(AppText.tr('已连接定位设备（${p.connectedLocatorImeis.length}）', 'Connected tracking devices (${p.connectedLocatorImeis.length})'), style: labelStyle),
          SizedBox(height: compact ? 4 : 6),
          ...p.connectedLocatorImeis.map((imei) {
            String? displayName;
            for (final b in p.bindings) {
              if (b.imei == imei) {
                displayName = b.displayName;
                break;
              }
            }
            final tail =
                imei.length >= 4 ? imei.substring(imei.length - 4) : imei;
            final title = displayName != null
                ? '$displayName · $tail'
                : '···$tail';
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Material(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(compact ? 6 : 8),
                child: ListTile(
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  title: Text(
                    title,
                    style: TextStyle(
                      fontSize: compact ? 11 : 13,
                      color: scheme.onSurface,
                    ),
                  ),
                  subtitle: Text(
                    imei,
                    style: TextStyle(
                      fontSize: compact ? 9 : 10,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  trailing: IconButton(
                    tooltip: AppText.tr('断开', 'Disconnect'),
                    icon: Icon(Icons.link_off, size: compact ? 18 : 20),
                    onPressed: _disconnecting
                        ? null
                        : () async {
                            setState(() => _disconnecting = true);
                            try {
                              await _connectionService
                                  .disconnectDtuLocator(imei);
                              if (!mounted) return;
                              p.notifyConnectionUiChanged();
                            } finally {
                              if (mounted) {
                                setState(() => _disconnecting = false);
                              }
                            }
                          },
                  ),
                ),
              ),
            );
          }),
        ],
        if (widget.showExtras) ...[
          SizedBox(height: compact ? 8 : 8),
          Text(AppText.tr('地图标记', 'Map marker'), style: labelStyle),
          SizedBox(height: compact ? 4 : 6),
          MapMarkerIconPicker(
            compact: true,
            selected: p.markerType,
            onChanged: p.setMarkerType,
          ),
        ],
        SizedBox(height: compact ? 8 : 8),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.symmetric(vertical: compact ? 6 : 12),
            textStyle: TextStyle(fontSize: compact ? 11 : 14),
          ),
          onPressed: () {
            if (widget.onManageImei != null) {
              widget.onManageImei!();
              return;
            }
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => DtuImeiBindingScreen(
                  onBack: () {
                    Navigator.pop(context);
                    p.loadBindings();
                  },
                ),
              ),
            );
          },
          child: Text(
            p.bindings.isEmpty ? '绑定 4G 模块' : AppText.ui('管理我的 IMEI'),
          ),
        ),
        if (widget.showExtras) ...[
          SizedBox(height: compact ? 6 : 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.symmetric(vertical: compact ? 6 : 12),
              textStyle: TextStyle(fontSize: compact ? 11 : 14),
            ),
            icon: Icon(Icons.screen_share_outlined, size: compact ? 16 : 20),
            label: Text(AppText.tr('打开远程协助 (4G)', 'Open remote assistance (4G)')),
            onPressed: () {
              if (widget.onOpenRemoteAssist != null) {
                widget.onOpenRemoteAssist!();
                return;
              }
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DtuRemoteAssistScreen(
                    initialHostImei: p.selectedImei,
                    onBack: () => Navigator.pop(context),
                  ),
                ),
              );
            },
          ),
          if (Platform.isWindows &&
              (p.isRemoteControlActive ||
                  (p.isConnected && !p.isLocatorMode))) ...[
            SizedBox(height: compact ? 10 : 14),
            const DtuSerialBridgePanel(),
          ],
        ],
      ],
    );

    if (widget.nestedScroll) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          compact ? 8 : 16,
          compact ? 4 : 16,
          compact ? 8 : 16,
          compact ? 8 : 16,
        ),
        child: content,
      );
    }

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        compact ? 8 : 16,
        compact ? 4 : 16,
        compact ? 8 : 16,
        compact ? 8 : 16,
      ),
      child: content,
    );
  }
}
