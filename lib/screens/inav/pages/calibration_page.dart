import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/inav/inav_calibration_data.dart';
import '../../../providers/inav/calibration_provider.dart';
import '../widgets/inav_web_metrics.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../utils/app_text.dart';
import '../../../theme/agc_tokens.dart';

/// INAV 「校准」页，逐控件对齐官方镜像 `tabs/calibration.html`（179 行）。
///
/// 官方结构（`grep -c gui_box_titlebar` = 4，其中 1 个是嵌套子盒）：
///
/// | # | 官方区块（HTML 行） | 位置 | 内容 |
/// |---|---|---|---|
/// | 1 | `calibrationHead1` Accelerometer Calibration（8-71） | 左 75% | 说明（左侧 2/3）+ 校准按钮（右侧 1/3）+ 6 张步骤图 |
/// | 2 | `calibrationHead2` Accelerometer Values（49-69） | 同上，**嵌套**在区块 1 内 | 2 行表格：Acc Zero / Acc Gain，列为 标签 + X/Y/Z |
/// | 3 | `calibrationHead4` Compass Calibration（75-113） | 右 25% | 说明 + 校准罗盘按钮 + 6 行（Zero/Gain × X/Y/Z） |
/// | 4 | `calibrationHead5` Optic Flow Calibration（114-132） | 右 25% | 说明 + 校准光流按钮 + 1 行（Scale，可编辑） |
///
/// 底部只有一颗保存按钮（137-139）。区块标题语义见官方 `locale/zh_CN/messages.json`。
class InavCalibrationPage extends StatefulWidget {
  const InavCalibrationPage({super.key});

  @override
  State<InavCalibrationPage> createState() => _InavCalibrationPageState();
}

class _InavCalibrationPageState extends State<InavCalibrationPage> {
  /// 官方 `calibrationTab.model.step`（`calibration.js:20-51`）的等价物：
  /// 首次点「校准加速度计」只弹开始说明，不发送 MSP；之后再点才逐次调 MSP_ACC_CALIBRATION。
  bool _accStartArmed = false;

  static const _sensorMag = 1 << 2;
  // MSP 的 sensor status 位（fc_msp_box.c:538-541）：bit5 = OPFLOW，bit6 = PITOT。
  // 之前误判成 1<<6，结果「有光流没空速」的机器光流校准灰掉，反过来却能点。
  static const _sensorOpflow = 1 << 5;

  Future<void> _startMagWithModal(InavCalibrationProvider p) async {
    if (p.magCountdownSeconds != null) return;
    await p.startMagCalibration(seconds: 30);
    if (!mounted) return;
    if (p.magCountdownSeconds != null) {
      await _showCountdownModal((p) => p.magCountdownSeconds);
    }
  }

  Future<void> _startOpflowWithModal(InavCalibrationProvider p) async {
    if (p.opflowCountdownSeconds != null) return;
    await p.startOpflowCalibration(seconds: 30);
    if (!mounted) return;
    if (p.opflowCountdownSeconds != null) {
      await _showCountdownModal((p) => p.opflowCountdownSeconds);
    }
  }

  /// 官方 `#modal-compass-processing` / `#modal-opflow-processing`
  /// （`calibration.html:167-172` + `main.css:2327-2346`）：
  /// 只有一个 `modal__title--center`「处理中…」和下方 `modal-compass-countdown`
  /// 倒计时文本，**没有**第二行标题（原来我方自造了「罗盘校准 / 光流计校准」一行）。
  Future<void> _showCountdownModal(
    int? Function(InavCalibrationProvider p) selector,
  ) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return PopScope(
          canPop: false,
          child: AlertDialog(
            title: Text(AppLocalizations.of(context)!.inavProcessing,
                textAlign: TextAlign.center),
            content: Consumer<InavCalibrationProvider>(
              builder: (context, p, _) {
                final s = selector(p);
                if (s == null) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!context.mounted) return;
                    if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                    }
                  });
                  return const SizedBox(height: 8);
                }
                // `.modal__text`（`main.css:2341-2344`）：字号 1.3em、行高 1.5。
                return Text(
                  '$s',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 19, height: 1.5),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Future<void> _handleAccCalibratePressed(InavCalibrationProvider p) async {
    if (!_accStartArmed) {
      // 官方 calibration.js:139-153：先把 6 个步骤位在本地清 0（图变灰），再弹开始说明。
      p.beginAccCalibration();
      await _showAccStartModal();
      if (!mounted) return;
      setState(() => _accStartArmed = true);
      return;
    }

    await _runAccStepWithProcessingModal(p);
    if (!mounted) return;
    // 官方 calibration.js:121-133：6 个位全 1 时弹「校准完成」，不自动写 EEPROM。
    if (p.isAccFullyCalibrated) {
      await _showAccStopModal();
      if (!mounted) return;
      setState(() => _accStartArmed = false);
    }
  }

  Future<void> _showAccStartModal() {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          title: Text(AppLocalizations.of(context)!.inavCalibAccStartTitle),
          content: Text(
            AppLocalizations.of(context)!.inavCalibAccStartContent,
            style: const TextStyle(fontSize: 13, height: 1.35),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(AppText.tr('确定', 'OK')),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showAccStopModal() {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          title: Text(AppLocalizations.of(context)!.inavCalibAccDoneTitle),
          content: Text(
            AppLocalizations.of(context)!.inavCalibAccDoneContent,
            style: const TextStyle(fontSize: 13, height: 1.35),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(AppText.tr('确定', 'OK')),
            ),
          ],
        );
      },
    );
  }

  Future<void> _runAccStepWithProcessingModal(InavCalibrationProvider p) async {
    final nav = Navigator.of(context, rootNavigator: true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          title: Text(AppLocalizations.of(context)!.inavProcessing,
              textAlign: TextAlign.center),
          content: const SizedBox(height: 8),
        );
      },
    );
    try {
      await p.doAccStep();
    } finally {
      if (mounted) {
        nav.pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<InavCalibrationProvider>();
    final d = p.data;
    final sensors = p.activeSensors;
    // 官方 calibration.js:229-237：magnetometer / opflow 为 0 时把按钮与数值表降到 0.4 并禁点。
    final hasMag = sensors == null ? true : (sensors & _sensorMag) != 0;
    final hasOpflow = sensors == null ? true : (sensors & _sensorOpflow) != 0;

    return InavWebPage(
      title: AppLocalizations.of(context)!.inavTabCalibration,
      actions: [
        InavWebOutlinedButton(
          label: AppLocalizations.of(context)!.inavRefresh,
          icon: Icons.refresh,
          onPressed: p.isLoading ? null : () => p.load(),
        ),
        const SizedBox(width: 8),
        if (p.isLoading)
          const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: InavWebColors.accent)),
      ],
      bottomBar: _BottomSaveBar(
        isEnabled: !p.isLoading,
        isBusy: p.isLoading,
        onSave: () => p.save(reboot: true),
      ),
      bottomBarInScroll: true,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (p.error != null) ...[
              InavWebWarning(text: p.error!),
              const SizedBox(height: 8),
            ],
            LayoutBuilder(
              builder: (context, c) {
                // 官方是 75% / 25% 两栏（`.threefourth_left` + `.fourth`）。
                // 右栏只放两张窄表，阈值放到 960 才切栏，否则 980 附近右栏只剩 ~240 会挤。
                final isNarrow = !InavLayout.fitsTwoColumn(context, c.maxWidth, 960);
                final left = _AccelSection(
                  data: d,
                  stepMask: p.accPanelMask,
                  isCalibrated: p.isAccCalibrated,
                  isBusy: p.isAccStepBusy,
                  onCalibratePressed: p.isAccStepBusy
                      ? null
                      : () => _handleAccCalibratePressed(p),
                  onResetPressed:
                      p.isLoading ? null : () => p.resetAccCalibration(reboot: true),
                );
                final right = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _MagSection(
                      data: d,
                      enabled: hasMag,
                      onStart: (!hasMag || p.magCountdownSeconds != null)
                          ? null
                          : () => _startMagWithModal(p),
                    ),
                    const SizedBox(height: 8),
                    _OpflowSection(
                      data: d,
                      enabled: hasOpflow,
                      isLoading: p.isLoading,
                      onStart: (!hasOpflow || p.opflowCountdownSeconds != null)
                          ? null
                          : () => _startOpflowWithModal(p),
                      onScaleChanged: (v) => p.updateOpflowScale(v),
                    ),
                  ],
                );

                if (isNarrow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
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
                    const SizedBox(width: 10),
                    Expanded(flex: 1, child: right),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _BottomSaveBar extends StatelessWidget {
  final bool isEnabled;
  final bool isBusy;
  final VoidCallback onSave;

  const _BottomSaveBar({
    required this.isEnabled,
    required this.isBusy,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    return InavWebSaveBar(
      enabled: isEnabled,
      busy: isBusy,
      // 官方 `calibration.html:138` 用 `configurationButtonSave`
      // （「保存并重启」）—— 校准写的是 RAM，重启后由固件读回。
      label: AppLocalizations.of(context)!.inavSaveAndReboot,
      onSave: onSave,
    );
  }
}

/// 官方 `.note`（`src/css/main.css:1293-1301`：底色 #fff7cd、边框 #ffe55f、圆角 3、11px）。
class _InavNote extends StatelessWidget {
  final String text;
  const _InavNote({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 34),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7CD),
        border: Border.all(color: const Color(0xFFFFE55F)),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        text,
        style: const TextStyle(
            color: InavWebColors.textPrimary, fontSize: 11, height: 1.3),
      ),
    );
  }
}

/// 官方 `.cf_table` 的一行：标签在左，值在右（`td:last-child` 右对齐，`main.css:1743-1745`）。
/// 分隔线官方是 `1px dotted #ccc`，Flutter 无现成虚线边框，用同色实线（视觉一致、不引第三方）。
class _CalRow extends StatelessWidget {
  final String label;
  final Widget value;
  final bool divider;

  const _CalRow({required this.label, required this.value, this.divider = true});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: divider
          ? const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: Color(0xFFCCCCCC)),
              ),
            )
          : null,
      child: Row(
        children: [
          Expanded(
            flex: 13,
            child: Text(
              label,
              style: const TextStyle(
                  color: InavWebColors.textPrimary, fontSize: AgcType.bodySmall),
            ),
          ),
          Expanded(
            flex: 11,
            child: Align(alignment: Alignment.centerRight, child: value),
          ),
        ],
      ),
    );
  }
}

/// 官方 readonly `<input type=number>` 的只读呈现：宽 57、高 20、1px silver 边框、左对齐
/// （`src/css/tabs/calibration.css:160-171`）。
class _ReadonlyValue extends StatelessWidget {
  final String text;
  const _ReadonlyValue({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 57,
      height: 20,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.only(left: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFFAFAFA),
        border: Border.all(color: const Color(0xFFC0C0C0)),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.clip,
        style: const TextStyle(
            color: InavWebColors.textPrimary, fontSize: AgcType.bodySmall, height: 1.1),
      ),
    );
  }
}

class _AccelSection extends StatelessWidget {
  final InavCalibrationData? data;
  final int stepMask;
  final bool isCalibrated;
  final bool isBusy;
  final VoidCallback? onCalibratePressed;
  final VoidCallback? onResetPressed;

  const _AccelSection({
    required this.data,
    required this.stepMask,
    required this.isCalibrated,
    required this.isBusy,
    required this.onCalibratePressed,
    required this.onResetPressed,
  });

  @override
  Widget build(BuildContext context) {
    final d = data;
    final l = AppLocalizations.of(context)!;
    final isPhone = InavLayout.of(context).isPhone;

    final note = _InavNote(text: l.inavCalibAccNote);
    // 官方 `#calibrate-start-button`：未校准 = `.calibrate`（AccBtn），
    // 已校准 = `.resetCalibration`（AccResetBtn，灰底、hover 变 #e60000，见 calibration.css:150-158）。
    final button = isCalibrated
        ? _ResetLikeInavButton(onPressed: isBusy ? null : onResetPressed)
        : InavWebPrimaryButton(
            label: isBusy ? l.inavProcessing : l.inavCalibAccCalibrate,
            icon: isBusy ? null : Icons.play_arrow,
            onPressed: isBusy ? null : onCalibratePressed,
          );

    return InavWebSection(
      title: l.inavCalibAccTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 官方 `.calibHeader`：note 占 2/3，按钮占 1/3（calibration.html:13-24）。
          if (isPhone)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [note, const SizedBox(height: 8), button],
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: note),
                const SizedBox(width: 10),
                Expanded(
                  flex: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: button,
                  ),
                ),
              ],
            ),
          const SizedBox(height: 10),
          _InavStepsGrid(doneMask: stepMask),
          const SizedBox(height: 10),
          // 官方 `#accPosAll` 是**嵌套**在区块 1 里的第二个 gui_box（calibration.html:49-69）。
          InavWebSection(
            title: l.inavCalibAccValues,
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
            child: Column(
              children: [
                _AccAxisRow(
                  label: AppText.tr('加速度计零值', 'Acc Zero'),
                  x: d?.accZeroX,
                  y: d?.accZeroY,
                  z: d?.accZeroZ,
                ),
                _AccAxisRow(
                  label: AppText.tr('加速度计取值', 'Acc Gain'),
                  x: d?.accGainX,
                  y: d?.accGainY,
                  z: d?.accGainZ,
                  divider: false,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 官方 `.cf_table.acc`：第一列 34%、其余各 25%，每个值格内是「轴字母 + 57px 只读框」。
class _AccAxisRow extends StatelessWidget {
  final String label;
  final int? x;
  final int? y;
  final int? z;
  final bool divider;

  const _AccAxisRow({
    required this.label,
    required this.x,
    required this.y,
    required this.z,
    this.divider = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: divider
          ? const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFCCCCCC))),
            )
          : null,
      child: Row(
        children: [
          Expanded(
            flex: 34,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: InavWebColors.textPrimary, fontSize: AgcType.bodySmall),
            ),
          ),
          for (var i = 0; i < 3; i++)
            Expanded(
              flex: 22,
              child: _AxisValue(
                axis: const ['X', 'Y', 'Z'][i],
                value: [x, y, z][i],
              ),
            ),
        ],
      ),
    );
  }
}

class _AxisValue extends StatelessWidget {
  final String axis;
  final int? value;

  const _AxisValue({required this.axis, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(axis,
            style: const TextStyle(
                color: InavWebColors.textSecondary, fontSize: 11)),
        const SizedBox(width: 3),
        Flexible(
          child: _ReadonlyValue(text: value == null ? '-' : '$value'),
        ),
      ],
    );
  }
}

class _ResetLikeInavButton extends StatefulWidget {
  final VoidCallback? onPressed;
  const _ResetLikeInavButton({required this.onPressed});

  @override
  State<_ResetLikeInavButton> createState() => _ResetLikeInavButtonState();
}

class _ResetLikeInavButtonState extends State<_ResetLikeInavButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    // calibration.css:150-158：常态灰底 #808080 / 字 #d4d4d4，hover 变 #e60000 / 白字。
    final bg = !_hover ? const Color(0xFF808080) : const Color(0xFFE60000);
    final fg = !_hover ? const Color(0xFFD4D4D4) : Colors.white;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: Container(
          height: InavWebMetrics.controlHeight + 8,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: enabled ? bg : bg.withValues(alpha: 0.5),
            border: Border.all(color: InavWebColors.panelBorder),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.restart_alt, size: 15, color: fg),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  AppLocalizations.of(context)!.inavCalibAccReset,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: fg, fontSize: AgcType.bodySmall, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _StepState { pending, finished }

/// 官方 6 张步骤图（`calibration.html:25-48` + `calibration.css:5-129`）。
///
/// **只有 finished / 未完成两态**：官方 `updateCalibrationSteps()`
/// （`calibration.js:97-107`）对 `Pos n === 0` 是 `removeClass('finished').removeClass('active')`，
/// 对 `!== 0` 是 `addClass('finished').removeClass('active')` —— 运行时**从不**加 `active`，
/// 那个蓝色高亮只是 `calibration.html:28` 写死在 step2 上的初始类，第一次数据回来就被摘掉。
/// 我方 R12 自造的「当前步骤高亮」本轮删除，与官方一致。
class _InavStepsGrid extends StatelessWidget {
  final int doneMask;
  const _InavStepsGrid({required this.doneMask});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return LayoutBuilder(
      builder: (context, c) {
        // 官方固定 3 列；手机上三列会把图压到看不清，降为 2 列（触控与可读性优先）。
        final cols = (c.maxWidth >= 520) ? 3 : 2;
        // 官方 `.tile` 的 `margin-right:14` / `margin-bottom:15`（calibration.css:12-13）。
        const marginRight = 14.0;
        const marginBottom = 15.0;
        final w = (c.maxWidth - marginRight * (cols - 1)) / cols;
        return Wrap(
          spacing: marginRight,
          runSpacing: marginBottom,
          children: [
            for (var i = 0; i < 6; i++)
              SizedBox(
                width: w,
                child: _InavStepTile(
                  title: l!.inavStepNumber(i + 1),
                  stepIndex0: i,
                  state: ((doneMask >> i) & 1) != 0
                      ? _StepState.finished
                      : _StepState.pending,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _InavStepTile extends StatelessWidget {
  final String title;
  final int stepIndex0;
  final _StepState state;

  const _InavStepTile({
    required this.title,
    required this.stepIndex0,
    required this.state,
  });

  /// 官方固定 tile 高 180（`calibration.css:8`），手机也不缩 —— 缩了图和对勾会挤在一起。
  static const double _tileHeight = 180;

  /// `calibration.css:79-97` 只给 `.step1` / `.step2` 写了 `background-size:185px` +
  /// `background-position-y:10px`；step3~6 走 `.tile` 的默认 `140px` / `30px`（`:15-18`）。
  /// 这是官方既有事实，不要「统一成一样大」。
  static const double _imgWidthStep12 = 185;
  static const double _imgTopStep12 = 10;
  static const double _imgWidthDefault = 140;
  static const double _imgTopDefault = 30;

  String get _posIcon {
    final n = stepIndex0 + 1;
    final base = 'assets/inav/icons/calibration/pos$n';
    if (state == _StepState.pending) return '${base}_grey.svg';
    return '$base.svg';
  }

  @override
  Widget build(BuildContext context) {
    final isFinished = state == _StepState.finished;
    // `calibration.css:5-19`：底 #ddd、圆角 7、1px silver 边框、内阴影 `inset 0 0 10px #ccc`；
    // `:75-77` 完成态底 #FFF。
    final bg = isFinished ? Colors.white : const Color(0xFFDDDDDD);
    // `:60-62` 完成态标题灰 #808080；未完成是默认 silver `:32-41`。
    final titleBg =
        isFinished ? const Color(0xFF808080) : const Color(0xFFC0C0C0);
    final imgWidth = stepIndex0 < 2 ? _imgWidthStep12 : _imgWidthDefault;
    final imgTop = stepIndex0 < 2 ? _imgTopStep12 : _imgTopDefault;

    return Container(
      height: _tileHeight,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: const Color(0xFFC0C0C0)),
        boxShadow: const [
          BoxShadow(
              color: Color(0xFFCCCCCC),
              blurRadius: 10,
              spreadRadius: -4,
              blurStyle: BlurStyle.inner)
        ],
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          // 官方背景图宽度是写死的 px（185 / 140），窄 tile 上按可用宽收一点，避免裁边。
          final drawWidth = imgWidth > c.maxWidth - 12
              ? (c.maxWidth - 12).clamp(60.0, imgWidth)
              : imgWidth;
          return Stack(
            children: [
              Positioned(
                top: imgTop,
                left: 0,
                right: 0,
                child: Center(
                  child: SvgPicture.asset(
                    _posIcon,
                    width: drawWidth,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              // `.steptitle` 宽 `calc(100% - 10px)` + `padding:5px`（`calibration.css:32-41`）。
              Positioned(
                top: 0,
                left: 5,
                right: 5,
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: titleBg,
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(5)),
                  ),
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                  ),
                ),
              ),
              // `.finished .indicator`（`calibration.css:43-58`）：30×30 对勾、`margin-top:106`
              // `margin-right:20`。
              if (isFinished)
                Positioned(
                  top: 106,
                  right: 20,
                  child: SvgPicture.asset(
                    'assets/inav/icons/calibration/check.svg',
                    width: 30,
                    height: 30,
                    fit: BoxFit.contain,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// 官方 `calibrationHead4` 罗盘区块（calibration.html:75-113）。
class _MagSection extends StatelessWidget {
  final InavCalibrationData? data;
  final bool enabled;
  final VoidCallback? onStart;

  const _MagSection({
    required this.data,
    required this.enabled,
    required this.onStart,
  });

  @override
  Widget build(BuildContext context) {
    final d = data;
    final l = AppLocalizations.of(context)!;
    // 官方只对 `#mag_btn, #mag-calibrated-data` 做 0.4 + pointer-events:none（calibration.js:229-232），
    // 说明文字保持全亮，所以这里不整体包 Opacity。
    return InavWebSection(
      title: l.inavCalibMagTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l.inavCalibMagHint,
            style: const TextStyle(
                color: InavWebColors.textSecondary, fontSize: 11, height: 1.35),
          ),
          const SizedBox(height: 8),
          _Dimmed(
            dim: !enabled,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InavWebPrimaryButton(
                  label: l.inavCalibMagButton,
                  icon: Icons.explore,
                  onPressed: enabled ? onStart : null,
                ),
                const SizedBox(height: 6),
                // 6 行：Zero X/Y/Z、Gain X/Y/Z（官方 MagXText..MagGainZText）。
                _CalRow(label: 'Zero X', value: _ReadonlyValue(text: _v(d?.magZeroX))),
                _CalRow(label: 'Zero Y', value: _ReadonlyValue(text: _v(d?.magZeroY))),
                _CalRow(label: 'Zero Z', value: _ReadonlyValue(text: _v(d?.magZeroZ))),
                _CalRow(label: 'Gain X', value: _ReadonlyValue(text: _v(d?.magGainX))),
                _CalRow(label: 'Gain Y', value: _ReadonlyValue(text: _v(d?.magGainY))),
                _CalRow(
                  label: 'Gain Z',
                  value: _ReadonlyValue(text: _v(d?.magGainZ)),
                  divider: false,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _v(int? v) => v == null ? '-' : '$v';
}

/// 官方 `calibrationHead5` 光流区块（calibration.html:114-132）：
/// 只有一行可编辑的 `OpflowScale`（min 0 / max 10000）。
class _OpflowSection extends StatelessWidget {
  final InavCalibrationData? data;
  final bool enabled;
  final bool isLoading;
  final VoidCallback? onStart;
  final ValueChanged<double> onScaleChanged;

  const _OpflowSection({
    required this.data,
    required this.enabled,
    required this.isLoading,
    required this.onStart,
    required this.onScaleChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scale = data?.opflowScale ?? 0.0;
    return InavWebSection(
      title: l.inavCalibOpflowTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l.inavCalibOpflowHint,
            style: const TextStyle(
                color: InavWebColors.textSecondary, fontSize: 11, height: 1.35),
          ),
          const SizedBox(height: 8),
          _Dimmed(
            dim: !enabled,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InavWebPrimaryButton(
                  label: l.inavCalibOpflowButton,
                  icon: Icons.play_arrow,
                  onPressed: enabled ? onStart : null,
                ),
                const SizedBox(height: 6),
                _CalRow(
                  label: AppText.tr('缩放系数', 'Scale'),
                  divider: false,
                  value: SizedBox(
                    width: 68,
                    height: InavWebMetrics.controlHeight,
                    child: TextFormField(
                      key: ValueKey('opflowScale-$scale'),
                      initialValue: scale.toStringAsFixed(3),
                      enabled: enabled && !isLoading,
                      textAlign: TextAlign.left,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.\-]')),
                      ],
                      style: const TextStyle(fontSize: AgcType.bodySmall),
                      decoration: InavWebInputDecorations.compact(),
                      onChanged: (v) {
                        final parsed = double.tryParse(v);
                        if (parsed != null) onScaleChanged(parsed);
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 官方 `pointer-events:none` + `opacity:0.4` 的等价实现。
class _Dimmed extends StatelessWidget {
  final bool dim;
  final Widget child;
  const _Dimmed({required this.dim, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!dim) return child;
    return Opacity(
      opacity: 0.4,
      child: IgnorePointer(child: child),
    );
  }
}
