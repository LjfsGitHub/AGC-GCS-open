import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../../services/connection_service.dart';
import '../../services/dtu_passthrough_bridge_service.dart';
import '../../services/storage_service.dart';
import '../../theme/agc_tokens.dart';
import '../../utils/virtual_serial_bridge_localization.dart';
import '../agc/agc.dart';
import '../../utils/app_text.dart';

/// Windows 4G 数传 ↔ 虚拟 COM 桥接面板（4G 设置 / 远程协助共用）。
class DtuSerialBridgePanel extends StatefulWidget {
  const DtuSerialBridgePanel({super.key, this.bareLayout = false});

  final bool bareLayout;

  @override
  State<DtuSerialBridgePanel> createState() => _DtuSerialBridgePanelState();
}

class _DtuSerialBridgePanelState extends State<DtuSerialBridgePanel> {
  final ConnectionService _connectionService = ConnectionService();
  final DtuPassthroughBridgeService _bridgeService =
      DtuPassthroughBridgeService.instance;

  late final TextEditingController _internalPortController;
  late final TextEditingController _externalPortController;
  bool _busy = false;
  bool? _probeOk;
  bool? _com0comInstalled;

  @override
  void initState() {
    super.initState();
    _internalPortController = TextEditingController(
      text: StorageService.defaultDtuBridgeInternalPort,
    );
    _externalPortController = TextEditingController(
      text: StorageService.defaultDtuBridgeExternalPort,
    );
    _bridgeService.addListener(_onBridgeChanged);
    _loadPortPrefs();
    _checkCom0com();
  }

  @override
  void dispose() {
    _bridgeService.removeListener(_onBridgeChanged);
    _internalPortController.dispose();
    _externalPortController.dispose();
    super.dispose();
  }

  void _onBridgeChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _checkCom0com() async {
    final installed = await _bridgeService.isCom0comInstalled();
    if (mounted) setState(() => _com0comInstalled = installed);
  }

  Future<void> _loadPortPrefs() async {
    final storage = StorageService();
    await storage.init();
    await _bridgeService.syncPortsFromCom0comPair();
    _internalPortController.text = storage.getString(
          StorageService.dtuBridgeInternalPortKey,
        ) ??
        StorageService.defaultDtuBridgeInternalPort;
    _externalPortController.text = storage.getString(
          StorageService.dtuBridgeExternalPortKey,
        ) ??
        StorageService.defaultDtuBridgeExternalPort;
    if (mounted) setState(() {});
  }

  Future<void> _savePortPrefs() async {
    await _bridgeService.setPortNames(
      internalPort: _internalPortController.text.trim(),
      externalHint: _externalPortController.text.trim(),
    );
  }

  bool get _linkReady =>
      _connectionService.isConnected &&
      _connectionService.currentType == ConnectionType.dtuCloud;

  InputDecoration _fieldDecoration(String label) {
    final scheme = Theme.of(context).colorScheme;
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(
        color: scheme.onSurfaceVariant,
        fontSize: AgcType.caption,
      ),
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AgcSpacing.md,
        vertical: AgcSpacing.md,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AgcRadius.md),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AgcRadius.md),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AgcRadius.md),
        borderSide: BorderSide(color: scheme.primary),
      ),
    );
  }

  TextStyle _fieldTextStyle(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TextStyle(
      color: scheme.onSurface,
      fontSize: AgcType.body,
    );
  }

  String _bridgeErrorText(AppLocalizations l10n) {
    final code = _bridgeService.lastErrorCode;
    final port = _internalPortController.text.trim();
    if (code == 'COM0COM_MISSING') {
      return AppText.ui('com0com 未安装');
    }
    if (code == 'PORT_NOT_FOUND' || code == 'ACCESS_DENIED') {
      return localizeVirtualSerialBridgeError(l10n, code, port);
    }
    if (_bridgeService.lastError != null) {
      final inferred = inferVirtualSerialBridgeErrorCode(
        _bridgeService.lastError,
      );
      if (inferred != null) {
        return localizeVirtualSerialBridgeError(l10n, inferred, port);
      }
    }
    return _bridgeService.lastError ?? AppText.ui('启动虚拟串口桥接失败');
  }

  Future<void> _probePort() async {
    await _savePortPrefs();
    if (!mounted) return;
    setState(() {
      _busy = true;
      _probeOk = null;
    });
    await _checkCom0com();
    final ok = await _bridgeService.probeInternalPort();
    if (mounted) {
      setState(() {
        _busy = false;
        _probeOk = ok;
      });
      if (!ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(_bridgeErrorText(AppLocalizations.of(context)!))),
        );
      }
    }
  }

  Future<void> _toggleBridge(bool enable) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (enable) {
        await _savePortPrefs();
        await _checkCom0com();
        final ok = await _bridgeService.start();
        if (!ok && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                _bridgeErrorText(AppLocalizations.of(context)!),
              ),
            ),
          );
        }
      } else {
        await _bridgeService.stop();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _statusText() {
    if (_com0comInstalled == false) {
      return AppText.ui('com0com 未安装（需安装虚拟串口对工具）');
    }
    if (!_linkReady) {
      return AppText.ui('请先连接 4G 数传后再启用桥接');
    }
    if (_bridgeService.isActive) {
      return AppText.ui('桥接已激活，地面站可连接外部端口');
    }
    if (_probeOk == true) {
      return AppText.ui('端口探测成功，可开启桥接');
    }
    if (_probeOk == false) {
      return '${AppText.ui('未找到内部端口 ')}${_internalPortController.text.trim()}';
    }
    return AppText.ui('配置虚拟串口对后，将 4G 数据透传至外部 COM');
  }

  @override
  Widget build(BuildContext context) {
    final bridgeActive = _bridgeService.isActive;
    final com0comOk = _com0comInstalled != false;
    final canToggle = _linkReady && !_busy && com0comOk;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AgcSwitchTile(
          title: AppText.tr('启用串口桥接', 'Enable serial bridge'),
          subtitle: _statusText(),
          icon: Icons.settings_input_component,
          accentColor: AgcPalette.connection,
          value: bridgeActive,
          onChanged:
              (canToggle || bridgeActive) && !_busy ? _toggleBridge : null,
        ),
        if (_com0comInstalled == false)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AgcSpacing.lg,
              0,
              AgcSpacing.lg,
              AgcSpacing.sm,
            ),
            child: Text(
              AppText.ui('请安装 com0com 并创建虚拟串口对（内部/外部端口）。'),
              style: TextStyle(
                color: AgcSurface.textTertiary(context),
                fontSize: AgcType.caption,
                height: 1.35,
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AgcSpacing.lg,
            AgcSpacing.sm,
            AgcSpacing.lg,
            AgcSpacing.sm,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 480;
              final internal = TextField(
                controller: _internalPortController,
                enabled: !bridgeActive,
                cursorColor: Theme.of(context).colorScheme.primary,
                decoration: _fieldDecoration(AppText.ui('内部端口（虚拟对）')),
                style: _fieldTextStyle(context),
              );
              final external = TextField(
                controller: _externalPortController,
                enabled: !bridgeActive,
                cursorColor: Theme.of(context).colorScheme.primary,
                decoration: _fieldDecoration(AppText.ui('外部端口（地面站）')).copyWith(
                  suffixIcon: IconButton(
                    icon: Icon(Icons.copy, size: 18),
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    onPressed: () {
                      final text = _externalPortController.text.trim();
                      if (text.isEmpty) return;
                      Clipboard.setData(ClipboardData(text: text));
                    },
                  ),
                ),
                style: _fieldTextStyle(context),
              );
              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: internal),
                    const SizedBox(width: AgcSpacing.sm),
                    Expanded(child: external),
                  ],
                );
              }
              return Column(
                children: [
                  internal,
                  const SizedBox(height: AgcSpacing.sm),
                  external,
                ],
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AgcSpacing.lg,
            AgcSpacing.sm,
            AgcSpacing.lg,
            AgcSpacing.lg,
          ),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: bridgeActive || _busy ? null : _probePort,
              child: Text(AppText.tr('测试端口', 'Test port')),
            ),
          ),
        ),
      ],
    );

    if (widget.bareLayout) return content;

    return AgcFlatPanel(
      radius: AgcRadius.lg,
      padding: const EdgeInsets.all(AgcSpacing.md),
      child: content,
    );
  }
}
