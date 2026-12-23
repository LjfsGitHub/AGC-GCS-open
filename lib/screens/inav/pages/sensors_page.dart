import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../providers/inav/sensors_provider.dart';
import '../../../providers/inav_capabilities_provider.dart';
import '../../../utils/app_text.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 原始传感器数据页 —— 逐控件对齐官方 `tabs/sensors.html`（524 行）。
///
/// 官方结构（`grep -c` 实测 0 个 `gui_box_titlebar`，全部是 `gui_box` 裸盒）：
///   1. `div.note`            使用提示（HTML:4-10）
///   2. `gui_box .info`       8 个复选框：gyro/accel/mag/baro/sonar/airspeed/
///                            temperature/debug（HTML:11-23），顺序即语义
///   3. `.wrapper.gyro`       标题 Gyroscope + 刷新/缩放/XYZ + 曲线（HTML:24-69）
///   4. `.wrapper.accel`      同上（HTML:70-114）
///   5. `.wrapper.mag`        同上（HTML:116-159）
///   6. `.wrapper.altitude`   气压高度：Alt/Baro 两条线（HTML:160-195）
///   7. `.wrapper.sonar`      单通道（HTML:196-228）
///   8. `.wrapper.airspeed`   单通道 IAS（HTML:229-261）
///   9. `.wrapper.temperature` 一个盒子内 8 张温度曲线（HTML:263-385）
///  10. `.wrapper.debug`      一个盒子内 8 张 Debug 曲线（HTML:387-523）
///
/// 每个 `plot_control` 在官方是 160×160 的灰底面板、`float:right`，
/// 曲线 SVG 在左（`width: calc(100% - 180px); height:140px`，sensors.css:102-109）。
/// 因此宽屏用「曲线左 + 160 控制面板右」，窄屏（手机 390）控制面板落到曲线下方，
/// 否则 160px 面板会把曲线压成负数宽度。
String _t(BuildContext context, String zh, String en) =>
    AppText.pick(context, zh: zh, en: en);

class InavSensorsPage extends StatefulWidget {
  const InavSensorsPage({super.key});

  @override
  State<InavSensorsPage> createState() => _InavSensorsPageState();
}

class _InavSensorsPageState extends State<InavSensorsPage> {
  InavSensorsProvider? _provider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final p = context.read<InavSensorsProvider>();
    if (identical(p, _provider)) return;
    _provider = p;
    // 首帧后拉一次状态（activeSensors 位决定哪些复选框可点），
    // 再回填上一会话的刷新率/缩放/勾选（官方 `store.get` 两处，sensors.js:269/365），
    // 最后开轮询（回填完的速率才是本轮要用的节拍）。
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await p.load();
      if (!mounted) return;
      await p.loadPrefs();
      if (!mounted) return;
      p.startPolling();
    });
  }

  @override
  void dispose() {
    // provider 由上层 `_pageCache` 持有，这里只负责停掉 20Hz 定时器。
    _provider?.stopPolling();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cap = context.watch<InavCapabilitiesProvider>().stateOf('sensors');

    return Consumer<InavSensorsProvider>(
      builder: (context, p, _) {
        return InavWebPage(
          title: _t(context, '原始传感器数据', 'Raw sensor data'),
          scroll: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _UsageNote(),
              const SizedBox(height: 8),
              if (p.error != null) ...[
                InavWebWarning(text: p.error!),
                const SizedBox(height: 8),
              ],
              _GraphSelector(provider: p),
              const SizedBox(height: 10),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _buildGroups(context, p),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 按官方 DOM 顺序输出启用的曲线盒（sensors.js:232-257 的 switch 顺序）。
  List<Widget> _buildGroups(BuildContext context, InavSensorsProvider p) {
    final out = <Widget>[];

    if (p.isEnabled(InavSensorGraph.gyro)) {
      out.add(_group([
        _SensorPanel(
          title: _t(context, '陀螺仪', 'Gyroscope'),
          traces: [p.gyroTrace],
          revision: p.revision,
          fixedMin: -p.gyroScale,
          fixedMax: p.gyroScale,
          valueLabels: const ['X', 'Y', 'Z'],
          values: p.gyro,
          rateMs: p.gyroRate,
          onRate: (v) => p.setRate(InavSensorGraph.gyro, v),
          scale: p.gyroScale,
          scaleOptions: kInavSensorGyroScaleOptions,
          onScale: (v) => p.setScale(InavSensorGraph.gyro, v),
        ),
      ]));
    }

    if (p.isEnabled(InavSensorGraph.accel)) {
      out.add(_group([
        _SensorPanel(
          title: _t(context, '加速度计', 'Accelerometer'),
          traces: [p.accelTrace],
          revision: p.revision,
          fixedMin: -p.accelScale,
          fixedMax: p.accelScale,
          valueLabels: const ['X', 'Y', 'Z'],
          values: p.accel,
          rateMs: p.accelRate,
          onRate: (v) => p.setRate(InavSensorGraph.accel, v),
          scale: p.accelScale,
          scaleOptions: kInavSensorAccelScaleOptions,
          onScale: (v) => p.setScale(InavSensorGraph.accel, v),
          scaleLabels: const {'0.5': '0.5', '1.0': '1', '2.0': '2'},
        ),
      ]));
    }

    if (p.isEnabled(InavSensorGraph.mag)) {
      out.add(_group([
        _SensorPanel(
          title: _t(context, '磁力计', 'Magnetometer'),
          traces: [p.magTrace],
          revision: p.revision,
          fixedMin: -p.magScale,
          fixedMax: p.magScale,
          valueLabels: const ['X', 'Y', 'Z'],
          values: p.mag,
          rateMs: p.magRate,
          onRate: (v) => p.setRate(InavSensorGraph.mag, v),
          scale: p.magScale,
          scaleOptions: kInavSensorMagScaleOptions,
          onScale: (v) => p.setScale(InavSensorGraph.mag, v),
          scaleLabels: const {'0.5': '0.5', '1.0': '1'},
        ),
      ]));
    }

    if (p.isEnabled(InavSensorGraph.baro)) {
      out.add(_group([
        _SensorPanel(
          title: _t(context, '气压计', 'Barometer'),
          traces: [p.altitudeTrace],
          revision: p.revision,
          valueLabels: const ['Alt', 'Baro'],
          values: [p.altitude, p.barometer],
          rateMs: p.baroRate,
          onRate: (v) => p.setRate(InavSensorGraph.baro, v),
        ),
      ]));
    }

    if (p.isEnabled(InavSensorGraph.sonar) && p.sonarAvailable) {
      out.add(_group([
        _SensorPanel(
          title: _t(context, '声呐', 'Sonar'),
          traces: [p.sonarTrace],
          revision: p.revision,
          valueLabels: const ['X'],
          values: [p.sonar],
          rateMs: p.sonarRate,
          onRate: (v) => p.setRate(InavSensorGraph.sonar, v),
        ),
      ]));
    }

    if (p.isEnabled(InavSensorGraph.airspeed) && p.airspeedAvailable) {
      out.add(_group([
        _SensorPanel(
          title: _t(context, '空速', 'Airspeed'),
          traces: [p.airspeedTrace],
          revision: p.revision,
          valueLabels: const ['IAS'],
          values: [p.airspeed],
          decimals: 0,
          rateMs: p.airspeedRate,
          onRate: (v) => p.setRate(InavSensorGraph.airspeed, v),
        ),
      ]));
    }

    if (p.isEnabled(InavSensorGraph.temperature) && p.temperatureAvailable) {
      out.add(_group([
        for (var i = 0; i < 8; i++)
          _SensorPanel(
            title: _t(context, '温度 $i', 'Temperature $i'),
            traces: [p.temperatureTraces[i]],
            revision: p.revision,
            valueLabels: const ['°C'],
            values: [p.temperatures[i]],
            decimals: 1,
          ),
      ]));
    }

    if (p.isEnabled(InavSensorGraph.debug)) {
      out.add(_group([
        for (var i = 0; i < 8; i++)
          _SensorPanel(
            title: 'Debug $i',
            traces: [p.debugTraces[i]],
            revision: p.revision,
            valueLabels: const ['X'],
            values: [p.debug[i]],
            decimals: 0,
            // 官方只有 Debug 0 带刷新率下拉（sensors.html:392-405）。
            rateMs: i == 0 ? p.debugRate : null,
            onRate: i == 0 ? (v) => p.setRate(InavSensorGraph.debug, v) : null,
          ),
      ]));
    }

    return out;
  }

  Widget _group(List<Widget> panels) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
      decoration: BoxDecoration(
        color: InavWebColors.panelBg,
        border: Border.all(color: InavWebColors.panelBorder),
        borderRadius: BorderRadius.circular(AgcRadius.xs),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: panels,
      ),
    );
  }
}

/// 官方 `div.note`（sensors.html:4-10）—— 资源占用提示。
class _UsageNote extends StatelessWidget {
  const _UsageNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: InavWebColors.infoBg,
        border: Border.all(color: InavWebColors.panelBorder),
      ),
      child: Text(
        _t(
          context,
          '请注意：使用过快的刷新周期并同时渲染多张图表会占用大量资源，'
              '在笔记本上会明显加快耗电。建议只渲染你关心的传感器，并选择合理的刷新周期。',
          'Keep in mind that using fast update periods and rendering multiple '
              'graphs at the same time is resource heavy and will burn your '
              'battery quicker if you use a laptop. We recommend to only render '
              'graphs for sensors you are interested in while using reasonable '
              'update periods.',
        ),
        style: const TextStyle(
          fontSize: 11,
          height: 1.35,
          color: InavWebColors.textSecondary,
        ),
      ),
    );
  }
}

/// 官方 `gui_box .info .checkboxes`（sensors.html:11-23）。
///
/// 缺失传感器的复选框disable 逻辑见 `tabs/sensors.js:212-226`。
/// 官方同一行右侧还有 `a.debug-trace`（打开 tabs/debug_trace.html 独立窗口），
/// 该独立窗口依赖 MSP_DEBUGMSG(253) 异步帧；我方 MspClient 目前没有非请求帧回调，
/// 先不挂死链接（矩阵第 29 行 `debug_trace` 记 P3），待该页实现时一并接入。
class _GraphSelector extends StatelessWidget {
  final InavSensorsProvider provider;

  const _GraphSelector({required this.provider});

  @override
  Widget build(BuildContext context) {
    final layout = InavLayout.of(context);
    final phone = layout.isPhone;
    final items = <Widget>[
      for (final g in InavSensorGraph.values)
        _CheckItem(
          label: _label(context, g),
          value: provider.isEnabled(g),
          enabled: provider.canToggle(g),
          compact: phone,
          onChanged: (v) => provider.setEnabled(g, v),
        ),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: InavWebColors.panelBg,
        border: Border.all(color: InavWebColors.panelBorder),
        borderRadius: BorderRadius.circular(AgcRadius.xs),
      ),
      child: Wrap(
        spacing: phone ? 4 : 10,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: items,
      ),
    );
  }

  String _label(BuildContext context, InavSensorGraph g) {
    switch (g) {
      case InavSensorGraph.gyro:
        return _t(context, '陀螺仪', 'Gyroscope');
      case InavSensorGraph.accel:
        return _t(context, '加速度计', 'Acceleration');
      case InavSensorGraph.mag:
        return _t(context, '磁力计', 'Magnetometer');
      case InavSensorGraph.baro:
        return _t(context, '高度', 'Altitude');
      case InavSensorGraph.sonar:
        return _t(context, '声呐', 'Sonar');
      case InavSensorGraph.airspeed:
        return _t(context, '空速', 'AirSpeed');
      case InavSensorGraph.temperature:
        return _t(context, '温度', 'Temperatures');
      case InavSensorGraph.debug:
        return _t(context, '调试', 'Debug');
    }
  }
}

/// 官方复选框：14px 方框 + 12px 文字；手机端整行 40dp 触控目标（A6）。
class _CheckItem extends StatelessWidget {
  final String label;
  final bool value;
  final bool enabled;
  final bool compact;
  final ValueChanged<bool> onChanged;

  const _CheckItem({
    required this.label,
    required this.value,
    required this.enabled,
    required this.compact,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final color =
        enabled ? InavWebColors.textPrimary : const Color(0xFFAAAAAA);
    return InkWell(
      onTap: enabled ? () => onChanged(!value) : null,
      child: SizedBox(
        height: compact ? 40 : 26,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Box(checked: value, enabled: enabled),
            const SizedBox(width: 5),
            Text(label, style: TextStyle(fontSize: AgcType.bodySmall, color: color)),
          ],
        ),
      ),
    );
  }
}

class _Box extends StatelessWidget {
  final bool checked;
  final bool enabled;

  const _Box({required this.checked, required this.enabled});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: checked && enabled
            ? InavWebColors.accent
            : InavWebColors.panelBg,
        border: Border.all(
          color: enabled ? InavWebColors.textSecondary : const Color(0xFFBBBBBB),
        ),
      ),
      child: checked
          ? const Icon(Icons.check, size: 11, color: Colors.white)
          : null,
    );
  }
}

/// 单条传感器曲线 + 官方 `plot_control` 控制面板。
class _SensorPanel extends StatelessWidget {
  final String title;
  final List<InavSensorTrace> traces;
  final int revision;
  final List<String> valueLabels;
  final List<double> values;
  final double? fixedMin;
  final double? fixedMax;

  /// 官方 X/Y/Z 值保留 2 位小数（sensors.js:479-501）；温度 1 位、空速/调试取整。
  final int decimals;

  final int? rateMs;
  final ValueChanged<int>? onRate;
  final double? scale;
  final List<double>? scaleOptions;
  final ValueChanged<double>? onScale;
  final Map<String, String>? scaleLabels;

  const _SensorPanel({
    required this.title,
    required this.traces,
    required this.revision,
    required this.valueLabels,
    required this.values,
    this.fixedMin,
    this.fixedMax,
    this.decimals = 2,
    this.rateMs,
    this.onRate,
    this.scale,
    this.scaleOptions,
    this.onScale,
    this.scaleLabels,
  });

  /// 官方 10 个刷新率下拉的候选值（`tabs/sensors.html:31-40` 等），
  /// 候选表放在 provider 侧以便存档校验复用（`loadPrefs`）。
  static const List<int> _rateOptions = kInavSensorRateOptions;

  @override
  Widget build(BuildContext context) {
    final layout = InavLayout.of(context);
    final phone = layout.isPhone;
    final chartHeight = phone ? 120.0 : 140.0;

    final chart = RepaintBoundary(
      child: SizedBox(
        height: chartHeight,
        width: double.infinity,
        child: CustomPaint(
          painter: _TracePainter(
            traces: traces,
            revision: revision,
            fixedMin: fixedMin,
            fixedMax: fixedMax,
          ),
        ),
      ),
    );

    final control = _PlotControl(
      title: title,
      rateMs: rateMs,
      rateOptions: _rateOptions,
      onRate: onRate,
      scale: scale,
      scaleOptions: scaleOptions,
      onScale: onScale,
      scaleLabels: scaleLabels,
      valueLabels: valueLabels,
      values: values,
      decimals: decimals,
    );

    return LayoutBuilder(
      builder: (context, c) {
        // 官方 plot_control 固定 160px 宽；窄于 520 时放不下，改为上下排。
        final wide = c.maxWidth >= 520;
        if (!wide) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                chart,
                const SizedBox(height: 8),
                control,
              ],
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: chart),
              const SizedBox(width: 10),
              SizedBox(width: 160, child: control),
            ],
          ),
        );
      },
    );
  }
}

/// 官方 `.plot_control`（sensors.css:20-63）：160 宽、灰底、右侧圆角。
class _PlotControl extends StatelessWidget {
  final String title;
  final int? rateMs;
  final List<int> rateOptions;
  final ValueChanged<int>? onRate;
  final double? scale;
  final List<double>? scaleOptions;
  final ValueChanged<double>? onScale;
  final Map<String, String>? scaleLabels;
  final List<String> valueLabels;
  final List<double> values;
  final int decimals;

  const _PlotControl({
    required this.title,
    required this.valueLabels,
    required this.values,
    required this.decimals,
    this.rateMs,
    required this.rateOptions,
    this.onRate,
    this.scale,
    this.scaleOptions,
    this.onScale,
    this.scaleLabels,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 4),
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: AgcType.bodySmall,
              fontWeight: FontWeight.w700,
              color: InavWebColors.textPrimary,
            ),
          ),
        ),
        if (rateMs != null && onRate != null)
          _CtrlRow(
            label: _t(context, '刷新', 'Refresh'),
            child: _MiniSelect<int>(
              value: rateMs!,
              items: rateOptions,
              labelOf: (v) => '$v ms',
              onChanged: onRate!,
            ),
          ),
        if (scale != null && scaleOptions != null && onScale != null)
          _CtrlRow(
            label: _t(context, '缩放', 'Scale'),
            child: _MiniSelect<double>(
              value: scale!,
              items: scaleOptions!,
              labelOf: (v) => scaleLabels?[v.toString()] ?? _trimDouble(v),
              onChanged: onScale!,
            ),
          ),
        for (var i = 0; i < valueLabels.length; i++)
          _CtrlRow(
            label: '${valueLabels[i]}:',
            child: _ValueBadge(
              color: _valueColor(i),
              text: _fmt(values.length > i ? values[i] : 0),
            ),
          ),
      ],
    );
  }

  /// 官方 `.x/.y/.z` 徽标配色（sensors.css:65-96）。
  Color _valueColor(int i) {
    switch (i) {
      case 1:
        return const Color(0xFFC0D800);
      case 2:
        return const Color(0xFFCB4B4B);
      default:
        return const Color(0xFF00A8F0);
    }
  }

  String _fmt(double v) {
    if (decimals <= 0) return v.round().toString();
    if (decimals == 1) {
      return v == v.roundToDouble()
          ? v.round().toString()
          : v.toStringAsFixed(1);
    }
    return v.toStringAsFixed(2);
  }

  String _trimDouble(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toString();
}

class _CtrlRow extends StatelessWidget {
  final String label;
  final Widget child;

  const _CtrlRow({required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: InavWebColors.textPrimary,
              ),
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _ValueBadge extends StatelessWidget {
  final Color color;
  final String text;

  const _ValueBadge({required this.color, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.centerRight,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 11,
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// 官方 `.plot_control select`：80px 宽、1px 银边、无浮动 label（sensors.css:59-63）。
class _MiniSelect<T> extends StatelessWidget {
  final T value;
  final List<T> items;
  final String Function(T) labelOf;
  final ValueChanged<T> onChanged;

  const _MiniSelect({
    required this.value,
    required this.items,
    required this.labelOf,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final safeValue = items.contains(value) ? value : items.first;
    return DropdownButtonFormField<T>(
      value: safeValue,
      isDense: true,
      isExpanded: true,
      style: const TextStyle(fontSize: 11, color: InavWebColors.textPrimary),
      decoration: InavWebInputDecorations.flat(),
      items: [
        for (final it in items)
          DropdownMenuItem<T>(
            value: it,
            child: Text(labelOf(it),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 11, color: InavWebColors.textPrimary)),
          ),
      ],
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    );
  }
}

/// 官方 d3 曲线：300 点窗口、5×5 网格、1px 银灰网格线、2px 折线。
/// 配色取 `sensors.css:139-149` 的 `nth-child`：X=#00A8F0 / Y=#C0D800 /
/// Z=#CB4B4B / 第 4 条=#4DA74D。
class _TracePainter extends CustomPainter {
  final List<InavSensorTrace> traces;
  final int revision;
  final double? fixedMin;
  final double? fixedMax;

  _TracePainter({
    required this.traces,
    required this.revision,
    this.fixedMin,
    this.fixedMax,
  });

  static const List<Color> _lineColors = [
    Color(0xFF00A8F0),
    Color(0xFFC0D800),
    Color(0xFFCB4B4B),
    Color(0xFF4DA74D),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    const left = 40.0;
    const top = 10.0;
    const right = 10.0;
    const bottom = 10.0;
    final w = size.width - left - right;
    final h = size.height - top - bottom;
    if (w <= 4 || h <= 4) return;

    final n = traces.isEmpty ? 0 : traces.first.length;

    // 纵向域：陀螺/加速度/磁力计用下拉里的固定 ±scale（sensors.js:423-425），
    // 其余用 min/max 自动缩放（sensors.js:123-130 的 d3.extent）。
    double yMin;
    double yMax;
    if (fixedMin != null && fixedMax != null) {
      yMin = fixedMin!;
      yMax = fixedMax!;
    } else if (traces.isEmpty) {
      yMin = -1;
      yMax = 1;
    } else {
      yMin = traces.map((t) => t.min).reduce((a, b) => a < b ? a : b);
      yMax = traces.map((t) => t.max).reduce((a, b) => a > b ? a : b);
    }
    if ((yMax - yMin).abs() < 1e-6) {
      yMin -= 1;
      yMax += 1;
    }

    final gridPaint = Paint()
      ..color = const Color(0xFFC0C0C0)
      ..strokeWidth = 1;
    final axisPaint = Paint()
      ..color = const Color(0xFFCCCCCC)
      ..strokeWidth = 1;

    const divisions = 5;
    for (var i = 0; i <= divisions; i++) {
      final y = top + h * i / divisions;
      canvas.drawLine(Offset(left, y), Offset(left + w, y), gridPaint);
      final x = left + w * i / divisions;
      canvas.drawLine(Offset(x, top), Offset(x, top + h), gridPaint);
    }
    canvas.drawLine(const Offset(left, top), Offset(left, top + h), axisPaint);
    canvas.drawLine(Offset(left, top + h), Offset(left + w, top + h), axisPaint);

    // 刻度文字：官方 sensors.css:133-137 text fill #828885 / 10px。
    for (var i = 0; i <= divisions; i++) {
      final value = yMax - (yMax - yMin) * i / divisions;
      _drawText(canvas, _fmtTick(value), Offset(2, top + h * i / divisions - 6));
    }
    final firstSample = n > InavSensorTrace.maxSamples
        ? n - InavSensorTrace.maxSamples
        : 0;
    final lastSample = n == 0 ? 0 : n - 1;
    for (var i = 0; i <= divisions; i++) {
      final sample =
          (firstSample + (lastSample - firstSample) * i / divisions).round();
      _drawText(canvas, '$sample',
          Offset(left + w * i / divisions - 8, top + h + 1));
    }

    if (n == 0) return;

    for (var s = 0; s < traces.length; s++) {
      final values = traces[s].series;
      final paint = Paint()
        ..color = _lineColors[s % _lineColors.length]
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round;
      for (var c = 0; c < values.length; c++) {
        final pts = values[c];
        if (pts.isEmpty) continue;
        final path = Path();
        for (var i = 0; i < pts.length; i++) {
          // 官方 x 域固定 [(sample-299), sample]：不足 300 点时曲线靠右生长。
          final t = ((i + (InavSensorTrace.maxSamples - pts.length)) /
                  (InavSensorTrace.maxSamples - 1))
              .clamp(0.0, 1.0);
          final dx = left + w * t;
          final dy = top + h * (1 - (pts[i] - yMin) / (yMax - yMin));
          if (i == 0) {
            path.moveTo(dx, dy);
          } else {
            path.lineTo(dx, dy);
          }
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  String _fmtTick(double v) {
    if (v.abs() >= 100) return v.toStringAsFixed(0);
    if (v.abs() >= 10) return v.toStringAsFixed(1);
    return v.toStringAsFixed(2);
  }

  void _drawText(Canvas canvas, String text, Offset offset) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(fontSize: 9, color: Color(0xFF828885)),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _TracePainter old) {
    return old.revision != revision ||
        old.fixedMin != fixedMin ||
        old.fixedMax != fixedMax ||
        old.traces.length != traces.length;
  }
}
