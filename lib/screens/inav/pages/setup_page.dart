import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:math' as math;

import '../../../l10n/app_localizations.dart';
import '../../../providers/inav/setup_provider.dart';
import '../../../providers/inav_capabilities_provider.dart';
import '../../../services/connection_service.dart';
import '../../../models/inav/inav_mixer_preset_models.dart';
import '../../../models/inav/inav_setup_models.dart';
import '../../../models/inav/inav_misc_models.dart';
import '../../../utils/webview2_check.dart';
import '../../../widgets/attitude_indicator_widget.dart';
import '../../../widgets/compass_widget.dart';
import '../../../widgets/three_d/attitude_3d_view.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../utils/app_text.dart';
import '../../../theme/agc_tokens.dart';

String _setupText(BuildContext context, {required String zh, required String en}) {
  final isZh =
      Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
  return isZh ? zh : en;
}

class InavSetupPage extends StatefulWidget {
  /// 页面可见性句柄（配置器传入）。3D 视图据此在切走后停止推送姿态，
  /// 缩小 WebView2 跨进程调用的在途窗口（原生崩溃的触发条件之一）。
  final ValueListenable<String?>? activity;

  const InavSetupPage({super.key, this.activity});

  @override
  State<InavSetupPage> createState() => _InavSetupPageState();
}

/// 页面单独使用（无 activity 注入）时用的常量，等价于「始终可见」。
final ValueNotifier<String?> _alwaysVisible = ValueNotifier<String?>('setup');

class _InavSetupPageState extends State<InavSetupPage> {
  double _yawFixDeg = 0.0;
  bool _force2d = false;
  String? _last3dError;
  int _webViewEpoch = 0;
  late final Future<WebView2CheckResult> _webView2 = checkWebView2Runtime();
  InavSetupProvider? _setup;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final cs = ConnectionService();
      // 只在 USB 尚未完成 MSP 探测时短暂等待（最多 1.5s，一探测完立刻继续）。
      // 原来是 40×100ms（最多 4s）+ 无条件 500ms，用户看到的就是「进页面先空转」。
      if (cs.currentType == ConnectionType.usb && !cs.usbMspProbeFinished) {
        for (var i = 0; i < 15 && !cs.usbMspProbeFinished; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          if (!mounted) return;
        }
      }
      if (!mounted) return;
      final p = _setup ?? context.read<InavSetupProvider>();
      _setup = p;
      await p.refreshOnce();
      if (!mounted) return;
      // 直接进 20Hz；姿态走 ValueNotifier，不会带着整页重建
      p.startPolling();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Cache provider reference for dispose(); do not look it up during unmount.
    _setup ??= context.read<InavSetupProvider>();
  }

  @override
  void dispose() {
    _setup?.stopPolling();
    super.dispose();
  }

  static void _showSetupWizardDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_setupText(ctx, zh: AppText.tr('首次设置指引', 'First-time setup guide'), en: 'First setup guide')),
        content: SingleChildScrollView(
          child: Text(
            AppText.ui('1. Port：在「Port」页为接收机选择串口与协议（如 SBUS、iBUS），为 GPS 选择串口与协议。\n\n') +
            AppText.ui('2. 接收机：在「接收机」页确认通道与映射正确。\n\n') +
            AppText.ui('3. 校准：在「校准」页完成加速度计与罗盘校准。\n\n') +
            AppText.ui('4. 其他：根据需要配置混控、失控保护、PID 等。'),
            style: TextStyle(height: 1.4),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(AppLocalizations.of(ctx)!.inavOk),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 只用于订阅能力变化（固件/串口能力刷新时重建本页），值本身不直接使用。
    context.watch<InavCapabilitiesProvider>();

    return Consumer<InavSetupProvider>(
      builder: (context, p, _) {
        final status = p.status;
        final analog = p.analog;
        final misc = p.misc;
        final gps = p.gps;
        final preset = p.appliedMixerPreset;
        final modelName = (preset == null || preset < 0)
            ? 'fallback'
            : InavMixerPresetModels.modelNameForPreset(preset);
        return InavWebPage(
          title: AppLocalizations.of(context)!.inavTabSetup,
          intro: AppLocalizations.of(context)!.inavSetupHint,
          actions: [
            InavWebOutlinedButton(
              label: AppText.tr('引导', 'Guide'),
              icon: Icons.lightbulb_outline,
              onPressed: () => _showSetupWizardDialog(context),
            ),
            const SizedBox(width: 8),
            InavWebOutlinedButton(
              label: AppLocalizations.of(context)!.inavRefresh,
              icon: Icons.refresh,
              onPressed:
                  (p.isLoading || p.isResetting) ? null : () => p.refreshOnce(),
            ),
            const SizedBox(width: 8),
            InavWebOutlinedButton(
              label: AppLocalizations.of(context)!.inavResetSettings,
              icon: Icons.restore,
              onPressed: (p.isLoading || p.isResetting)
                  ? null
                  : () => _resetSettings(),
            ),
            const SizedBox(width: 8),
            if (p.isLoading || p.isResetting)
              const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: InavWebColors.accent)),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (p.error != null) ...[
                InavWebWarning(text: p.error!),
                const SizedBox(height: 8),
              ],
              // 官方 `tabs/setup.js:71-73`：进页时若 `!FC.isMotorOutputEnabled()`
              // 就打一条红色日志（`logPwmOutputDisabled`）；`:318-320` 在混控预设为
              // `-1` 时打 `mixerNotConfigured`。桌面版没有日志窗，改成页首提示条。
              if (p.featuresKnown && !p.motorOutputEnabled) ...[
                InavWebWarning(
                    text: AppLocalizations.of(context)!.inavSetupPwmDisabled),
                const SizedBox(height: 8),
              ],
              if (preset != null && preset < 0) ...[
                InavWebWarning(
                    text: AppLocalizations.of(context)!
                        .inavSetupMixerNotConfigured),
                const SizedBox(height: 8),
              ],
              LayoutBuilder(
                builder: (context, c) {
                  final isNarrow = !InavLayout.fitsTwoColumn(context, c.maxWidth);
                  final left = FutureBuilder<WebView2CheckResult>(
                    future: _webView2,
                    builder: (context, snap) {
                      // 姿态 20Hz 更新只重建这一块（3D 视图），页面其余部分不参与
                      return ValueListenableBuilder<InavAttitude?>(
                        valueListenable: p.attitudeNotifier,
                        builder: (context, liveAttitude, _) {
                          return ValueListenableBuilder<String?>(
                            valueListenable:
                                widget.activity ?? _alwaysVisible,
                            builder: (context, activePage, __) =>
                                _AttitudeModelBlock(
                            active: widget.activity == null ||
                                activePage == 'setup',
                            attitude: liveAttitude,
                            yawFixDeg: _yawFixDeg,
                            modelName: modelName,
                            force2d: _force2d,
                            webViewEpoch: _webViewEpoch,
                            webView2: snap.data,
                            last3dError: _last3dError,
                            on3dError: (e) {
                              if (!mounted) return;
                              setState(() => _last3dError = e);
                            },
                            onRetry3d: () {
                              if (!mounted) return;
                              setState(() {
                                _last3dError = null;
                                _webViewEpoch++;
                              });
                            },
                            onSwitchTo2d: () {
                              if (!mounted) return;
                              setState(() => _force2d = true);
                            },
                            onUse3d: () {
                              if (!mounted) return;
                              setState(() {
                                _force2d = false;
                                _last3dError = null;
                                _webViewEpoch++;
                              });
                            },
                            onResetYaw: () {
                              if (liveAttitude == null) return;
                              setState(() => _yawFixDeg = -liveAttitude.yawDeg);
                            },
                          ),
                          );
                        },
                      );
                    },
                  );
                  final right = Column(
                    children: [
                      InavWebSection(
                        title: AppLocalizations.of(context)!.inavArmingChecks,
                        child: _ArmingChecks(armingFlags: status?.armingFlags),
                      ),
                      const SizedBox(height: 8),
                      InavWebSection(
                        title: AppLocalizations.of(context)!.inavInfo,
                        child: _InfoTable(analog: analog, misc: misc),
                      ),
                      const SizedBox(height: 8),
                      InavWebSection(
                        title:
                            AppLocalizations.of(context)!.inavSensorStatusGps,
                        child: _GpsBlock(
                            gps: gps, sensorsMask: status?.activeSensors),
                      ),
                      const SizedBox(height: 8),
                      InavWebSection(
                        title: AppLocalizations.of(context)!.inavInstruments,
                        child: ValueListenableBuilder<InavAttitude?>(
                          valueListenable: p.attitudeNotifier,
                          builder: (context, liveAttitude, _) =>
                              _Instruments(attitude: liveAttitude),
                        ),
                      ),
                    ],
                  );

                  if (isNarrow) {
                    return Column(
                      children: [
                        left,
                        const SizedBox(height: 8),
                        right,
                      ],
                    );
                  }

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: left),
                      const SizedBox(width: 12),
                      Expanded(flex: 2, child: right),
                    ],
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _resetSettings() async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.inavConfirmReset),
        content: Text(l10n.inavConfirmResetContent),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.inavCancel)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.inavResetAndReboot)),
        ],
      ),
    );
    if (ok != true) return;
    if (!mounted) return;

    final setup = context.read<InavSetupProvider>();
    setup.stopPolling();
    try {
      await setup.resetSettingsAndReboot();
    } finally {
      setup.startPolling();
    }
  }
}

class _AttitudeModelBlock extends StatelessWidget {
  final InavAttitude? attitude;
  final double yawFixDeg;
  final String modelName;
  final bool force2d;
  final bool active;
  final int webViewEpoch;
  final WebView2CheckResult? webView2;
  final String? last3dError;
  final ValueChanged<String> on3dError;
  final VoidCallback onRetry3d;
  final VoidCallback onSwitchTo2d;
  final VoidCallback onUse3d;
  final VoidCallback onResetYaw;

  const _AttitudeModelBlock({
    required this.attitude,
    required this.yawFixDeg,
    required this.modelName,
    required this.force2d,
    required this.active,
    required this.webViewEpoch,
    required this.webView2,
    required this.last3dError,
    required this.on3dError,
    required this.onRetry3d,
    required this.onSwitchTo2d,
    required this.onUse3d,
    required this.onResetYaw,
  });

  @override
  Widget build(BuildContext context) {
    final a = attitude;
    final roll = a?.rollDeg ?? 0.0;
    final pitch = a?.pitchDeg ?? 0.0;
    // 官方只有 3D 模型挂 `yaw_fix`（`tabs/setup.js:369` 的 modelWrapper 旋转），
    // 角落文字（`dd.heading`，`:161-163`）与仪表（`:52-58`、`:161`）都用固件原始朝向。
    final yawNorm = (((a?.yawDeg ?? 0.0) % 360) + 360) % 360;
    final wv = webView2;
    final webView2Installed = (wv == null) ? true : wv.installed;
    final canUse3d = a != null && !force2d && webView2Installed;

    return InavWebSection(
      title: AppLocalizations.of(context)!.inavAttitudeModel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF9F9F9),
                border: Border.all(color: InavWebColors.panelBorder),
              ),
              child: a == null
                  ? Center(
                      child: Text(
                        AppLocalizations.of(context)!.inavAttitudeNotLoaded,
                        style: TextStyle(
                            color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall),
                      ),
                    )
                  : (!webView2Installed
                      ? _WebView2Missing(
                          hint: wv.installHint,
                          onSwitchTo2d: onSwitchTo2d,
                        )
                      : Stack(
                          fit: StackFit.expand,
                          children: [
                            const Positioned.fill(
                                child: _SetupGridBackground()),
                            if (canUse3d)
                              Attitude3DView(
                                key: ValueKey('setup3d-$webViewEpoch'),
                                active: active,
                                modelName: modelName,
                                rollDeg: roll,
                                pitchDeg: pitch,
                                yawDeg: a.yawDeg,
                                yawFixDeg: yawFixDeg,
                                enableCameraControl: false,
                                onError: on3dError,
                              )
                            else
                              Center(
                                // 2D 回退固定 200(姿态仪)+~120(罗盘)=320px，在
                                // 真实手机内容宽 326px（含内边距后不足 310）会
                                // 溢出。用 Wrap 让放不下时罗盘换到下一行。
                                child: Wrap(
                                  alignment: WrapAlignment.center,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 12,
                                  runSpacing: 8,
                                  children: [
                                    AttitudeIndicatorWidget(
                                      pitch: pitch * math.pi / 180.0,
                                      roll: roll * math.pi / 180.0,
                                      yaw: yawNorm * math.pi / 180.0,
                                      size: 200,
                                    ),
                                    CompassWidget(
                                      heading: yawNorm,
                                      yaw: yawNorm * math.pi / 180.0,
                                    ),
                                  ],
                                ),
                              ),
                            Positioned(
                              left: 10,
                              top: 10,
                              child: _SetupCornerText(
                                headingDeg: yawNorm,
                                pitchDeg: pitch,
                                rollDeg: roll,
                              ),
                            ),
                            Positioned(
                              right: 10,
                              top: 10,
                              child: InavWebOutlinedButton(
                                label: AppLocalizations.of(context)!
                                    .inavSetupResetZaxis(
                                        yawFixDeg.toStringAsFixed(1)),
                                icon: Icons.explore,
                                onPressed: onResetYaw,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 8),
                              ),
                            ),
                            if (last3dError != null)
                              Positioned.fill(
                                child: _ThreeDErrorOverlay(
                                  error: last3dError!,
                                  onRetry: onRetry3d,
                                  onSwitchTo2d: onSwitchTo2d,
                                ),
                              ),
                            if (force2d && last3dError == null)
                              Positioned(
                                right: 10,
                                bottom: 10,
                                child: InavWebOutlinedButton(
                                  label: AppLocalizations.of(context)!
                                      .inavSwitchTo3d,
                                  icon: Icons.threed_rotation,
                                  onPressed: onUse3d,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 8),
                                ),
                              ),
                          ],
                        )),
            ),
          ),
        ],
      ),
    );
  }
}

class _SetupCornerText extends StatelessWidget {
  final double headingDeg;
  final double pitchDeg;
  final double rollDeg;

  const _SetupCornerText({
    required this.headingDeg,
    required this.pitchDeg,
    required this.rollDeg,
  });

  @override
  Widget build(BuildContext context) {
    return DefaultTextStyle(
      style: const TextStyle(
          color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall, height: 1.25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_setupText(context,
              zh: '${AppText.ui('航向:  ')}${headingDeg.toStringAsFixed(1)}${AppText.ui(' 度')}',
              en: 'Heading:  ${headingDeg.toStringAsFixed(1)} deg')),
          Text(_setupText(context,
              zh: '${AppText.ui('俯仰:  ')}${pitchDeg.toStringAsFixed(1)}${AppText.ui(' 度')}',
              en: 'Pitch:    ${pitchDeg.toStringAsFixed(1)} deg')),
          Text(_setupText(context,
              zh: '${AppText.ui('横滚:  ')}${rollDeg.toStringAsFixed(1)}${AppText.ui(' 度')}',
              en: 'Roll:     ${rollDeg.toStringAsFixed(1)} deg')),
        ],
      ),
    );
  }
}

class _SetupGridBackground extends StatelessWidget {
  const _SetupGridBackground();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _SetupGridPainter(),
    );
  }
}

class _SetupGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = const Color(0xFFF7F7F7);
    canvas.drawRect(Offset.zero & size, bg);

    final minor = Paint()
      ..color = const Color(0xFF000000).withValues(alpha: 0.04)
      ..strokeWidth = 1;
    final major = Paint()
      ..color = const Color(0xFF000000).withValues(alpha: 0.07)
      ..strokeWidth = 1;

    const minorStep = 20.0;
    const majorEvery = 5;
    for (double x = 0, i = 0; x <= size.width; x += minorStep, i++) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height),
          (i % majorEvery == 0) ? major : minor);
    }
    for (double y = 0, i = 0; y <= size.height; y += minorStep, i++) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y),
          (i % majorEvery == 0) ? major : minor);
    }
  }

  @override
  bool shouldRepaint(covariant _SetupGridPainter oldDelegate) => false;
}

class _InfoTable extends StatelessWidget {
  final InavAnalog? analog;
  final InavMisc? misc;
  const _InfoTable({required this.analog, required this.misc});

  @override
  Widget build(BuildContext context) {
    final a = analog;
    if (a == null) {
      return const Text('-',
          style: TextStyle(color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall));
    }

    final m = misc;
    final rssiPercent =
        (((a.rssi / 1023.0) * 100).clamp(0.0, 100.0)).toStringAsFixed(0);

    final capConfigured = (m?.batteryCapacity ?? 0) > 0;
    String remainingText() {
      if (!capConfigured || !a.batteryFullWhenPluggedIn) {
        return _setupText(context, zh: AppText.tr('不可用', 'Unavailable'), en: 'N/A');
      }
      final unit = m?.batteryCapacityUnit ?? InavBatteryCapacityUnit.mAh;
      if (unit == InavBatteryCapacityUnit.mAh) {
        return '${a.remainingCapacity} ${_setupText(context, zh: AppText.tr('毫安时', 'mAh'), en: 'mAh')}';
      }
      // Firmware provides remaining capacity in mWh, INAV UI shows Wh.
      return '${(a.remainingCapacity / 1000.0).toStringAsFixed(3)} ${_setupText(context, zh: AppText.tr('瓦时', 'Wh'), en: 'Wh')}';
    }

    // Wh drawn uses mWh from MSP2_INAV_ANALOG.
    final wh = (a.mWhDrawn / 1000.0).toStringAsFixed(3);

    final l10n = AppLocalizations.of(context)!;
    return InavWebTable(
      columns: [l10n.inavItem, l10n.inavValue],
      columnFlex: const [1.4, 1.6],
      rows: [
        [Text(l10n.inavCellCount), Text('${a.cellCount}')],
        [
          Text(l10n.inavBatteryVoltage),
          Text('${a.voltageV.toStringAsFixed(2)} ${_setupText(context, zh: '伏', en: 'V')}')
        ],
        [Text(l10n.inavBatteryPercent), Text('${a.batteryPercent} %')],
        [Text(l10n.inavBatteryRemaining), Text(remainingText())],
        [
          Text(l10n.inavBatteryFullWhenPlugged),
          Text('${a.batteryFullWhenPluggedIn}')
        ],
        [
          Text(l10n.inavUseCapacityThresholds),
          Text('${a.useCapacityThresholds}')
        ],
        [Text(l10n.inavCurrentA), Text('${a.currentA.toStringAsFixed(2)} ${_setupText(context, zh: '安', en: 'A')}')],
        [Text(l10n.inavPowerW), Text('${a.powerW.toStringAsFixed(2)} ${_setupText(context, zh: '瓦', en: 'W')}')],
        [Text(l10n.inavMahDrawn), Text('${a.mAhDrawn} ${_setupText(context, zh: '毫安时', en: 'mAh')}')],
        [Text(l10n.inavWhDrawn), Text('$wh ${_setupText(context, zh: '瓦时', en: 'Wh')}')],
        [Text(_setupText(context, zh: 'RSSI', en: 'RSSI')), Text('$rssiPercent %')],
      ],
    );
  }
}

class _Instruments extends StatelessWidget {
  final InavAttitude? attitude;

  const _Instruments({required this.attitude});

  @override
  Widget build(BuildContext context) {
    final a = attitude;
    if (a == null) {
      return const Text('-',
          style: TextStyle(color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall));
    }

    final yawNorm = ((a.yawDeg % 360) + 360) % 360;

    return Row(
      children: [
        SizedBox(
          width: 96,
          height: 96,
          child: AttitudeIndicatorWidget(
            pitch: a.pitchDeg * math.pi / 180.0,
            roll: a.rollDeg * math.pi / 180.0,
            yaw: yawNorm * math.pi / 180.0,
            size: 96,
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 96,
          height: 96,
          child: Center(
            child: Transform.scale(
              scale: 0.8,
              child: CompassWidget(
                  heading: yawNorm, yaw: yawNorm * math.pi / 180.0),
            ),
          ),
        ),
      ],
    );
  }
}

class _ArmingChecks extends StatelessWidget {
  final int? armingFlags; // u32
  const _ArmingChecks({required this.armingFlags});

  static const _bits = [8, 9, 10, 11, 12, 13, 26, 15];

  @override
  Widget build(BuildContext context) {
    final f = armingFlags;
    final l10n = AppLocalizations.of(context)!;
    if (f == null) {
      return const Text('-',
          style: TextStyle(color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall));
    }
    final labels = [
      l10n.inavBlockedUavNotLevel,
      l10n.inavBlockedSensorsCalibrating,
      l10n.inavBlockedSystemOverloaded,
      l10n.inavBlockedNavigationSafety,
      l10n.inavBlockedCompassNotCalibrated,
      l10n.inavBlockedAccelerometerNotCalibrated,
      l10n.inavBlockedInvalidSetting,
      l10n.inavBlockedHardwareFailure,
    ];
    return Column(
      children: [
        for (var i = 0; i < _bits.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                    child: Text(labels[i],
                        style: const TextStyle(
                            color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall))),
                _ArmingCheckIcon(isFail: ((f >> _bits[i]) & 1) != 0),
              ],
            ),
          ),
      ],
    );
  }
}

class _ArmingCheckIcon extends StatelessWidget {
  final bool isFail;
  const _ArmingCheckIcon({required this.isFail});

  @override
  Widget build(BuildContext context) {
    if (isFail) {
      return const Icon(Icons.cancel, size: 18, color: Color(0xFFC44A2F));
    }
    return const Icon(Icons.check_circle, size: 18, color: Color(0xFF2E7D32));
  }
}

class _GpsBlock extends StatelessWidget {
  final InavRawGps? gps;
  final int? sensorsMask;
  const _GpsBlock({required this.gps, required this.sensorsMask});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final hasGps = sensorsMask != null && ((sensorsMask! & (1 << 3)) != 0);
    if (!hasGps && gps == null) {
      return Text(l10n.inavGpsNotFound,
          style: const TextStyle(
              color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall));
    }
    final g = gps;
    if (g == null) {
      return Text(l10n.inavGpsNotRead,
          style: const TextStyle(
              color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall));
    }

    String fixLabel() {
      if (g.fixType >= 2) return l10n.inavGpsFix3d;
      if (g.fixType >= 1) return l10n.inavGpsFix2d;
      return l10n.inavGpsFixNone;
    }

    return InavWebTable(
      columns: [l10n.inavItem, l10n.inavValue],
      columnFlex: const [1.2, 1.8],
      rows: [
        [Text(l10n.inavGpsFixType), Text(fixLabel())],
        [Text(l10n.inavGpsSatCount), Text('${g.numSat}')],
        [Text(l10n.inavGpsLat), Text('${g.latDeg.toStringAsFixed(4)} ${_setupText(context, zh: '度', en: 'deg')}')],
        [Text(l10n.inavGpsLon), Text('${g.lonDeg.toStringAsFixed(4)} ${_setupText(context, zh: '度', en: 'deg')}')],
      ],
    );
  }
}

class _WebView2Missing extends StatelessWidget {
  final String? hint;
  final VoidCallback onSwitchTo2d;

  const _WebView2Missing({required this.hint, required this.onSwitchTo2d});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.inavWebView2Required,
            style: const TextStyle(
                color: InavWebColors.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            hint ??
                '${l10n.inavWebView2Hint}\nhttps://developer.microsoft.com/microsoft-edge/webview2/',
            style: const TextStyle(
                color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall, height: 1.35),
          ),
          const SizedBox(height: 6),
          InavWebOutlinedButton(
            label: l10n.inavSwitchTo2d,
            icon: Icons.layers_outlined,
            onPressed: onSwitchTo2d,
          ),
        ],
      ),
    );
  }
}

class _ThreeDErrorOverlay extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;
  final VoidCallback onSwitchTo2d;

  const _ThreeDErrorOverlay({
    required this.error,
    required this.onRetry,
    required this.onSwitchTo2d,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      color: Colors.white.withValues(alpha: 0.92),
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.inav3dLoadFailed,
              style:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Expanded(
            child: SingleChildScrollView(
              child: Text(
                error,
                style: const TextStyle(
                    color: InavWebColors.textSecondary,
                    fontSize: AgcType.bodySmall,
                    height: 1.25),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              InavWebPrimaryButton(
                  label: l10n.inavRetry,
                  icon: Icons.refresh,
                  onPressed: onRetry),
              InavWebOutlinedButton(
                  label: l10n.inavSwitchTo2d,
                  icon: Icons.layers_outlined,
                  onPressed: onSwitchTo2d),
            ],
          ),
        ],
      ),
    );
  }
}
