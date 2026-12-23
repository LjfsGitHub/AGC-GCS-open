import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/telemetry_provider.dart';
import '../../services/fc_settings_param_manifest.dart';
import '../../utils/custom_alert.dart';
import '../../services/serial_port_name_service.dart';
import '../../services/parameter_metadata_service.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../widgets/parameter_load_circular_indicator.dart';
import '../../models/screen_context.dart';
import '../../providers/ai_context_registry_provider.dart';
import '../../theme/agc_tokens.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';
import '../../utils/app_text.dart';

String _serialPortLocalText(
  BuildContext context, {
  required String zh,
  required String en,
}) {
  final code = Localizations.localeOf(context).languageCode;
  return code.startsWith('zh') ? zh : en;
}

bool _hasSerialBaudParam(Map<String, dynamic> parameters, int portNum) {
  for (final key in parameters.keys) {
    final upper = key.toString().toUpperCase();
    if (upper == 'SERIAL${portNum}_BAUD' ||
        upper == 'SERIAL${portNum}_BAUDRTE') {
      return true;
    }
  }
  return false;
}

/// 检测可用串口编号（对齐 MP ConfigSerial：按 SERIALn_BAUD 存在与否，
/// 与 uarts.txt 里 UART/TELEM 编号是否等于 SER 无关）。
List<int> _detectSerialPortNumbers(Map<String, dynamic> parameters) {
  var maxPort = 0;
  for (final paramKey in parameters.keys) {
    final match = RegExp(r'^SERIAL(\d+)_(BAUD|BAUDRTE)$')
        .firstMatch(paramKey.toString().toUpperCase());
    if (match == null) continue;
    final portNum = int.tryParse(match.group(1) ?? '');
    if (portNum != null && portNum > maxPort) {
      maxPort = portNum;
    }
  }
  if (maxPort <= 0) return const [];

  // MP：从 1 扫到 max，缺 _BAUD 的编号跳过（支持非连续编号）。
  final ports = <int>[];
  for (var i = 1; i <= maxPort; i++) {
    if (_hasSerialBaudParam(parameters, i)) {
      ports.add(i);
    }
  }
  return ports;
}

bool _mapHasSerialParams(Map<String, dynamic> parameters) {
  for (final key in parameters.keys) {
    if (key.toString().toUpperCase().startsWith('SERIAL')) {
      return true;
    }
  }
  return false;
}

/// ArduPilot AP_SerialManager 协议码已用到 50（IOMCU），预留到 63。
/// 不再硬编码 43：43 只是 MAVLink High Latency，44 起还有 IRC Tramp/DDS/PPP 等。
const int kMaxSerialProtocolCode = 63;

/// 校验协议码是否在合法范围内（-1 ~ 63）
bool isValidSerialProtocolCode(int v) =>
    v >= -1 && v <= kMaxSerialProtocolCode;

/// Port设置状态数据（用于Selector优化性能）
class _SerialPortSettingsSelectorState {
  final Set<String> serialParamNames; // 只保存串口参数名集合，而不是所有参数值
  final bool isLoading;

  _SerialPortSettingsSelectorState({
    required this.serialParamNames,
    required this.isLoading,
  });
}

/// 串口设置Widget
class SerialPortSettings extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;

  const SerialPortSettings({
    super.key,
    required this.setParameterSync,
  });

  @override
  State<SerialPortSettings> createState() => _SerialPortSettingsState();
}

class _SerialPortSettingsState extends State<SerialPortSettings> {
  /// 在 initState 缓存：dispose 阶段 element 已停用，
  /// `context.read` 会抛「Looking up a deactivated widget's ancestor」，
  /// 被 catch 吞掉后 `unregister` 其实没执行，注册表会一直持有已销毁页面。
  AiContextRegistryProvider? _aiContextRegistry;

  bool _hasParameterChanged = false; // 标记是否有参数被修改

  // Port更新节流机制（降低刷新频率）
  Timer? _portUpdateTimer;
  Map<String, dynamic>? _pendingParameters;
  bool? _pendingIsLoading;
  static const Duration _portUpdateThrottle =
      Duration(milliseconds: 1000); // Port1000ms更新一次（1秒1次）

  // 是否已尝试从飞控读取Port名称
  bool _hasTriedLoadPortNames = false;
  int? _lastPortNameTargetSys;
  int? _lastPortNameTargetComp;

  @override
  void initState() {
    super.initState();
    // 该页在部分宿主（如固件页单独复用）里没有注册表，取不到就跳过——
    // 与之前 dispose 里的 try/catch 行为一致，但不影响正常宿主里的注销。
    try {
      _aiContextRegistry = context.read<AiContextRegistryProvider>();
    } catch (_) {}
    // 元数据解析完成后刷新，协议下拉从后备表切换到完整枚举（含 44+）
    ParameterMetadataService.instance.metadataRevision
        .addListener(_onMetadataReady);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        context.read<AiContextRegistryProvider>().register(
              ownerToken: this,
              builder: _buildAiScreenContext,
            );
      } catch (e) {
        debugPrint('⚠️ [串口设置] 注册 AiContextRegistryProvider 失败: $e');
      }
      // USB/本地链路默认不自动全量拉参；进端口页时按 manifest 拉 SERIAL*（与 PX4 页一致）。
      _requestSerialParamsIfNeeded();
    });
  }

  void _onMetadataReady() {
    if (mounted) setState(() {});
  }

  void _requestSerialParamsIfNeeded() {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    if (!provider.isConnected) return;
    if (_mapHasSerialParams(provider.parameters)) return;
    provider.requestFcScreenParameters(
      FcSettingsScreenId.serialPort,
      mavType: provider.telemetryData.mavType,
    );
  }

  @override
  void dispose() {
    ParameterMetadataService.instance.metadataRevision
        .removeListener(_onMetadataReady);
    _aiContextRegistry?.unregister(this);
    _portUpdateTimer?.cancel();
    super.dispose();
  }

  ScreenContext? _buildAiScreenContext() {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final parameters = provider.parameters;
    final related = <String, double>{};
    for (final entry in parameters.entries) {
      if (entry.key.toString().toUpperCase().startsWith('SERIAL') &&
          entry.value is num) {
        related[entry.key.toString()] = (entry.value as num).toDouble();
      }
    }
    if (related.isEmpty) return null;
    return ScreenContext(
      type: ScreenType.flightControlSerialPort,
      name: AppText.ui('飞控设置 - 串口设置'),
      description: AppText.ui('串口协议、波特率等通信参数（来源于当前飞控参数）'),
      relatedParameters: related,
    );
  }

  /// 尝试从飞控读取真实 UART 映射（`@SYS/uarts.txt`，与 MP ConfigSerial 一致）。
  void _tryLoadPortNamesFromFC(TelemetryProvider provider) async {
    if (!provider.isConnected) {
      _hasTriedLoadPortNames = false;
      SerialPortNameService().clearOnDisconnect();
      return;
    }

    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final systemId = fcT.$1;
    final componentId = fcT.$2;
    if (_lastPortNameTargetSys != systemId ||
        _lastPortNameTargetComp != componentId) {
      _hasTriedLoadPortNames = false;
      SerialPortNameService().resetForConnectionTarget(systemId, componentId);
      _lastPortNameTargetSys = systemId;
      _lastPortNameTargetComp = componentId;
    }

    final portNameService = SerialPortNameService();
    if (_hasTriedLoadPortNames &&
        (portNameService.hasUartNamesFromFC || portNameService.isLoading)) {
      return;
    }

    final ftpService = provider.ftpService;
    if (ftpService == null) {
      debugPrint('⚠️ [SerialPortSettings] FTP 服务未就绪，稍后重试 uarts.txt');
      return;
    }

    _hasTriedLoadPortNames = true;

    try {
      // 最多两轮：首轮可能因链路刚就绪失败
      var success = await portNameService.loadPortNamesFromFC(
        ftpService,
        systemId,
        componentId,
        force: true,
      );
      if (!success && mounted && provider.isConnected) {
        await Future<void>.delayed(const Duration(milliseconds: 800));
        if (!mounted || !provider.isConnected) return;
        success = await portNameService.loadPortNamesFromFC(
          provider.ftpService ?? ftpService,
          systemId,
          componentId,
          force: true,
        );
      }

      if (success) {
        debugPrint(
            '✅ [SerialPortSettings] 真实 UART 映射: ${portNameService.uartNamesFromFC}');
      } else {
        debugPrint(
            '⚠️ [SerialPortSettings] 未能读取 uarts.txt，暂用占位 UARTn（与 SER 同号）');
        // 允许再次进入页面时重试
        _hasTriedLoadPortNames = false;
      }
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('❌ [SerialPortSettings] 读取Port名称失败: $e');
      _hasTriedLoadPortNames = false;
    }
  }

  /// 节流更新Port参数（降低刷新频率）
  void _throttledUpdatePortParameters(
      Map<String, dynamic> parameters, bool isLoading) {
    _pendingParameters = parameters;
    _pendingIsLoading = isLoading;

    // 取消之前的定时器
    _portUpdateTimer?.cancel();

    // 启动新的定时器，延迟更新
    _portUpdateTimer = Timer(_portUpdateThrottle, () {
      if (mounted) {
        setState(() {
          // 触发UI更新
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // 使用Selector优化性能，只监听参数相关数据
    return Selector<TelemetryProvider, _SerialPortSettingsSelectorState>(
      selector: (context, provider) {
        // 第一层优化：只选择串口相关参数（SERIAL / BRD_SER*，大小写不敏感）
        final allParameters = provider.parameters;
        final serialParamNames = <String>{};
        for (final entry in allParameters.entries) {
          final upper = entry.key.toString().toUpperCase();
          if (upper.startsWith('SERIAL') || upper.startsWith('BRD_SER')) {
            serialParamNames.add(entry.key);
          }
        }
        return _SerialPortSettingsSelectorState(
          serialParamNames: serialParamNames, // 只保存参数名集合
          isLoading: provider.isFcParamsLoadingForUi,
        );
      },
      shouldRebuild: (prev, next) {
        // 检查参数是否变化
        if (prev.isLoading != next.isLoading) return true;
        // 第一层优化：只检查串口参数名集合是否变化（参数名集合变化时重建，用于显示/隐藏输入框）
        if (prev.serialParamNames.length != next.serialParamNames.length)
          return true;
        // 检查参数名集合是否变化（用于显示/隐藏参数输入框）
        if (!prev.serialParamNames.containsAll(next.serialParamNames) ||
            !next.serialParamNames.containsAll(prev.serialParamNames)) {
          return true;
        }
        // 参数值的变化由内层Selector处理（第二层优化），这里不需要检查
        return false;
      },
      builder: (context, selectorState, child) {
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        final scheme = Theme.of(context).colorScheme;

        // 从provider获取串口参数值（用于构建UI）
        final serialParameters = <String, dynamic>{};
        for (final paramName in selectorState.serialParamNames) {
          final paramValue = provider.parameters[paramName];
          if (paramValue != null) {
            serialParameters[paramName] = paramValue;
          }
        }

        // 使用节流更新Port参数（降低刷新频率）
        _throttledUpdatePortParameters(
            serialParameters, selectorState.isLoading);

        // 使用缓存的参数或当前参数
        final parameters = _pendingParameters ?? serialParameters;
        final isLoading = _pendingIsLoading ?? selectorState.isLoading;

        // 已连接但尚无 SERIAL*：触发按页拉参（USB / DTU 均需要）
        final needSerialParams = provider.isConnected &&
            !_mapHasSerialParams(provider.parameters) &&
            !isLoading;
        if (needSerialParams) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _requestSerialParamsIfNeeded();
          });
        }

        // 检查参数是否已加载 / 正在拉取
        if (isLoading ||
            (provider.isConnected && parameters.isEmpty)) {
          return Center(
            child: FlightControlParameterLoadingColumn(
              loadingMessage: AppLocalizations.of(context)!.loadingParameters,
              message: AppLocalizations.of(context)!.noParameterData,
              messageColor: scheme.onSurfaceVariant,
            ),
          );
        }

        // 尝试从飞控读取Port名称（仅在连接时且未尝试过时执行）
        // UART 名仅作副标题；失败不影响下方 SERIAL 端口列表显示。
        if (provider.isConnected && !_hasTriedLoadPortNames) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _tryLoadPortNamesFromFC(provider);
          });
        }

        // 检测可用串口（与 MP ConfigSerial 一致：需存在 SERIALn_BAUD）
        // 注意：列表完全由参数决定，与 uarts.txt 中 SER/UART 是否同号无关。
        final serialPorts = _detectSerialPortNumbers(
          parameters.isNotEmpty ? parameters : provider.parameters,
        );
        if (serialPorts.isEmpty) {
          return Center(
            child: Text(
              AppLocalizations.of(context)!.noParameterData,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          );
        }

        return SizedBox.expand(
          child: Padding(
            padding: const EdgeInsets.all(AgcSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: FcSettingsSectionContainer(
                    padding: const EdgeInsets.all(AgcSpacing.md),
                    margin: EdgeInsets.zero,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final narrow = FcSettingsUi.isLayoutNarrow(
                          context,
                          maxWidth: constraints.maxWidth,
                        );
                        return Column(
                          children: [
                            if (!narrow) ...[
                              _SerialPortTableHeader(),
                              Divider(
                                height: 1,
                                thickness: 1,
                                color: scheme.outlineVariant
                                    .withValues(alpha: 0.5),
                              ),
                            ],
                            Expanded(
                              child: SingleChildScrollView(
                                physics:
                                    const AlwaysScrollableScrollPhysics(),
                                child: Column(
                                  children: [
                                    for (var i = 0;
                                        i < serialPorts.length;
                                        i++) ...[
                                      _SerialPortTableRow(
                                        portNum: serialPorts[i],
                                        provider: provider,
                                        setParameterSync:
                                            (paramName, value) async {
                                          final result =
                                              await widget.setParameterSync(
                                                  paramName, value);
                                          if (result && mounted) {
                                            setState(() {
                                              _hasParameterChanged = true;
                                            });
                                          }
                                          return result;
                                        },
                                      ),
                                      if (i < serialPorts.length - 1)
                                        Divider(
                                          height: 1,
                                          thickness: 1,
                                          color: scheme.outlineVariant
                                              .withValues(alpha: 0.35),
                                        ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            if (_hasParameterChanged)
                              Padding(
                                padding:
                                    const EdgeInsets.only(top: AgcSpacing.md),
                                child: FcSettingsInfoBanner(
                                  message: AppLocalizations.of(context)!
                                      .parametersSavedRestartRequired,
                                  accent: AgcStatus.success,
                                  icon: Icons.check_circle_outline,
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 串口表格表头
class _SerialPortTableHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AgcStatus.info.withValues(alpha: 0.10),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(12),
          topRight: Radius.circular(12),
        ),
      ),
      child: Builder(
        builder: (context) {
          final localizations = AppLocalizations.of(context)!;
          return Row(
            children: [
              SizedBox(
                  width: 132,
                  child: _HeaderText(localizations.portName, Icons.usb)),
              SizedBox(
                  width: 100,
                  child: _HeaderText(localizations.baudRate, Icons.speed)),
              Expanded(
                  child: _HeaderText(
                      localizations.protocol, Icons.settings_ethernet)),
              SizedBox(
                  width: 100,
                  child: _HeaderText(localizations.options, Icons.tune)),
            ],
          );
        },
      ),
    );
  }
}

/// 表头文本
class _HeaderText extends StatelessWidget {
  final String text;
  final IconData icon;

  const _HeaderText(this.text, this.icon);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, color: scheme.onSurface, size: 16),
        const SizedBox(width: 6),
        Text(
          text,
          style: TextStyle(
            color: scheme.onSurface,
            fontSize: AgcType.bodySmall,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}

/// 串口表格行参数签名（仅该 Port 相关 SERIALn_* 变化时重建行）
int _serialPortRowSignature(TelemetryProvider provider, int portNum) {
  final prefix = 'SERIAL$portNum'.toUpperCase();
  return Object.hashAll(
    provider.parameters.entries
        .where((e) => e.key.toString().toUpperCase().startsWith(prefix))
        .map((e) => Object.hash(e.key, e.value)),
  );
}

/// 串口表格行
class _SerialPortTableRow extends StatelessWidget {
  final int portNum;
  final TelemetryProvider provider;
  final Future<bool> Function(String, double) setParameterSync;

  const _SerialPortTableRow({
    required this.portNum,
    required this.provider,
    required this.setParameterSync,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: SerialPortNameService(),
      builder: (context, _) {
        return Selector<TelemetryProvider, int>(
          selector: (_, provider) =>
              _serialPortRowSignature(provider, portNum),
          builder: (context, _, __) {
            final provider =
                Provider.of<TelemetryProvider>(context, listen: false);
            final scheme = Theme.of(context).colorScheme;
            final parameters = provider.parameters;

            final portNameService = SerialPortNameService();
            // 始终显示两行：SERIAL PORT n + UART/TELEM 硬件名
            final displayHardwareName =
                portNameService.getHardwarePortName(portNum, parameters);
            final serialPortTitle = _serialPortLocalText(
              context,
              zh: 'SERIAL PORT $portNum',
              en: 'SERIAL PORT $portNum',
            );

        // 获取当前波特率（支持BAUD和BAUDRTE两种参数名，增加参数验证）
        int? currentBaud;
        final baudParam = parameters['SERIAL${portNum}_BAUD'] ??
            parameters['SERIAL${portNum}_BAUDRTE'];
        if (baudParam != null) {
          try {
            currentBaud = (baudParam as num).toInt();
            // 验证波特率值是否合理（1-1500之间）
            if (currentBaud < 1 || currentBaud > 1500) {
              currentBaud = null;
            }
          } catch (e) {
            currentBaud = null;
          }
        }
        // 如果参数不存在或无效，使用默认值115（115200）
        currentBaud ??= 115;

        // 获取当前协议（增加参数验证）
        int? currentProtocol;
        final protocolParam = parameters['SERIAL${portNum}_PROTOCOL'];
        if (protocolParam != null) {
          try {
            currentProtocol = (protocolParam as num).toInt();
            // 验证协议值是否合理（-1 到 63，44+ 含 IRC Tramp/DDS/PPP 等）
            if (!isValidSerialProtocolCode(currentProtocol)) {
              currentProtocol = null;
            }
          } catch (e) {
            currentProtocol = null;
          }
        }
        // 如果参数不存在或无效，使用默认值-1（None）
        currentProtocol ??= -1;

        return LayoutBuilder(
          builder: (context, constraints) {
            final narrow = FcSettingsUi.isLayoutNarrow(
              context,
              maxWidth: constraints.maxWidth,
            );
            final localizations = AppLocalizations.of(context)!;

            if (narrow) {
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                decoration: BoxDecoration(
                  color: (portNum % 2 == 0)
                      ? scheme.surfaceContainerHighest
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      serialPortTitle,
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      displayHardwareName,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      localizations.baudRate,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Selector<TelemetryProvider, int?>(
                      key: ValueKey('SERIAL${portNum}_BAUD'),
                      selector: (context, provider) {
                        final baudParam =
                            provider.parameters['SERIAL${portNum}_BAUD'] ??
                                provider.parameters['SERIAL${portNum}_BAUDRTE'];
                        if (baudParam != null) {
                          try {
                            final baud = (baudParam as num).toInt();
                            if (baud >= 1 && baud <= 1500) return baud;
                          } catch (e) {
                            return null;
                          }
                        }
                        return null;
                      },
                      shouldRebuild: (prev, next) {
                        if (prev == null && next == null) return false;
                        return prev != next;
                      },
                      builder: (context, baudValue, child) {
                        final effectiveBaud = baudValue ?? currentBaud ?? 57600;
                        return _SerialBaudDropdown(
                          key: ValueKey('SERIAL${portNum}_BAUD_$effectiveBaud'),
                          portNum: portNum,
                          currentBaud: effectiveBaud,
                          setParameterSync: setParameterSync,
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    Text(
                      localizations.protocol,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Selector<TelemetryProvider, int?>(
                      key: ValueKey('SERIAL${portNum}_PROTOCOL'),
                      selector: (context, provider) {
                        final protocolParam =
                            provider.parameters['SERIAL${portNum}_PROTOCOL'];
                        if (protocolParam != null) {
                          try {
                            final protocol = (protocolParam as num).toInt();
                            if (protocol >= -1 && isValidSerialProtocolCode(protocol)) {
                              return protocol;
                            }
                          } catch (e) {
                            return null;
                          }
                        }
                        return null;
                      },
                      shouldRebuild: (prev, next) {
                        if (prev == null && next == null) return false;
                        return prev != next;
                      },
                      builder: (context, protocolValue, child) {
                        final effectiveProtocol =
                            protocolValue ?? currentProtocol ?? 0;
                        return _SerialProtocolDropdown(
                          portNum: portNum,
                          currentProtocol: effectiveProtocol,
                          setParameterSync: setParameterSync,
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _SerialOptionsButton(
                        portNum: portNum,
                        provider: provider,
                        setParameterSync: setParameterSync,
                      ),
                    ),
                  ],
                ),
              );
            }

            return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: (portNum % 2 == 0)
                ? scheme.surfaceContainerHighest
                : Colors.transparent,
          ),
          child: Row(
            children: [
              // Port Name列（与 MP 一致：SERIAL PORT n + uarts.txt 硬件名）
              SizedBox(
                width: 132,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      serialPortTitle,
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      displayHardwareName,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: AgcType.micro,
                        height: 1.2,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              // Speed列
              // 第二层优化：使用独立的Selector，只监听单个参数的值
              SizedBox(
                width: 100,
                child: Selector<TelemetryProvider, int?>(
                  key: ValueKey('SERIAL${portNum}_BAUD'),
                  selector: (context, provider) {
                    final baudParam =
                        provider.parameters['SERIAL${portNum}_BAUD'] ??
                            provider.parameters['SERIAL${portNum}_BAUDRTE'];
                    if (baudParam != null) {
                      try {
                        final baud = (baudParam as num).toInt();
                        if (baud >= 1 && baud <= 1500) return baud;
                      } catch (e) {
                        return null;
                      }
                    }
                    return null;
                  },
                  shouldRebuild: (prev, next) {
                    if (prev == null && next == null) return false;
                    return prev != next;
                  },
                  builder: (context, baudValue, child) {
                    final effectiveBaud = baudValue ?? currentBaud ?? 57600;
                    return _SerialBaudDropdown(
                      key: ValueKey('SERIAL${portNum}_BAUD_$effectiveBaud'),
                      portNum: portNum,
                      currentBaud: effectiveBaud,
                      setParameterSync: setParameterSync,
                    );
                  },
                ),
              ),
              // Protocol列
              // 第二层优化：使用独立的Selector，只监听单个参数的值
              Expanded(
                child: Selector<TelemetryProvider, int?>(
                  key: ValueKey('SERIAL${portNum}_PROTOCOL'),
                  selector: (context, provider) {
                    final protocolParam =
                        provider.parameters['SERIAL${portNum}_PROTOCOL'];
                    if (protocolParam != null) {
                      try {
                        final protocol = (protocolParam as num).toInt();
                        if (protocol >= -1 && isValidSerialProtocolCode(protocol)) {
                          return protocol;
                        }
                      } catch (e) {
                        return null;
                      }
                    }
                    return null;
                  },
                  shouldRebuild: (prev, next) {
                    if (prev == null && next == null) return false;
                    return prev != next;
                  },
                  builder: (context, protocolValue, child) {
                    final effectiveProtocol =
                        protocolValue ?? currentProtocol ?? 0;
                    return _SerialProtocolDropdown(
                      portNum: portNum,
                      currentProtocol: effectiveProtocol,
                      setParameterSync: setParameterSync,
                    );
                  },
                ),
              ),
              // Options列
              SizedBox(
                width: 100,
                child: _SerialOptionsButton(
                  portNum: portNum,
                  provider: provider,
                  setParameterSync: setParameterSync,
                ),
              ),
            ],
          ),
        );
          },
        );
          },
        );
      },
    );
  }
}

/// 串口波特率下拉选择
/// 第二层优化：使用独立的Selector，只监听单个参数的值
class _SerialBaudDropdown extends StatelessWidget {
  final int portNum;
  final int currentBaud;
  final Future<bool> Function(String, double) setParameterSync;

  const _SerialBaudDropdown({
    super.key,
    required this.portNum,
    required this.currentBaud,
    required this.setParameterSync,
  });

  /// 从XML元数据获取波特率选项
  /// 优先从SERIAL1_BAUD获取（因为其他Port使用CopyValuesFrom）
  static List<MapEntry<int, String>> _getBaudRateOptions(int portNum) {
    // 如果元数据未加载，触发异步加载（不等待，使用后备列表）
    ParameterMetadataService.instance.triggerMetadataLoad();

    // 尝试从XML元数据获取（优先使用SERIAL1_BAUD，因为其他Port可能使用CopyValuesFrom）
    final paramName = 'SERIAL${portNum}_BAUD';
    final metadata =
        ParameterMetadataService.instance.getParameterMetadata(paramName);

    // 如果当前Port没有枚举值，尝试从SERIAL1_BAUD获取（处理CopyValuesFrom）
    if (metadata?.enumValues == null || metadata!.enumValues!.isEmpty) {
      if (portNum != 1) {
        final serial1Metadata = ParameterMetadataService.instance
            .getParameterMetadata('SERIAL1_BAUD');
        if (serial1Metadata?.enumValues != null &&
            serial1Metadata!.enumValues!.isNotEmpty) {
          return serial1Metadata.enumValues!.entries
              .map((e) => MapEntry(e.key, e.value))
              .toList()
            ..sort((a, b) => a.key.compareTo(b.key));
        }
      }
    } else {
      // 使用当前Port的枚举值
      return metadata.enumValues!.entries
          .map((e) => MapEntry(e.key, e.value))
          .toList()
        ..sort((a, b) => a.key.compareTo(b.key));
    }

    // 如果XML中没有，使用硬编码的默认列表（向后兼容）
    return [
      const MapEntry(1, '1200'),
      const MapEntry(2, '2400'),
      const MapEntry(4, '4800'),
      const MapEntry(9, '9600'),
      const MapEntry(19, '19200'),
      const MapEntry(38, '38400'),
      const MapEntry(57, '57600'),
      const MapEntry(111, '111100'),
      const MapEntry(115, '115200'),
      const MapEntry(230, '230400'),
      const MapEntry(256, '256000'),
      const MapEntry(460, '460800'),
      const MapEntry(500, '500000'),
      const MapEntry(921, '921600'),
      const MapEntry(1500, '1500000'),
    ];
  }

  static String _getBaudRateLabel(int value, int portNum) {
    final options = _getBaudRateOptions(portNum);
    final option = options.firstWhere(
      (e) => e.key == value,
      orElse: () => MapEntry(value, '$value'),
    );
    return option.value;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final currentLabel = _getBaudRateLabel(currentBaud, portNum);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _showBaudRateSelector(context),
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: scheme.outlineVariant,
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  currentLabel,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 11,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.arrow_drop_down,
                color: AgcStatus.info.withValues(alpha: 0.8),
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showBaudRateSelector(BuildContext context) async {
    final baudOptions = _getBaudRateOptions(portNum);

    final selectedBaud = await showDialog<MapEntry<int, String>>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? Theme.of(context).colorScheme.surfaceContainerHighest
            : Colors.white,
        title: Text(
          AppLocalizations.of(context)!.selectSerialPortBaudRate(portNum),
          style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: baudOptions.length,
            itemBuilder: (context, index) {
              final option = baudOptions[index];
              final isSelected = option.key == currentBaud;
              return ListTile(
                selected: isSelected,
                selectedTileColor: AgcStatus.info.withValues(alpha: 0.2),
                title: Text(
                  option.value,
                  style: TextStyle(
                    color: isSelected
                        ? AgcStatus.info
                        : Theme.of(context).colorScheme.onSurface,
                    fontWeight:
                        isSelected ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
                onTap: () {
                  Navigator.pop(context, option);
                },
              );
            },
          ),
        ),
      ),
    );

    if (selectedBaud != null && selectedBaud.key != currentBaud) {
      if (!context.mounted) return;
      // 同时设置BAUD和BAUDRTE，确保兼容性
      final parameters =
          Provider.of<TelemetryProvider>(context, listen: false).parameters;
      final hasBaud = parameters.containsKey('SERIAL${portNum}_BAUD');
      final hasBaudrte = parameters.containsKey('SERIAL${portNum}_BAUDRTE');

      bool success = false;
      // 如果存在BAUD参数，设置它
      if (hasBaud) {
        success = await setParameterSync(
            'SERIAL${portNum}_BAUD', selectedBaud.key.toDouble());
      }
      // 如果存在BAUDRTE参数，也设置它（可能同时存在两个参数）
      if (hasBaudrte) {
        final success2 = await setParameterSync(
            'SERIAL${portNum}_BAUDRTE', selectedBaud.key.toDouble());
        success = success || success2;
      }
      // 如果两个参数都不存在，默认设置BAUDRTE（新版本标准）
      if (!hasBaud && !hasBaudrte) {
        success = await setParameterSync(
            'SERIAL${portNum}_BAUDRTE', selectedBaud.key.toDouble());
      }

      if (success) {
        // 显示成功提示
        if (context.mounted) {
          CustomAlert.showSuccess(
              context,
              AppLocalizations.of(context)!
                  .serialPortBaudRateSet(portNum, selectedBaud.key),
              duration: const Duration(seconds: 1));
        }
      }
    }
  }
}

/// 串口协议下拉选择
class _SerialProtocolDropdown extends StatelessWidget {
  final int portNum;
  final int currentProtocol;
  final Future<bool> Function(String, double) setParameterSync;

  const _SerialProtocolDropdown({
    required this.portNum,
    required this.currentProtocol,
    required this.setParameterSync,
  });

  /// 兜底协议表：与 ArduPilot AP_SerialManager 对齐（pdef 缺项时补齐，
  /// 含 44 IRC Tramp / 45 DDS XRCE / 46 IMUDATA / 48 PPP / 49 i-BUS / 50 IOMCU）
  static const List<MapEntry<int, String>> _fallbackProtocolOptions = [
    MapEntry(-1, 'None'),
    MapEntry(1, 'MAVLink1'),
    MapEntry(2, 'MAVLink2'),
    MapEntry(3, 'Frsky D'),
    MapEntry(4, 'Frsky SPort'),
    MapEntry(5, 'GPS'),
    MapEntry(7, 'Alexmos Gimbal Serial'),
    MapEntry(8, 'SToRM32 Gimbal Serial'),
    MapEntry(9, 'Rangefinder'),
    MapEntry(10, 'FrSky SPort Passthrough (OpenTX)'),
    MapEntry(11, 'Lidar360'),
    MapEntry(13, 'Beacon'),
    MapEntry(14, 'Volz servo out'),
    MapEntry(15, 'SBus servo out'),
    MapEntry(16, 'ESC Telemetry'),
    MapEntry(17, 'Devo Telemetry'),
    MapEntry(18, 'OpticalFlow'),
    MapEntry(19, 'RobotisServo'),
    MapEntry(20, 'NMEA Output'),
    MapEntry(21, 'WindVane'),
    MapEntry(22, 'SLCAN'),
    MapEntry(23, 'RCIN'),
    MapEntry(24, 'MegaSquirt EFI'),
    MapEntry(25, 'LTM'),
    MapEntry(26, 'RunCam'),
    MapEntry(27, 'HottTelem'),
    MapEntry(28, 'Scripting'),
    MapEntry(29, 'Crossfire VTX'),
    MapEntry(30, 'Generator'),
    MapEntry(31, 'Winch'),
    MapEntry(32, 'MSP'),
    MapEntry(33, 'DJI FPV'),
    MapEntry(34, 'AirSpeed'),
    MapEntry(35, 'ADSB'),
    MapEntry(36, 'AHRS'),
    MapEntry(37, 'SmartAudio'),
    MapEntry(38, 'FETtecOneWire'),
    MapEntry(39, 'Torqeedo'),
    MapEntry(40, 'AIS'),
    MapEntry(41, 'CoDevESC'),
    MapEntry(42, 'DisplayPort'),
    MapEntry(43, 'MAVLink High Latency'),
    MapEntry(44, 'IRC Tramp'),
    MapEntry(45, 'DDS XRCE'),
    MapEntry(46, 'IMUDATA'),
    MapEntry(48, 'PPP'),
    MapEntry(49, 'i-BUS Telemetry'),
    MapEntry(50, 'IOMCU'),
  ];

  /// 从XML元数据获取协议选项
  /// 优先从SERIAL1_PROTOCOL获取（因为其他Port使用CopyValuesFrom）
  /// 元数据优先、后备表补齐：避免旧元数据/未就绪时丢 44+ 枚举
  static List<MapEntry<int, String>> _getProtocolOptions(int portNum) {
    // 如果元数据未加载，触发异步加载（不等待，先显示后备表）
    ParameterMetadataService.instance.triggerMetadataLoad();

    final merged = <int, String>{
      for (final e in _fallbackProtocolOptions) e.key: e.value,
    };

    // 尝试从XML元数据获取（优先使用SERIAL1_PROTOCOL，因为其他Port可能使用CopyValuesFrom）
    final paramName = 'SERIAL${portNum}_PROTOCOL';
    var metadata =
        ParameterMetadataService.instance.getParameterMetadata(paramName);

    // 如果当前Port没有枚举值，尝试从SERIAL1_PROTOCOL获取（处理CopyValuesFrom）
    if (metadata?.enumValues == null || metadata!.enumValues!.isEmpty) {
      if (portNum != 1) {
        metadata = ParameterMetadataService.instance
            .getParameterMetadata('SERIAL1_PROTOCOL');
      }
    }
    final enumValues = metadata?.enumValues;
    if (enumValues != null && enumValues.isNotEmpty) {
      merged.addAll(enumValues); // 元数据覆盖同名项，保留其翻译
    }

    return merged.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
  }

  static String _getProtocolLabel(int value, int portNum,
      {String? unknownLabel}) {
    final options = _getProtocolOptions(portNum);
    final option = options.firstWhere(
      (e) => e.key == value,
      orElse: () => MapEntry(value, '${unknownLabel ?? 'Unknown'}($value)'),
    );
    return option.value;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final localizations = AppLocalizations.of(context);
    final currentLabel = _getProtocolLabel(currentProtocol, portNum,
        unknownLabel: localizations?.unknown);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _showProtocolSelector(context),
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: scheme.outlineVariant,
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  currentLabel,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 11,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.arrow_drop_down,
                color: AgcStatus.info.withOpacity(0.8),
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showProtocolSelector(BuildContext context) async {
    final protocolOptions = _getProtocolOptions(portNum);

    final selectedProtocol = await showDialog<MapEntry<int, String>>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? Theme.of(context).colorScheme.surfaceContainerHighest
            : Colors.white,
        title: Text(
          AppLocalizations.of(context)!.selectSerialPortProtocol(portNum),
          style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: protocolOptions.length,
            itemBuilder: (context, index) {
              final option = protocolOptions[index];
              final isSelected = option.key == currentProtocol;
              return ListTile(
                selected: isSelected,
                selectedTileColor: AgcStatus.info.withValues(alpha: 0.2),
                title: Text(
                  option.value,
                  style: TextStyle(
                    color: isSelected
                        ? AgcStatus.info
                        : Theme.of(context).colorScheme.onSurface,
                    fontWeight:
                        isSelected ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
                onTap: () {
                  Navigator.pop(context, option);
                },
              );
            },
          ),
        ),
      ),
    );

    if (selectedProtocol != null && selectedProtocol.key != currentProtocol) {
      final success = await setParameterSync(
          'SERIAL${portNum}_PROTOCOL', selectedProtocol.key.toDouble());

      if (success) {
        // 显示成功提示
        if (context.mounted) {
          CustomAlert.showSuccess(
              context,
              AppLocalizations.of(context)!
                  .serialPortProtocolSet(portNum, selectedProtocol.value),
              duration: const Duration(seconds: 1));
        }
      }
    }
  }
}

/// 串口选项按钮
class _SerialOptionsButton extends StatelessWidget {
  final int portNum;
  final TelemetryProvider provider;
  final Future<bool> Function(String, double) setParameterSync;

  const _SerialOptionsButton({
    required this.portNum,
    required this.provider,
    required this.setParameterSync,
  });

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: () => _showSerialOptionsDialog(context),
      style: ElevatedButton.styleFrom(
        backgroundColor: AgcStatus.success.withOpacity(0.2),
        foregroundColor: AgcStatus.success,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: BorderSide(
            color: AgcStatus.success.withOpacity(0.5),
            width: 1,
          ),
        ),
      ),
      child: const Text(
        'Set Bitmask',
        style: TextStyle(
          fontSize: AgcType.micro,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  Future<void> _showSerialOptionsDialog(BuildContext context) async {
    final parameters = provider.parameters;
    final optionsParam = parameters['SERIAL${portNum}_OPTIONS'];
    final currentOptions =
        optionsParam != null ? (optionsParam as num).toInt() : 0;

    // 选项位掩码
    final optionBits = [
      const MapEntry(0, 'InvertRX'),
      const MapEntry(1, 'InvertTX'),
      const MapEntry(2, 'HalfDuplex'),
      const MapEntry(3, 'Swap'),
      const MapEntry(4, 'RX_PullDown'),
      const MapEntry(5, 'RX_PullUp'),
      const MapEntry(6, 'TX_PullDown'),
      const MapEntry(7, 'TX_PullUp'),
      const MapEntry(8, 'RX_NoDMA'),
      const MapEntry(9, 'TX_NoDMA'),
      const MapEntry(10, 'Don\'t forward mavlink to/from'),
      const MapEntry(11, 'DisableFIFO'),
      const MapEntry(12, 'Ignore Streamrate'),
    ];

    final selectedOptions = List<bool>.generate(optionBits.length, (index) {
      return (currentOptions & (1 << index)) != 0;
    });

    final result = await showDialog<int>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? Theme.of(context).colorScheme.surfaceContainerHighest
              : Colors.white,
          title: Text(
            AppLocalizations.of(context)!.serialPortOptions(portNum),
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: optionBits.length,
              itemBuilder: (context, index) {
                final option = optionBits[index];
                return CheckboxListTile(
                  title: Text(
                    option.value,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontSize: AgcType.bodySmall,
                    ),
                  ),
                  value: selectedOptions[index],
                  onChanged: (value) {
                    setState(() {
                      selectedOptions[index] = value ?? false;
                    });
                  },
                  activeColor: AgcStatus.info,
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(AppLocalizations.of(context)!.cancel),
            ),
            TextButton(
              onPressed: () {
                // 计算位掩码值
                int newOptions = 0;
                for (int i = 0; i < selectedOptions.length; i++) {
                  if (selectedOptions[i]) {
                    newOptions |= (1 << i);
                  }
                }
                Navigator.pop(context, newOptions);
              },
              child: Text(AppLocalizations.of(context)!.confirm),
            ),
          ],
        ),
      ),
    );

    if (result != null && result != currentOptions) {
      final success =
          await setParameterSync('SERIAL${portNum}_OPTIONS', result.toDouble());

      if (success) {
        // 显示成功提示
        if (context.mounted) {
          CustomAlert.showSuccess(context,
              AppLocalizations.of(context)!.serialPortOptionsUpdated(portNum),
              duration: const Duration(seconds: 1));
        }
      }
    }
  }
}
