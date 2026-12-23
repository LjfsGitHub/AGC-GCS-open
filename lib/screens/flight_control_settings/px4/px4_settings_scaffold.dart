import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../../providers/telemetry_provider.dart';
import '../../../protocol/mavlink_command_builder.dart';
import '../../../services/fc_settings_param_manifest.dart';
import '../../../widgets/parameter_load_circular_indicator.dart';
import 'px4_fc_param_helpers.dart';

/// PX4 专属设置页的通用骨架。
///
/// 9 个 PX4 页面（概况/标定/输出/模式/电源/PID/GPS/DroneCAN/全部参数）都要做
/// 同样的四件事：进页拉参、加载态、参数未到齐时的空态、参数就绪后渲染。
/// 抽到这里避免每页重复样板代码，也让"参数缺失"的表现全局一致。
///
/// 与 ArduPilot 页面完全独立：本骨架只依赖 [Px4ParamDetect] 风格的前缀探测
/// 和 [screenId] 对应的 PX4 参数清单，从不回退到 AP 参数名。
class Px4SettingsScaffold extends StatefulWidget {
  /// 对应 [FcSettingsScreenId] 的稳定 ID，用于进页按需拉参。
  final String screenId;

  /// 参数是否就绪的判据。默认用 [probe]，为空则只判断参数表非空。
  final bool Function(Map<String, dynamic> params)? isReady;

  /// 参数未就绪时的提示文案，默认用 `loc.fcPx4ParamsNotLoaded`。
  final String? emptyMessage;

  /// 就绪后的内容构建器。
  final Widget Function(
    BuildContext context,
    Map<String, dynamic> params,
    int mavType,
  ) build;

  /// 是否在参数未就绪时仍渲染内容（默认 false，显示空态）。
  final bool renderWhenEmpty;

  /// 是否需要进入页面时自动请求参数（默认 true）。
  final bool autoLoad;

  const Px4SettingsScaffold({
    super.key,
    required this.screenId,
    required this.build,
    this.isReady,
    this.emptyMessage,
    this.renderWhenEmpty = false,
    this.autoLoad = true,
  });

  @override
  State<Px4SettingsScaffold> createState() => _Px4SettingsScaffoldState();
}

class _Px4SettingsScaffoldState extends State<Px4SettingsScaffold> {
  @override
  void initState() {
    super.initState();
    if (!widget.autoLoad) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = Provider.of<TelemetryProvider>(context, listen: false);
      if (!provider.isConnected) return;
      provider.requestFcScreenParameters(widget.screenId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;

    return Consumer<TelemetryProvider>(
      builder: (context, provider, _) {
        final params = provider.parameters;
        final mavType = provider.telemetryData.mavType;

        // 首次加载：参数表还空着
        if (provider.isLoadingParameters && params.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ParameterLoadCircularIndicator(),
                const SizedBox(height: 12),
                Text(
                  loc.refreshParameters,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          );
        }

        final ready = widget.isReady?.call(params) ?? params.isNotEmpty;
        if (!ready && !widget.renderWhenEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                widget.emptyMessage ?? loc.fcPx4ParamsNotLoaded,
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
          );
        }

        return widget.build(context, params, mavType);
      },
    );
  }
}

/// `px4ParamTiles` / `Px4ParamGroup` 需要的公共常量。
const int kPx4Autopilot = MavlinkCommandBuilder.MAV_AUTOPILOT_PX4;

/// 判定 PX4 参数是否已加载（有 `SYS_AUTOSTART` 或任意 `COM_`/`SYS_` 前缀）。
bool px4CoreParamsReady(Map<String, dynamic> params) {
  if (params.isEmpty) return false;
  if (px4HasParam(params, 'SYS_AUTOSTART')) return true;
  for (final key in params.keys) {
    final k = key.toString();
    if (k.startsWith('SYS_') || k.startsWith('COM_')) return true;
  }
  return false;
}
