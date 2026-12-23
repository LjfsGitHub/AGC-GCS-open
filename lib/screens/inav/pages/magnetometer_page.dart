import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../config/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/inav/inav_mixer_preset_models.dart';
import '../../../providers/inav/magnetometer_provider.dart';
import '../../../providers/inav_capabilities_provider.dart';
import '../../../utils/app_text.dart';
import '../../../widgets/three_d/attitude_3d_view.dart';
import '../widgets/inav_rich_text.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

String _magText(BuildContext context, {required String zh, required String en}) {
  final isZh = Localizations.localeOf(context)
      .languageCode
      .toLowerCase()
      .startsWith('zh');
  return isZh ? zh : en;
}

/// 官方 `#element_to_show` 的 30 个选项（`tabs/magnetometer.html:113-145`）。
///
/// 0 号是 "XYZ (Magnetometer Axes)"，1..29 是具体型号 / 芯片；
/// 顺序与 `magnetometer.js:838-841` 的 `magModelNames` 一一对应
/// （`xyz, ak8963c, ak8963n, ak8975, …`），所以不能重排。
const List<String> inavMagElementOptions = [
  'XYZ',
  'AK8963C',
  'AK8963N',
  'AK8975',
  'AK8975C',
  'BN-880',
  'DIATONE Mamba M10 PRO',
  'FLYWOO GOKU M10 PRO V3',
  'FOXEER-M10Q-120',
  'FOXEER-M10Q-180',
  'FOXEER-M10Q-250',
  'GEPRC GEP-M10-DQ',
  'GY-271',
  'GY-273',
  'HGLRC-M100-5883',
  'HMC5833',
  'HOLYBRO Micro M9N IST8310',
  'HOLYBRO Micro M10 IST8310',
  'IST8308',
  'IST8310',
  'LIS3MDL',
  'MAG3110',
  'MATEK M8Q-5833',
  'MATEK M9N-5833',
  'MATEK M10Q-5833',
  'MLX90393',
  'MP9250',
  'QMC5833',
  'SPEEDYEBEE BZ-251',
  'WS-M181',
];

/// 官方 `magnetometer.js:838-841` 的 `magModelNames`，与
/// [inavMagElementOptions] 逐项对应，指向 `assets/inav/models/model_<name>.glb`。
const List<String> inavMagModelNames = [
  'xyz',
  'ak8963c',
  'ak8963n',
  'ak8975',
  'ak8975c',
  'bn_880',
  'diatone_mamba_m10_pro',
  'flywoo_goku_m10_pro_v3',
  'foxeer_m10q_120',
  'foxeer_m10q_180',
  'foxeer_m10q_250',
  'geprc_gep_m10_dq',
  'gy271',
  'gy273',
  'hglrc_m100',
  'qmc5883',
  'holybro_m9n_micro',
  'holybro_m9n_micro',
  'ist8308',
  'ist8310',
  'lis3mdl',
  'mag3110',
  'matek_m8q',
  'matek_m9n',
  'matek_m10q',
  'mlx90393',
  'mp9250',
  'qmc5883',
  'flywoo_goku_m10_pro_v3',
  'ws_m181',
];

/// 官方 `select.magalign` 的选项（`magnetometer.html:107` 的 `Default`
/// + `fc.js:698-709 getSensorAlignments` 的 8 项）。
const List<String> inavMagPresetOptions = [
  'Default',
  'CW 0°',
  'CW 90°',
  'CW 180°',
  'CW 270°',
  'CW 0° flip',
  'CW 90° flip',
  'CW 180° flip',
  'CW 270° flip',
];

class InavMagnetometerPage extends StatefulWidget {
  /// 页面可见性句柄（配置器传入）。3D 视图据此在切走后停止推送姿态，
  /// 缩小 WebView2 跨进程调用的在途窗口（原生崩溃的触发条件之一）。
  final ValueListenable<String?>? activity;

  const InavMagnetometerPage({super.key, this.activity});

  @override
  State<InavMagnetometerPage> createState() => _InavMagnetometerPageState();
}

/// 页面单独使用（无 activity 注入）时的常量，等价于「始终可见」。
final ValueNotifier<String?> _magAlwaysVisible =
    ValueNotifier<String?>('magnetometer');

class _InavMagnetometerPageState extends State<InavMagnetometerPage> {
  /// dispose 里不能再 `context.read`（widget 已停用），所以在这里存一份。
  InavMagnetometerProvider? _providerRef;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _providerRef ??= context.read<InavMagnetometerProvider>();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final p = _providerRef;
      if (p == null) return;
      // 已注入状态（测试 / 从别的页面带过来的缓存）就不再走一次真实链路，
      // 否则无串口环境下会白等两轮 1200ms 超时。
      if (p.alignment == null) await p.load();
      if (!mounted) return; // 页面已切走就别再起轮询（否则定时器永久泄漏）
      p.startPolling();
    });
  }

  @override
  void dispose() {
    _providerRef?.stopPolling();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // 只用于订阅能力变化（固件/串口能力刷新时重建本页），值本身不直接使用。
    context.watch<InavCapabilitiesProvider>();

    return Consumer<InavMagnetometerProvider>(
      builder: (context, p, _) {
        return InavWebPage(
          title: l10n.inavTabMagnetometer,
          bottomBar: InavWebSaveBar(
            enabled: p.alignment != null && !p.isSaving && !p.isLoading,
            busy: p.isSaving,
            onSave: () => p.saveBoardAndCommit(),
            label: l10n.inavSaveAndReboot,
          ),
          bottomBarInScroll: true,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _MagHelpNote(),
                if (p.error != null) ...[
                  const SizedBox(height: 6),
                  InavWebWarning(text: p.error!),
                ],
                const SizedBox(height: 6),
                if (p.isLoading && p.attitude == null && p.alignment == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Center(
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: InavWebColors.accent),
                    ),
                  )
                else
                  LayoutBuilder(
                    builder: (context, c) {
                      // 官方 `magnetometer.css:194-207`：右栏固定 600px，
                      // 左栏 `calc(100% - 655px)`。窄屏时上下堆叠。
                      final wide = InavLayout.fitsTwoColumn(context, c.maxWidth);
                      final left = _MagViewPane(
                          provider: p,
                          wide: wide,
                          activity: widget.activity);
                      final right = _MagConfigPane(provider: p);
                      if (!wide) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [left, const SizedBox(height: 10), right],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: left),
                          const SizedBox(width: 15),
                          SizedBox(width: 600, child: right),
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 官方 `div.note` + `magnetometerHelp`（中文文案见 `locale/zh_CN`）。
///
/// 原文含 `<br/>` 与 `<strong>`，用 [inavRichSpans] 还原。
class _MagHelpNote extends StatelessWidget {
  const _MagHelpNote();

  @override
  Widget build(BuildContext context) {
    const base = TextStyle(
        color: Color(0xFF303030), fontSize: 11, height: 1.4);
    const strong = TextStyle(fontWeight: FontWeight.w700);
    const underline = TextStyle(decoration: TextDecoration.underline);
    // 保留官方原文的 `<br/>` / `<strong>` / `<u>` 标签，交给 inavRichSpans 还原。
    final text = _magText(
      context,
      zh: '1. 调整罗盘的位置，直到在四轴上得到相同的位置。<br/>'
          '2. 调整磁力计、磁力计芯片或磁力计轴的朝向，使其与机上的实际朝向一致。<br/>'
          '<strong>注意：</strong> 磁力计朝向预设（align_mag）是相对飞控的。'
          '请先完成飞控对齐（align_board_pitch、align_board_roll、align_board_yaw）。<br/>'
          '如果不使用预设（改用 align_mag_roll、align_mag_pitch、align_mag_yaw 设置朝向），'
          '则磁力计朝向与飞控无关。',
      en: '1. Adjust Flight Controller orientation to match physical orientation on '
          'the aircraft <u>according to "direction" arrow on the Flight Controller</u>.<br/>'
          '2. Adjust magnetometer model, or magnetometer chip, or magnetometer axes '
          'orientation to match physical orientation on the aircraft.<br/>'
          '<strong>Note:</strong> Magnetometer orientation preset (align_mag) is '
          'relative to FC. Make sure to align FC first (align_board_pitch, '
          'align_board_roll, align_board_yaw).<br/>'
          'If preset is not used (orientation is set using align_mag_roll, '
          'align_mag_pitch and align_mag_yaw), then magnetometer orientation is '
          'independent.',
    );
    return InavWebNoteBox(
      child: Text.rich(TextSpan(
        children: inavRichSpans(text,
            base: base, strong: strong, underline: underline),
        style: base,
      )),
    );
  }
}

/// 左栏：官方 `#interactive_block`（`magnetometer.css:154-163`：
/// `#f9f9f9` 底、`1px #e4e4e4` 边、radius 5），画布内左上叠加读数。
class _MagViewPane extends StatelessWidget {
  final InavMagnetometerProvider provider;
  final bool wide;

  /// 页面可见性句柄（null = 页面单独使用，视为始终可见）。
  final ValueListenable<String?>? activity;

  const _MagViewPane({
    required this.provider,
    required this.wide,
    this.activity,
  });

  @override
  Widget build(BuildContext context) {
    final att = provider.attitude;
    final heading = ((att?.yawDeg ?? 0.0).round()) % 360;
    final pitch = att?.pitchDeg ?? 0.0;
    final roll = att?.rollDeg ?? 0.0;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF9F9F9),
        border: Border.all(color: const Color(0xFFE4E4E4)),
        borderRadius: BorderRadius.circular(5),
      ),
      padding: const EdgeInsets.all(6),
      child: SizedBox(
        height: wide
            ? InavLayout.of(context).chartHeight(420, min: 300)
            : InavLayout.of(context).chartHeight(280, min: 220),
        child: Stack(
          children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AgcRadius.xs),
                child: ValueListenableBuilder<String?>(
                  valueListenable: activity ?? _magAlwaysVisible,
                  builder: (context, activePage, _) => Attitude3DView(
                  active: activity == null || activePage == 'magnetometer',
                  // 官方 `magnetometer.js:721-737`：机型取自
                  // `FC.MIXER_CONFIG.appliedMixerPreset`，未配置（-1）时用
                  // `fallback` 并打一条日志。之前固定 twin_plane。
                  modelName: (provider.appliedMixerPreset == null ||
                          provider.appliedMixerPreset! < 0)
                      ? 'fallback'
                      : InavMixerPresetModels.modelNameForPreset(
                          provider.appliedMixerPreset!),
                  rollDeg: 0,
                  pitchDeg: 0,
                  yawDeg: 0,
                  yawFixDeg: 0,
                  // 罗盘页不是姿态仪表：官方 `magnetometer.js` 的 render3D 只按
                  // align_board_* / align_mag_* 旋转 FC 与磁力计模型，飞机
                  // （modelScene）的 rotation 从头到尾没被赋过值 —— 实时姿态
                  // 只喂给左侧 Heading/Pitch/Roll 文本。这里同样把机体锁正姿，
                  // 否则模型会跟着飞控晃，滑块调出来的装配角根本看不清。
                  boardRollDeg: provider.boardRollDeg.toDouble(),
                  boardPitchDeg: provider.boardPitchDeg.toDouble(),
                  boardYawDeg: provider.boardYawDeg.toDouble(),
                  magRollDeg: provider.magRollDeg.toDouble(),
                  magPitchDeg: provider.magPitchDeg.toDouble(),
                  magYawDeg: provider.magYawDeg.toDouble(),
                  magModelName: inavMagModelNames[
                      provider.elementToShow.clamp(0, inavMagModelNames.length - 1)],
                  onError: (_) {},
                  ),
                ),
              ),
            ),
            // 官方 `.attitude_info`：absolute / top 10 / left 10 / width 120，
            // dt 与 dd 各占 50%（`setup.css:19-41`）。
            Positioned(
              left: 10,
              top: 10,
              width: 130,
              child: DefaultTextStyle.merge(
                style: const TextStyle(color: Color(0xFF616161), fontSize: 11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _kv(context, 'Heading', '$heading°'),
                    const SizedBox(height: 2),
                    _kv(context, 'Pitch', '${pitch.toStringAsFixed(1)}°'),
                    const SizedBox(height: 2),
                    _kv(context, 'Roll', '${roll.toStringAsFixed(1)}°'),
                  ],
                ),
              ),
            ),
            // 官方 `.attitude_note2` (130,13) / `.attitude_note1` (130,29)。
            // 窄屏 Stack 只有 362 宽，固定 left:148 的中文长句会被
            // Clip.hardEdge 静默裁掉（widget 测试不抛异常，肉眼看才发现）。
            // 改成 left+right 限宽 + FittedBox.scaleDown：桌面原样，窄屏缩字不裁切。
            Positioned(
              left: 148,
              right: 8,
              top: 12,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  _magText(context,
                      zh: AppText.ui('（北: 0, 东: 90, 南: 180, 西: 270）'),
                      en: '(North: 0, East: 90, South: 180, West: 270)'),
                  style: const TextStyle(
                      color: Color(0xFF616161), fontSize: AgcType.micro),
                ),
              ),
            ),
            Positioned(
              left: 148,
              right: 8,
              top: 28,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  _magText(context,
                      zh: AppText.ui('（数值基于已保存设置）'),
                      en: '(Values according to saved settings)'),
                  style: const TextStyle(
                      color: Color(0xFF616161), fontSize: AgcType.micro),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kv(BuildContext context, String k, String v) {
    return Row(
      children: [
        SizedBox(
            width: 62,
            child: Text(k,
                style: const TextStyle(
                    color: Color(0xFF616161), fontSize: 11))),
        Text(v,
            style: const TextStyle(
                color: Color(0xFF616161),
                fontSize: 11,
                fontWeight: FontWeight.w600)),
      ],
    );
  }
}

/// 右栏：两个 `gui_box grey`（官方**没有** `gui_box_titlebar`）。
class _MagConfigPane extends StatelessWidget {
  final InavMagnetometerProvider provider;

  const _MagConfigPane({required this.provider});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InavWebGuiBox(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 官方 `#board-alignment-info.info-box`。
              InavWebInfoBox(
                child: Text(
                  _magText(
                    context,
                    zh: '1. 选择飞控对齐\n(align_board_roll, align_board_pitch, align_board_yaw)',
                    en: '1. Select Flight Controller alignment\n'
                        '(align_board_roll, align_board_pitch, align_board_yaw)',
                  ),
                ),
              ),
              _AxisTable(
                paramHeader: 'align_board_roll, align_board_pitch, align_board_yaw',
                roll: provider.boardRollDeg,
                pitch: provider.boardPitchDeg,
                yaw: provider.boardYawDeg,
                onRoll: provider.updateBoardRoll,
                onPitch: provider.updateBoardPitch,
                onYaw: provider.updateBoardYaw,
              ),
              _CliBox(text: provider.cliBoardString),
            ],
          ),
        ),
        InavWebGuiBox(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 官方 `#alignment-info.info-box`。
              InavWebInfoBox(
                child: Text(
                  _magText(
                    context,
                    zh: '2. 选择一个预设(align_mag)或创建一个自定义配置使用滑块\n'
                        '(align_mag_roll, align_mag_pitch, align_mag_yaw)',
                    en: '2. Select a preset (align_mag) or create a custom '
                        'configuration using the sliders\n'
                        '(align_mag_roll, align_mag_pitch, align_mag_yaw)',
                  ),
                ),
              ),
              const SizedBox(height: 2),
              // 两个下拉：官方 HTML 里 select 210px + label 紧随其后。
              _SelectRow(
                width: 210,
                label: _magText(
                  context,
                  zh: '朝向预设 (align_mag)，相对于 FC 方向',
                  en: 'Orientation preset (align_mag). Relative to FC orientation',
                ),
                child: _MagDropdown<int>(
                  value: provider.alignMagPreset.clamp(0, 8),
                  dimmed: !provider.magUsePreset,
                  items: [
                    for (var i = 0; i < inavMagPresetOptions.length; i++)
                      DropdownMenuItem(
                        value: i,
                        child: Text(inavMagPresetOptions[i],
                            style: const TextStyle(fontSize: 11)),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) provider.setAlignMagPreset(v);
                  },
                ),
              ),
              const SizedBox(height: 4),
              _SelectRow(
                width: 210,
                label: _magText(context,
                    zh: '显示元素：磁力计型号 / 芯片 / 轴',
                    en: 'Element to show: Magnetometer model or chip or axes'),
                child: _MagDropdown<int>(
                  value: provider.elementToShow.clamp(0, 29),
                  items: [
                    for (var i = 0; i < inavMagElementOptions.length; i++)
                      DropdownMenuItem(
                        value: i,
                        child: Text(
                          i == 0
                              ? _magText(context,
                                  zh: 'XYZ（磁力计轴）', en: 'XYZ (Magnetometer Axes)')
                              : inavMagElementOptions[i],
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) provider.setElementToShow(v);
                  },
                ),
              ),
              // 官方是「机型 + 飞控 + 磁力计元素」三层模型叠加
              //（`magnetometer.js:745` 逐个切 mag glb 的 visible）；
              // 本页现在三者都已接入，切换下拉会即时换磁力计模型。
              const SizedBox(height: 4),
              _AxisTable(
                paramHeader: 'align_mag_roll, align_mag_pitch, align_mag_yaw',
                roll: provider.magRollDeg,
                pitch: provider.magPitchDeg,
                yaw: provider.magYawDeg,
                onRoll:
                    provider.magAnglesSupported ? provider.updateMagRoll : null,
                onPitch: provider.magAnglesSupported
                    ? provider.updateMagPitch
                    : null,
                onYaw:
                    provider.magAnglesSupported ? provider.updateMagYaw : null,
              ),
              _CliBox(text: provider.cliMagString),
              // 官方 `#comment_sensor_mag_preset` / `#comment_sensor_mag_angles`
              // 二选一（`magnetometer.js:310-311`）。
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  provider.magUsePreset
                      ? _magText(context,
                          zh: '方向由以下方式设置：预设（align_mag）',
                          en: 'Orientation is set by: PRESET (align_mag)')
                      : _magText(context,
                          zh: '方向由以下方式设置：角度'
                              '（align_mag_roll、align_mag_pitch、align_mag_yaw）',
                          en: 'Orientation is set by: ANGLES '
                              '(align_mag_roll, align_mag_pitch, align_mag_yaw)'),
                  style: const TextStyle(
                      color: InavWebColors.textSecondary, fontSize: 11),
                ),
              ),
              if (!provider.magAnglesSupported)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    _magText(context,
                        zh: '该固件未提供 align_mag_* 设置，只能用预设。',
                        en: 'This firmware has no align_mag_* settings; presets only.'),
                    style: const TextStyle(
                        color: InavWebColors.textSecondary, fontSize: 11),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 官方 `.axis-table`（`magnetometer.css:118-124`）：整表居中、
/// 底边 1px `#ddd`，列宽 5% / 90% / 5%。
///
/// 不用 Flutter `Table`：Slider 内部有 `OverlayPortal`，在 `Table` 的
/// render object 结构里会触发 `child.owner == owner` 断言（框架限制）。
/// 这里用固定列宽的 `Row` 复刻同样的视觉。
class _AxisTable extends StatelessWidget {
  final String paramHeader;
  final int roll;
  final int pitch;
  final int yaw;
  final ValueChanged<int>? onRoll;
  final ValueChanged<int>? onPitch;
  final ValueChanged<int>? onYaw;

  const _AxisTable({
    required this.paramHeader,
    required this.roll,
    required this.pitch,
    required this.yaw,
    required this.onRoll,
    required this.onPitch,
    required this.onYaw,
  });

  static const double _axisColW = 56;
  static const double _valueColW = 68;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 表头
        Row(
          children: [
            SizedBox(
              width: _axisColW,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(2, 0, 2, 6),
                child: Text(_magText(context, zh: '轴', en: 'Axis'),
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w700)),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(2, 0, 2, 6),
                // 官方这里用 `font-weight: normal` 覆盖 `.table-title` 的粗体，
                // `#align_mag_xxx` 还额外有 `font-weight: normal`（css:186）。
                child: Text(paramHeader,
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w400)),
              ),
            ),
            SizedBox(
              width: _valueColW,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(2, 0, 2, 6),
                child: Text(_magText(context, zh: '数值 [角度]', en: 'Value [degree]'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
        _row(context, 'Roll', roll, onRoll),
        _row(context, 'Pitch', pitch, onPitch),
        _row(context, 'Yaw', yaw, onYaw),
        Container(height: 1, color: const Color(0xFFDDDDDD)),
      ],
    );
  }

  Widget _row(BuildContext context, String label, int value,
      ValueChanged<int>? onChanged) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFEEEEEE))),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 官方 `.tab-magnetometer .info { background-color:#e4e4e4 }`。
            Container(
              width: _axisColW,
              color: const Color(0xFFE4E4E4),
              alignment: Alignment.center,
              child: Text(label, style: const TextStyle(fontSize: 11)),
            ),
            Expanded(
              // 官方 `.slider { width: calc(100% - 40px); margin: 0 auto 50px }`，
              // 50px 留给 pips 刻度，这里压到 6px 以适配 Flutter Slider。
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Center(
                  child: _AxisSlider(value: value, onChanged: onChanged),
                ),
              ),
            ),
            SizedBox(
              width: _valueColW,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Center(
                  child: _AxisNumberField(value: value, onChanged: onChanged),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AxisSlider extends StatelessWidget {
  final int value;
  final ValueChanged<int>? onChanged;

  const _AxisSlider({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    // 官方 noUiSlider：range min -180 / max 360 / step 1
    // （`magnetometer.js:538-545`、`:672-679`）。
    final clamped = value.clamp(-180, 360).toDouble();
    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        trackHeight: 3,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
      ),
      child: Slider(
        value: clamped,
        min: -180,
        max: 360,
        divisions: 540,
        onChanged: onChanged == null ? null : (v) => onChanged!(v.round()),
      ),
    );
  }
}

/// 官方 `<input type="number" step="1" min="-180" max="360">`。
class _AxisNumberField extends StatefulWidget {
  final int value;
  final ValueChanged<int>? onChanged;

  const _AxisNumberField({required this.value, required this.onChanged});

  @override
  State<_AxisNumberField> createState() => _AxisNumberFieldState();
}

class _AxisNumberFieldState extends State<_AxisNumberField> {
  late final TextEditingController _c =
      TextEditingController(text: '${widget.value}');

  @override
  void didUpdateWidget(covariant _AxisNumberField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 只在「不是用户正在输入」时才覆盖，避免打字过程中光标乱跳。
    if (widget.value != oldWidget.value &&
        _c.text != '${widget.value}') {
      _c.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _c,
      enabled: widget.onChanged != null,
      textAlign: TextAlign.center,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'-?\d{0,4}')),
      ],
      style: const TextStyle(fontSize: 11),
      decoration: const InputDecoration(
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 2, vertical: 7),
        border: OutlineInputBorder(),
      ),
      onSubmitted: (s) {
        final n = int.tryParse(s);
        if (n != null) widget.onChanged!(n.clamp(-180, 360));
      },
      onEditingComplete: () {
        final n = int.tryParse(_c.text);
        if (n != null) widget.onChanged!(n.clamp(-180, 360));
      },
    );
  }
}

/// 官方 `.cli-box`（`magnetometer.css:209-216`）：flex 居中、斜体、
/// `CLI:` 加粗。
class _CliBox extends StatelessWidget {
  final String text;

  const _CliBox({required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          const Text('CLI:\u00A0',
              style: TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w700)),
          Flexible(
            child: Text(
              text.trim(),
              style: const TextStyle(
                fontSize: 11,
                fontStyle: FontStyle.italic,
                color: InavWebColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 官方 HTML 里 `select` 与 `label` 同行左对齐（`justify-content:left`）。
class _SelectRow extends StatelessWidget {
  final double width;
  final String label;
  final Widget child;

  const _SelectRow({
    required this.width,
    required this.label,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(width: width, child: child),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
                fontSize: 11, color: InavWebColors.textSecondary),
          ),
        ),
      ],
    );
  }
}

class _MagDropdown<T> extends StatelessWidget {
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  /// 官方 `disableSavePreset()` 会把预设下拉设成 `opacity:.5` +
  /// `text-decoration: line-through`（`magnetometer.js:349-355`），
  /// 表示「当前用的是自定义角度而不是这个预设」。
  final bool dimmed;

  const _MagDropdown({
    required this.value,
    required this.items,
    required this.onChanged,
    this.dimmed = false,
  });

  @override
  Widget build(BuildContext context) {
    final dd = DropdownButtonFormField<T>(
      isExpanded: true,
      initialValue: value,
      isDense: true,
      dropdownColor: AppTheme.dropdownMenuBackground(context),
      decoration: InputDecoration(
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(3),
          borderSide: const BorderSide(color: InavWebColors.panelBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(3),
          borderSide: const BorderSide(color: InavWebColors.panelBorder),
        ),
      ),
      items: items,
      onChanged: onChanged,
    );
    if (!dimmed) return dd;
    return Opacity(
      opacity: 0.5,
      child: Stack(
        alignment: Alignment.center,
        children: [
          dd,
          // 删除线用细横线模拟（Flutter 的 Dropdown 内部文字拿不到
          // TextStyle.decoration，直接叠加一条线更稳）。
          Positioned(
            left: 8,
            right: 24,
            child: Container(height: 1, color: const Color(0xFF555555)),
          ),
        ],
      ),
    );
  }
}
