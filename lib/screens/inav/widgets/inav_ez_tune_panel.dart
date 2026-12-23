import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/inav/inav_pid_tuning_models.dart';
import '../../../utils/app_text.dart';
import 'inav_expo_chart.dart';
import 'inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

// 官方 EZ Tune 区块的结构还原。
//
// 依据（只读官方镜像）：
// - `tabs/pid_tuning.html:22-35`：`pid-sliders-axis`（底色 `#2a9d8f`）里先是一段
//   `ezTuneEnabledTips`（`padding:1em`），再是 `pid-switch-row`（label 150px + 复选框）。
// - `tabs/pid_tuning.html:37-196`：**`div.for-ez-tune` 里只有 4 张 `pid-sliders-axis`
//   轴色卡**（不是每个字段一张）：
//   `data-axis="roll"`（filter Hz）、`data-axis="pitch"`（轴比/响应/阻尼/稳定性/侵略性
//   五组「tips + 行」）、`data-axis="yaw"`（速率 + 曲线）、`data-axis="3"`（灵敏度）。
//   底色：`roll`→`#8ecae6`、`pitch`→`#00b4d8`、`yaw`→`#e9c46a`、`3`→`#f4a261`
//   （`src/css/tabs/pid_tuning.css:444-464`）。
// - `js/gui.js:371-409`（`sliderize`）：数字框右侧插入一条线性 `<input type=range>`，
//   `min/max` 取设置范围、`flex-grow:100`、左右各 `1em` 外边距。EZ Tune 的 9 个输入
//   都没有 `data-normal-max`，所以滑杆是**线性**映射（`scaledMin/Min=min`、
//   `scaledMax/Max=max`，不同于 `#pid-sliders` 的 0~1000 非线性轨）。
// - `js/pid_tuning.js:262-272`：各字段取值范围
//   filterHz 20~300、axisRatio 25~175、response/damping/stability/aggressiveness/
//   rate/expo 0~200、snappiness 0~100。
// - `src/css/tabs/ez_tune.css:1-40`：`.ez-tune-preview` 底色 `#8ecae6`、
//   `margin-left:1em`、`min-width:25%`、`padding:.5em`；标题 `h2` 1.3em `#303030`；
//   表 `width:100%`、表头底色 `#3EA5D4`、单元格 `#A8D6EC`、`padding:.5em`、居中。


/// 官方 `.pid-slider-row span` 宽度：150px（`src/css/tabs/pid_tuning.css:404-412`）。
const double inavEzLabelWidth = 150;
const double inavEzLabelWidthNarrow = 96;

/// `.pid-sliders-axis { padding: .5em; margin-bottom: 1em }`（`pid_tuning.css:435-438`）。
/// 官方根字号 12px（`src/css/main.css:13-16` 的 `body{font-size:12px}`），故 em→px 为 6 / 12。
const double inavEzCardPadding = 6;
const double inavEzCardGap = 12;

/// 每段 tips 的行内 `style="padding: 1em;"`（`pid_tuning.html:40/52/62/...`）→ 12px。
const double inavEzTipPadding = 12;

/// `.pid-slider-row span { margin-right: 2em }`（`pid_tuning.css:410-415`）→ 24px。
const double inavEzRowGap = 24;

/// `sliderize()` 给数字框设的 `min-width:75px`（`js/gui.js:398-402`）。
const double inavEzInputWidth = 75;
const double inavEzInputWidthNarrow = 58;

/// `#pid-sliders` 里 axis3 卡的底色 `#f4a261`（`pid_tuning.css:461-464`），
/// EZ Tune 的 snappiness 盒复用它。
const Color inavPidAxis3Color = Color(0xFFF4A261);

/// 把官方 i18n 文案里的 `<strong>…</strong>` 转成粗体片段（官方 tips 全靠它强调）。
List<TextSpan> inavStrongSpans(
  String text, {
  required TextStyle base,
  required TextStyle strong,
}) {
  final out = <TextSpan>[];
  final re = RegExp(r'<strong>(.*?)</strong>', dotAll: true);
  var i = 0;
  for (final m in re.allMatches(text)) {
    if (m.start > i) {
      out.add(TextSpan(text: text.substring(i, m.start), style: base));
    }
    out.add(TextSpan(text: m.group(1), style: strong));
    i = m.end;
  }
  if (i < text.length) out.add(TextSpan(text: text.substring(i), style: base));
  return out;
}

/// 官方每个参数盒顶部的那段 `padding:1em` 说明文字。
class InavEzTip extends StatelessWidget {
  final String text;
  const InavEzTip(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    const base = TextStyle(
        color: Color(0xFF303030), fontSize: AgcType.bodySmall, height: 1.4);
    const strong = TextStyle(
        color: Color(0xFF303030),
        fontSize: AgcType.bodySmall,
        height: 1.4,
        fontWeight: FontWeight.w700);
    return Padding(
      padding: const EdgeInsets.all(inavEzTipPadding),
      child: Text.rich(
        TextSpan(children: inavStrongSpans(text, base: base, strong: strong)),
      ),
    );
  }
}

/// 一张 `pid-sliders-axis` 轴色卡（官方 `padding:.5em; margin-bottom:1em`）。
///
/// `axis` 取官方 HTML 的 `data-axis` 值（`roll` / `pitch` / `yaw` / `3`），
/// 既做测试锚点 `ez_box_<axis>`，也让卡片与官方底色一一对应。
class InavEzBox extends StatelessWidget {
  final Color? background;
  final String axis;
  final List<Widget> children;

  const InavEzBox({
    super.key,
    this.background,
    required this.axis,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      key: ValueKey('ez_box_$axis'),
      margin: const EdgeInsets.only(bottom: inavEzCardGap),
      padding: const EdgeInsets.all(inavEzCardPadding),
      color: background ?? InavWebColors.panelBg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// `pid-slider-row`：label 150px + 白底数字框 + 线性滑杆（`sliderize()` 口径）。
class InavEzNumberRow extends StatefulWidget {
  final String fieldKey;
  final String label;
  final int value;
  final int min;
  final int max;
  final bool enabled;
  final ValueChanged<int> onChanged;

  const InavEzNumberRow({
    super.key,
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.enabled,
    required this.onChanged,
  });

  @override
  State<InavEzNumberRow> createState() => _InavEzNumberRowState();
}

class _InavEzNumberRowState extends State<InavEzNumberRow> {
  late final TextEditingController _ctrl =
      TextEditingController(text: '${widget.value}');

  @override
  void didUpdateWidget(covariant InavEzNumberRow old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value && _ctrl.text != '${widget.value}') {
      _ctrl.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _commit(String raw) {
    final n = int.tryParse(raw.trim());
    if (n == null) {
      _ctrl.text = '${widget.value}';
      return;
    }
    final v = n.clamp(widget.min, widget.max);
    if (_ctrl.text != '$v') _ctrl.text = '$v';
    if (v != widget.value) widget.onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final narrow = c.maxWidth < 520;
        final labelWidth =
            narrow ? inavEzLabelWidthNarrow : inavEzLabelWidth;
        final inputWidth = narrow ? inavEzInputWidthNarrow : inavEzInputWidth;
        // 官方 `.pid-slider-row span { margin-right:2em }` = 24px，数字框右侧同样留 24px
        // 再接 range（`pid_tuning.css:410-415` + `js/gui.js:390-395`）。
        // 520~640 区间（平板侧栏展开时）降为 12px，否则滑杆只剩几十像素没法拖。
        final gap = narrow ? 8.0 : (c.maxWidth >= 640 ? inavEzRowGap : 12.0);

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              SizedBox(
                width: labelWidth,
                child: Text(
                  widget.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  // `.pid-slider-row span`：继承 body 12px + `line-height:22px` + `.bold`。
                  style: const TextStyle(
                      color: Color(0xFF303030),
                      fontSize: AgcType.bodySmall,
                      height: 22 / 12,
                      fontWeight: FontWeight.w700),
                ),
              ),
              SizedBox(width: gap),
              SizedBox(
                width: inputWidth,
                child: TextField(
                  key: ValueKey(widget.fieldKey),
                  controller: _ctrl,
                  enabled: widget.enabled,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  style: const TextStyle(
                      fontSize: 13, color: InavWebColors.textPrimary),
                  decoration: const InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(3)),
                      borderSide: BorderSide(color: Color(0xFFCCCCCC)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(3)),
                      borderSide: BorderSide(color: Color(0xFFCCCCCC)),
                    ),
                  ),
                  onSubmitted: _commit,
                  onEditingComplete: () => _commit(_ctrl.text),
                ),
              ),
              SizedBox(width: gap),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    overlayShape:
                        const RoundSliderOverlayShape(overlayRadius: 12),
                    thumbShape:
                        const RoundSliderThumbShape(enabledThumbRadius: 7),
                  ),
                  child: Slider(
                    key: ValueKey('${widget.fieldKey}-slider'),
                    value: widget.value.clamp(widget.min, widget.max).toDouble(),
                    min: widget.min.toDouble(),
                    max: widget.max.toDouble(),
                    divisions: widget.max > widget.min
                        ? widget.max - widget.min
                        : null,
                    onChanged: widget.enabled
                        ? (d) => widget.onChanged(d.round())
                        : null,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 官方 `div.for-ez-tune` 的 **4 张轴色卡**（`pid_tuning.html:37-196`）。
///
/// 每张卡是一组「`padding:1em` 的 tips + `pid-slider-row`」，卡与卡的底色按
/// `data-axis` 取（`pid_tuning.css:444-464`）。注意 **pitch 卡里有 5 行**
/// （轴比/响应/阻尼/稳定性/侵略性），不是 5 张卡；rate 与 expo 同属 yaw 卡。
class InavEzTuneFields extends StatelessWidget {
  final InavEzTune ez;
  final bool enabled;
  final ValueChanged<InavEzTune> onChanged;

  const InavEzTuneFields({
    super.key,
    required this.ez,
    required this.enabled,
    required this.onChanged,
  });

  static String _zhFilterHz() => AppText.tr(
        '设置所有 INAV 陀螺仪与 D 项滤波的基础截止频率。数值越高滤波延迟越小、稳定性越好，但会有更多噪声通过滤波，电机变热、飞行器可能振荡甚至无法飞行。目标是在出现负面症状前把该值加到尽可能高。负面症状包括：电机发烫、有可听见的振荡、飞行器快速抖动、自行爬高。常见起点：<strong>3 寸桨</strong> 90、<strong>5 寸桨</strong> 110、<strong>7 寸桨</strong> 90、<strong>10 寸桨</strong> 75、<strong>12 寸桨</strong> 60。结合 Blackbox 与常识选择最适合你的值。',
        "This sets the base cutoff frequency for all INAV gyro and D-term filters. Higher values will result in lower filter delay and better stabilization, but more noise will go through the filters and motors will get hot, UAV might oscillate and be unflyable. Your goal is to increase this value as high as possible before any negative effects appear. Negative effects include: hot motors, audible oscillations, UAV rapidly shaking, UAV gaining altitude by itself. Usual starting points for 'Filter Hz' are: <strong>3-inch props</strong>: 90, <strong>5-inch props</strong>: 110, <strong>7-inch props</strong>: 90, <strong>10-inch props</strong>: 75, <strong>12-inch props</strong>: 60. Use Blackbox and common sense to find a value that is most suited for your UAV.",
      );

  @override
  Widget build(BuildContext context) {
    InavEzTune set(InavEzTune next) {
      onChanged(next);
      return next;
    }

    String t(String zh, String en) => AppText.pick(context, zh: zh, en: en);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ---------- roll 卡：Filter Hz ----------
        InavEzBox(
          axis: 'roll',
          background: InavWebColors.pidAxisRoll,
          children: [
            InavEzTip(_zhFilterHz()),
            InavEzNumberRow(
              fieldKey: 'ez_tune_filter_hz',
              label: t('滤波频率', 'Filter Hz'),
              value: ez.filterHz,
              min: 20,
              max: 300,
              enabled: enabled,
              onChanged: (v) => set(ez.copyWith(filterHz: v)),
            ),
          ],
        ),
        // ---------- pitch 卡：轴比 / 响应 / 阻尼 / 稳定性 / 侵略性（五组 tips+行） ----------
        InavEzBox(
          axis: 'pitch',
          background: InavWebColors.pidAxisPitch,
          children: [
            InavEzTip(t(
              '描述飞行器重量/转动惯量的分布。机架越长（前后方向质量越多）需要的轴比越大。完美 X 型为 100，多数现代机架在 110~130 之间，默认 110 是个不错的起点。',
              'Describes the weight/moment of inertia distribution of your UAV. The longer the frame (more mass on the front-back axis) more Axis Ratio is required. Perfect X frame is ratio 100. Most modern frames should fit somewhere between 110 and 130. Default 110 is a good starting point.',
            )),
            InavEzNumberRow(
              fieldKey: 'ez_tune_axis_ratio',
              label: t('轴比', 'Axis ratio'),
              value: ez.axisRatio,
              min: 25,
              max: 175,
              enabled: enabled,
              onChanged: (v) => set(ez.copyWith(axisRatio: v)),
            ),
            InavEzTip(t(
              '此设置定义了飞行器对摇杆动作与陀螺仪信号的反应速度。数值越高反应越快，但也会带来更多超调与振荡。飞行器迟钝或缓慢摆动时增大响应；电机发烫、有明显振荡、超调或过于神经质时降低响应。多数大电机现代四轴在响应低于 80 时最好飞。应与阻尼一起调。相当于 P 项。',
              'This setting defines how fast the UAV will react to stick movements and gyro signal. Higher values will result in faster reaction, but also in more overshoots and oscillations. If UAV feels sluggish or has a slow wobble, increase the Response. If it has hot motors, audibly oscillates, overshoots or feels too nervous, decrease the Response. Most modern quads with beefy motors will fly best with Response below 80. Should be tuned together with Damping. It is a P-term equivalent.',
            )),
            InavEzNumberRow(
              fieldKey: 'ez_tune_response',
              label: t('响应', 'Response'),
              value: ez.response,
              min: 0,
              max: 200,
              enabled: enabled,
              onChanged: (v) => set(ez.copyWith(response: v)),
            ),
            InavEzTip(t(
              '描述了抵抗旋转速度变化的力量强度。它抑制 roll/pitch 角加速度，带来更平滑稳定的飞行。调参目标是找出在出现负面症状（电机发烫、可听振荡、超调）之前能加多大，多数现代四轴可接受到 150~180。相当于 D 项。',
              "Describes the strength of a force that opposes any rotation speed change. It dampens roll and pitch acceleration and causes smoother and more stable flight. Your task during tuning is to find out how much you can increase it before any negative symptoms appear: hot motors, audible oscillations, overshoot. Most modern quads should accept 'Damping' up to 150-180. It is a D-term equivalent.",
            )),
            InavEzNumberRow(
              fieldKey: 'ez_tune_damping',
              label: t('阻尼', 'Damping'),
              value: ez.damping,
              min: 0,
              max: 200,
              enabled: enabled,
              onChanged: (v) => set(ez.copyWith(damping: v)),
            ),
            InavEzTip(t(
              '定义了长期稳定强度。多数现代四轴可容忍稳定度到 120~130，通常无需调整。若垂直下降时被气流冲击严重（propwash），降低稳定度可能有帮助。相当于 I 项。',
              "Defines long-term stabilization strength. Most modern quads should tolerate 'Stability' even up to 120-130. Usually does not have to be tuned at all. If UAV suffers from heavy propwash during vertical descent, lowering 'Stability' might help. It is a I-term equivalent.",
            )),
            InavEzNumberRow(
              fieldKey: 'ez_tune_stability',
              label: t('稳定性', 'Stability'),
              value: ez.stability,
              min: 0,
              max: 200,
              enabled: enabled,
              onChanged: (v) => set(ez.copyWith(stability: v)),
            ),
            InavEzTip(t(
              '定义了飞行器对快速摇杆动作的反应速度。侵略性越高，快速机动越跟手。它不影响稳定性，只影响手感。相当于 FF 项。',
              "Defines how fast your UAV will react to fast stick movements. Higher 'Aggressiveness' results in snappier fast maneuvers. It does not affect stabilization, only stick feeling. It is a FF-term equivalent.",
            )),
            InavEzNumberRow(
              fieldKey: 'ez_tune_aggressiveness',
              label: t('侵略性', 'Aggressiveness'),
              value: ez.aggressiveness,
              min: 0,
              max: 200,
              enabled: enabled,
              onChanged: (v) => set(ez.copyWith(aggressiveness: v)),
            ),
          ],
        ),
        // ---------- yaw 卡：Rate + Expo（官方同一个卡片两行） ----------
        InavEzBox(
          axis: 'yaw',
          background: InavWebColors.pidAxisYaw,
          children: [
            InavEzTip(t(
              '定义飞行器绕 roll、pitch、yaw 轴旋转的快慢。速率越高旋转越快。0 相当于 300dps，100 相当于 600dps，200 相当于 900dps。',
              "Defines how fast your UAV will rotate around roll, pitch and yaw axis. Higher 'Rate' results in faster rotation. Value of 0 is the equivalent of 300dps, 100 is the equivalent of 600dps, 200 is the equivalent of 900dps.",
            )),
            InavEzNumberRow(
              fieldKey: 'ez_tune_rate',
              label: t('速率', 'Rate'),
              value: ez.rate,
              min: 0,
              max: 200,
              enabled: enabled,
              onChanged: (v) => set(ez.copyWith(rate: v)),
            ),
            InavEzTip(t(
              '定义遥控输入的指数。数值越低杆位中心越灵敏；数值越高中心越不灵敏、杆尾反应越迅速。0 相当于 0 expo，100 相当于 0.7 expo，200 相当于 1.0 expo。',
              'Defines expo of the RC input. Lower values result in more sensitive stick in the center. Higher values result in less sensitive center and more rapid response at the end of the stick. Value of 0 is the equivalent of 0 expo, 100 is the equivalent of 0.7 expo, 200 is the equivalent of 1.0 expo.',
            )),
            InavEzNumberRow(
              fieldKey: 'ez_tune_expo',
              label: 'Expo',
              value: ez.expo,
              min: 0,
              max: 200,
              enabled: enabled,
              onChanged: (v) => set(ez.copyWith(expo: v)),
            ),
          ],
        ),
        // ---------- axis3 卡：Snappiness ----------
        InavEzBox(
          axis: '3',
          background: inavPidAxis3Color,
          children: [
            InavEzTip(t(
              '帮助获得干脆的摇杆手感。每次快速打杆时，较高的灵敏度会加快飞行器响应，起杆与回杆都生效。尝试不同数值找到最适合你的。',
              'Helps to have a snappy stick feeling. Whenever you do a fast stick movement, high Snappiness will accelerate the drone response. Both when you start and stop the maneuver. Try different values to find the one that suits you best.',
            )),
            InavEzNumberRow(
              fieldKey: 'ez_tune_snappiness',
              label: t('灵敏度', 'Snappiness'),
              value: ez.snappiness,
              min: 0,
              max: 100,
              enabled: enabled,
              onChanged: (v) => set(ez.copyWith(snappiness: v)),
            ),
          ],
        ),
      ],
    );
  }
}

/// 官方 `.ez-tune-preview`：浅蓝面板 + 两张预览表 + 250×200 expo 曲线。
///
/// 数值口径与官方 `js/pid_tuning.js:198-232` 完全一致：
/// roll = `RP_DEFAULT[i] * factor / 100`；pitch 再乘 axisRatio/100；
/// yaw 走 `getYawPidScale()`（`1 + (factor-100)/100*0.5`）；
/// rate 走 `scaleRange(rate, 0, 200, 30, 90)`（×10 得到 dps）；
/// expo 走 `scaleRange(expo, 0, 200, 40, 100)`。
class InavEzTunePreview extends StatelessWidget {
  final InavEzTune ez;
  const InavEzTunePreview({super.key, required this.ez});

  /// `js/pid_tuning.js:24-25` 的两组基准值。
  static const _pidRpDefault = <int>[40, 75, 23, 100];
  static const _pidYawDefault = <int>[45, 80, 0, 100];

  static const _thBg = Color(0xFF3EA5D4);
  static const _tdBg = Color(0xFFA8D6EC);

  double _yawScale(int input) => 1.0 + ((input - 100) * 0.01) * 0.5;

  double _scaleRange(num x, num srcMin, num srcMax, num destMin, num destMax) {
    return (destMax - destMin) * (x - srcMin) / (srcMax - srcMin) + destMin;
  }

  @override
  Widget build(BuildContext context) {
    final axisRatio = ez.axisRatio / 100.0;

    int rp(int base, int factor) => (base * factor / 100).floor();
    int yaw(int base, int factor) => (base * _yawScale(factor)).floor();

    final roll = <int>[
      rp(_pidRpDefault[0], ez.response),
      rp(_pidRpDefault[1], ez.stability),
      rp(_pidRpDefault[2], ez.damping),
      rp(_pidRpDefault[3], ez.aggressiveness),
    ];
    final pitch = <int>[
      (axisRatio * rp(_pidRpDefault[0], ez.response)).floor(),
      (axisRatio * rp(_pidRpDefault[1], ez.stability)).floor(),
      (axisRatio * rp(_pidRpDefault[2], ez.damping)).floor(),
      (axisRatio * rp(_pidRpDefault[3], ez.aggressiveness)).floor(),
    ];
    final yawAxis = <int>[
      yaw(_pidYawDefault[0], ez.response),
      yaw(_pidYawDefault[1], ez.stability),
      yaw(_pidYawDefault[2], ez.damping),
      yaw(_pidYawDefault[3], ez.aggressiveness),
    ];

    final rateBase = _scaleRange(ez.rate, 0, 200, 30, 90).floor();
    final expoPct = _scaleRange(ez.expo, 0, 200, 40, 100).floor();

    String t(String zh, String en) => AppText.pick(context, zh: zh, en: en);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(8),
      color: InavWebColors.pidAxisRoll,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _h2(t('PID 预览', 'PID preview')),
          _table(
            headers: const ['', 'P', 'I', 'D', 'FF'],
            rows: [
              [t('Roll', 'Roll'), ...roll.map((e) => '$e')],
              [t('Pitch', 'Pitch'), ...pitch.map((e) => '$e')],
              [t('Yaw', 'Yaw'), ...yawAxis.map((e) => '$e')],
            ],
            firstColumnHeader: true,
          ),
          _h2(t('速率预览', 'Rate preview')),
          _table(
            headers: [
              t('轴', 'Axis'),
              t('速率', 'Rate'),
              'Expo',
            ],
            rows: [
              [t('Roll', 'Roll'), '${rateBase * 10} dps', '$expoPct%'],
              [t('Pitch', 'Pitch'), '${rateBase * 10} dps', '$expoPct%'],
              [t('Yaw', 'Yaw'), '${(rateBase - 10) * 10} dps', '$expoPct%'],
            ],
            firstColumnHeader: true,
          ),
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Center(
              // 官方 `#ez_tune_expo_curve` canvas 就是 250×200（`pid_tuning.html:188-190`），
              // 只画一条 `#a00000` 曲线（`pid_tuning.js:107-108`）。
              child: InavExpoChart(
                width: inavEzExpoChartWidth,
                height: inavEzExpoChartHeight,
                curves: [
                  InavExpoCurve(
                      value: expoPct / 100.0, color: inavExpoRollPitchColor),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // `ez_tune.css:9-14`：`h2 { font-size:1.3em; margin-top:.5em; margin-bottom:1em }`，
  // 1.3em×12px=15.6px、.5em=6px、1em=12px。
  Widget _h2(String text) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 12),
        child: Text(text,
            style: const TextStyle(
                color: Color(0xFF303030),
                fontSize: 15.6,
                fontWeight: FontWeight.w700)),
      );

  Widget _table({
    required List<String> headers,
    required List<List<String>> rows,
    bool firstColumnHeader = false,
  }) {
    const cellPad = EdgeInsets.all(6);
    Widget cell(String s, {required bool header, bool center = true}) {
      return Container(
        color: header ? _thBg : _tdBg,
        padding: cellPad,
        alignment: center ? Alignment.center : Alignment.centerLeft,
        child: Text(
          s,
          textAlign: center ? TextAlign.center : TextAlign.left,
          style: TextStyle(
            color: const Color(0xFF202020),
            fontSize: AgcType.bodySmall,
            fontWeight: header ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
      );
    }

    return Table(
      // 官方 `border-collapse: separate`（`ez_tune.css:19`）且未设 `border-spacing`，
      // 走 HTML 默认 2px —— 单元格之间的缝露出面板底色 `#8ecae6`，不是白线。
      border: TableBorder.all(color: InavWebColors.pidAxisRoll, width: 2),
      children: [
        TableRow(
          children: [
            for (var i = 0; i < headers.length; i++)
              cell(headers[i], header: true),
          ],
        ),
        for (final r in rows)
          TableRow(
            children: [
              for (var i = 0; i < r.length; i++)
                cell(r[i],
                    header: firstColumnHeader && i == 0,
                    center: !(firstColumnHeader && i == 0)),
            ],
          ),
      ],
    );
  }
}
