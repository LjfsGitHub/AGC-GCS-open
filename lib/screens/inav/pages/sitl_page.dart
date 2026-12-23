import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_libserialport/flutter_libserialport.dart';
import 'package:provider/provider.dart';

import '../../../models/inav/inav_sitl_models.dart';
import '../../../providers/inav/sitl_provider.dart';
import '../../../services/inav/inav_page_activity.dart';
import '../../../utils/app_text.dart';
import '../widgets/inav_web_metrics.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 在独立 isolate 中枚举串口：Windows 上 libserialport 同步扫描会卡 UI
/// （与 `connection_service.dart` 里同一处理方式）。
List<String> _enumerateSerialPorts() => SerialPort.availablePorts;

/// SITL 页（对应官方 `tabs/sitl.html`，153 行）。
///
/// 版面：左栏 3 块（SITL Profiles / SITL Options / Log），
/// 右栏 2 块（Channel Mapping / Serial receiver），底部 Stop + Start 工具栏。
/// 区块数与官方 `grep -c gui_box_titlebar` = 5 一致。
///
/// 进程托管能力见 [InavSitlProvider] 的说明：我方只生成命令行，不拉起 SITL 引擎。
class InavSitlPage extends StatefulWidget {
  const InavSitlPage({super.key, this.activity, this.enumeratePorts});

  /// 页面可见性句柄（`InavPageActivity`）。页面在 `IndexedStack` 里常驻，
  /// 串口列表的轮询只在「串口下拉真的可能被看到」时才跑。
  final InavPageActivity? activity;

  /// 串口枚举函数，仅测试注入用；生产走 [_enumerateSerialPorts] 的 isolate。
  @visibleForTesting
  final Future<List<String>> Function()? enumeratePorts;

  /// 串口列表轮询间隔。官方是 250ms（`js/sitl.js:67` 的 `setTimeout(…, 250)`），
  /// 桌面端插拔是低频动作，按 `docs/inav_deferred.md` D-40 的结论放宽到 2s。
  static const Duration portPollInterval = Duration(seconds: 2);

  @override
  State<InavSitlPage> createState() => _InavSitlPageState();
}

class _InavSitlPageState extends State<InavSitlPage> {
  final _nameCtrl = TextEditingController();
  final _ipCtrl = TextEditingController();
  final _portCtrl = TextEditingController();
  final _serialPortCtrl = TextEditingController();
  final _baudCtrl = TextEditingController();

  /// 已枚举到的串口（官方 `#sitlSerialPort` 的选项来源）。
  List<String> _ports = const <String>[];
  bool _portsLoading = false;
  Timer? _portTimer;

  /// 没有可见性句柄（单页宿主 / 测试）时按「总是可见」处理。
  bool get _visible => widget.activity == null || widget.activity!.isActive('sitl');

  @override
  void initState() {
    super.initState();
    _loadPorts();
    // 官方 `SitlSerialPortUtils.pollSerialPorts()`（`js/sitl.js:57-72`）是
    // **无限递归 setTimeout**：每 250ms 枚举一次，数组变了才重填 `<select>`
    // （`:60-63` 的 `arraysEqual` 判定），`tabs/sitl.js:141-148` 在进页时启动它。
    // 我方按 D-40 放宽到 2s，并且只在页面可见时枚举（页面在 IndexedStack 里常驻，
    // 不可见还每 2s 起一个 isolate 扫串口纯属浪费）。
    //
    // 没有可见性句柄时不建定时器：无法判断是否在屏，退回「进页枚举一次」，
    // 否则 widget 测试里会留下永不停歇的 periodic timer。
    if (widget.activity != null) {
      widget.activity!.addListener(_onActivityChanged);
      _portTimer = Timer.periodic(InavSitlPage.portPollInterval, (_) {
        if (_visible) _loadPorts();
      });
    }
  }

  /// 重新可见时立刻刷一拍 —— 官方每次进 tab 都会 `resetPortsList()` + 重新轮询
  /// （`tabs/sitl.js:141-148`），不必等下一个 2s 周期。
  void _onActivityChanged() {
    if (_visible) _loadPorts();
  }

  /// 枚举串口并重填下拉。与官方一致：**数组没变就不重建**（`js/sitl.js:60-63`
  /// 的 `arraysEqual`），避免每 2s 把整个页面 `setState` 一次。
  Future<void> _loadPorts() async {
    if (_portsLoading) return;
    _portsLoading = true;
    try {
      final ports = await (widget.enumeratePorts ??
          () => Isolate.run(_enumerateSerialPorts))();
      if (!mounted) return;
      if (!listEquals(ports, _ports)) {
        setState(() => _ports = ports);
      }
    } catch (_) {
      // 测试 / 无串口库环境：退回手填输入框。
      if (!mounted) return;
      if (_ports.isNotEmpty) {
        setState(() => _ports = const <String>[]);
      }
    } finally {
      _portsLoading = false;
    }
  }

  @override
  void dispose() {
    _portTimer?.cancel();
    widget.activity?.removeListener(_onActivityChanged);
    _nameCtrl.dispose();
    _ipCtrl.dispose();
    _portCtrl.dispose();
    _serialPortCtrl.dispose();
    _baudCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<InavSitlProvider>();
    final profile = p.current;
    _syncTexts(p);

    return InavWebPage(
      title: AppText.tr('SITL 模拟', 'SITL'),
      intro: AppText.tr(
        'SITL 让 INAV 完全跑在电脑上，不需要飞控即可模拟完整飞行。'
            '本页配置启动参数并生成启动命令；SITL 引擎需在终端中单独启动。',
        'SITL (Software In The Loop) runs INAV entirely in software on your PC '
            'without a flight controller. This page configures the launch '
            'parameters and generates the command line; the SITL engine itself '
            'must be started in a terminal.',
      ),
      bottomBar: _toolbar(p),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 760;
          final left = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _profilesSection(p),
              const SizedBox(height: InavWebMetrics.sectionGap),
              _optionsSection(p, profile),
              const SizedBox(height: InavWebMetrics.sectionGap),
              _logSection(p),
            ],
          );
          final right = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _channelMapSection(p, profile),
              const SizedBox(height: InavWebMetrics.sectionGap),
              _serialSection(p, profile),
            ],
          );
          if (!wide) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                left,
                const SizedBox(height: InavWebMetrics.sectionGap),
                right,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 5, child: left),
              const SizedBox(width: 12),
              Expanded(flex: 4, child: right),
            ],
          );
        },
      ),
    );
  }

  /// 把 provider 的值灌进文本框。只在值变化时写，避免打断输入。
  void _syncTexts(InavSitlProvider prov) {
    final p = prov.current;
    if (_ipCtrl.text != p.ip) _ipCtrl.text = p.ip;
    if (_portCtrl.text != '${p.port}') _portCtrl.text = '${p.port}';
    if (_serialPortCtrl.text != p.serialPort) _serialPortCtrl.text = p.serialPort;
    // 波特率框显示的是「实际会下发的值」：预设模式下是预设值，
    // 手动模式下是档案里手填的值（官方 `sitl.js:319-342` 的回填逻辑）。
    final baud = prov.effectiveSerialSettings.baudRate;
    if (_baudCtrl.text != '$baud') _baudCtrl.text = '$baud';
  }

  // ---------------- 左栏 1：SITL Profiles ----------------
  Widget _profilesSection(InavSitlProvider p) {
    return InavWebSection(
      title: AppText.tr('SITL 档案', 'SITL Profiles'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              value: p.selectedIndex,
              isExpanded: true,
              isDense: true,
              style: _style,
              items: [
                for (var i = 0; i < p.profiles.length; i++)
                  DropdownMenuItem(value: i, child: Text(p.profiles[i].name)),
              ],
              onChanged: (v) {
                if (v != null) p.selectProfile(v);
              },
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _smallBtn(AppText.tr('新建', 'New'), () => _newProfileDialog(p)),
              const SizedBox(width: 6),
              _smallBtn(AppText.tr('保存', 'Save'), () {
                final ok = p.saveCurrent();
                _toast(ok ? AppText.tr('已保存', 'Saved') : (p.error ?? ''));
              }),
              const SizedBox(width: 6),
              _smallBtn(AppText.tr('删除', 'Delete'), () {
                final ok = p.deleteCurrent();
                _toast(ok ? AppText.tr('已删除', 'Deleted') : (p.error ?? ''));
              }),
            ],
          ),
          if (p.current.isStdProfile) ...[
            const SizedBox(height: 6),
            Text(
              AppText.tr('内置档案只读，改完请「新建」另存',
                  'Built-in profiles are read-only; use New to save changes'),
              style: const TextStyle(
                  fontSize: 11, color: InavWebColors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }

  // ---------------- 左栏 2：SITL Options ----------------
  Widget _optionsSection(InavSitlProvider p, InavSitlProfile profile) {
    final sim = p.currentSimulator;
    // 官方 `updateSim()`（`tabs/sitl.js:434-437`）：未勾「启用模拟器」时，
    // 模拟器 / IP / 端口 / 使用 IMU 四个控件全部禁用，端口还额外受
    // `isPortFixed` 约束（RealFlight 18083 只能看不能改）。
    final on = profile.simEnabled;
    return InavWebSection(
      title: AppText.tr('SITL 选项', 'SITL Options'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _check(AppText.tr('启用模拟器', 'Enable simulator'), profile.simEnabled,
              (v) => p.update(profile.copyWith(simEnabled: v))),
          const SizedBox(height: 6),
          _label(AppText.tr('模拟器', 'Simulator')),
          _gated(
            enabled: on,
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: sim.name,
                isExpanded: true,
                isDense: true,
                style: _style,
                items: [
                  for (final s in inavSitlSimulators)
                    DropdownMenuItem(value: s.name, child: Text(s.name)),
                ],
                onChanged: on
                    ? (v) {
                        if (v != null) p.setSimulator(v);
                      }
                    : null,
              ),
            ),
          ),
          const SizedBox(height: 8),
          _label(AppText.tr('模拟器 IP', 'Simulator IP')),
          _textField(_ipCtrl, (v) => p.update(profile.copyWith(ip: v)),
              enabled: on),
          const SizedBox(height: 8),
          _label(AppText.tr('模拟器端口', 'Simulator Port')),
          _textField(
            _portCtrl,
            (v) {
              final n = int.tryParse(v);
              if (n != null && n >= 1 && n <= 64500) {
                p.update(profile.copyWith(port: n));
              }
            },
            numeric: true,
            enabled: on && !sim.isPortFixed,
          ),
          if (sim.isPortFixed)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                AppText.tr('${sim.name} 端口固定为 ${sim.port}',
                    '${sim.name} uses a fixed port ${sim.port}'),
                style: const TextStyle(
                    fontSize: 11, color: InavWebColors.textSecondary),
              ),
            ),
          const SizedBox(height: 6),
          _check(AppText.tr('使用 IMU', 'Use IMU'), profile.useImu,
              (v) => p.update(profile.copyWith(useImu: v)), enabled: on),
        ],
      ),
    );
  }

  // ---------------- 左栏 3：Log ----------------
  Widget _logSection(InavSitlProvider p) {
    return InavWebSection(
      title: AppText.tr('日志', 'Log'),
      trailing: InkWell(
        onTap: p.clearLog,
        child: const SizedBox(
          width: 22,
          height: 22,
          child: Icon(Icons.delete_outline,
              size: 15, color: InavWebColors.textSecondary),
        ),
      ),
      // 官方是 `rows="25"` 的 textarea（`tabs/sitl.html:66`），原来 160px 只够 10 行。
      child: Container(
        height: 220,
        width: double.infinity,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: InavWebColors.infoBg,
          border: Border.all(color: InavWebColors.panelBorder),
        ),
        child: p.log.isEmpty
            ? Text(
                AppText.tr('（暂无日志）', '(no log yet)'),
                style: const TextStyle(
                    fontSize: 11, color: InavWebColors.textSecondary),
              )
            : SingleChildScrollView(
                reverse: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final line in p.log)
                      Text(
                        line,
                        style: const TextStyle(
                            fontSize: 11,
                            height: 1.4,
                            fontFamily: 'monospace',
                            color: InavWebColors.textSecondary),
                      ),
                  ],
                ),
              ),
      ),
    );
  }

  // ---------------- 右栏 1：Channel Mapping ----------------
  Widget _channelMapSection(InavSitlProvider p, InavSitlProfile profile) {
    final sim = p.currentSimulator;
    return InavWebSection(
      title: AppText.tr('通道映射', 'Channel Mapping'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 24,
            color: InavWebColors.panelHeaderBg,
            child: Row(
              children: [
                Expanded(
                  child: Text(AppText.tr('模拟器输入', 'Simulator Input'),
                      style: _thStyle),
                ),
                Expanded(
                  child: Text(AppText.tr('INAV 输出', 'INAV Output'),
                      style: _thStyle),
                ),
              ],
            ),
          ),
          for (var i = 0; i < sim.inputChannels; i++)
            SizedBox(
              height: 28,
              child: Row(
                children: [
                  Expanded(child: Text(_inputLabel(sim, i), style: _style)),
                  Expanded(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<int>(
                        value: inavSitlChannelAt(profile.channelMap, i),
                        isExpanded: true,
                        isDense: true,
                        style: _style,
                        items: _channelItems,
                        onChanged: (v) {
                          if (v != null) p.setChannel(i, v);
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

  /// 官方 `getInavChannels()`（`tabs/sitl.js:514-530`）生成的 29 个选项：
  /// 0=None、1..12=Motor 1..12、13..28=Servo 1..16。
  static final List<DropdownMenuItem<int>> _channelItems = [
    for (var v = 0; v <= inavSitlMaxInavChannel; v++)
      DropdownMenuItem<int>(
        value: v,
        child: Text(
          v == 0 ? AppText.tr('未映射', 'None') : inavSitlInavChannelLabel(v),
          style: _style,
        ),
      ),
  ];

  /// 左侧「模拟器输入」列：官方固定映射用名称（Throttle/Roll/Pitch/Yaw），
  /// 自由映射时直接印通道序号 `i+1`（`tabs/sitl.js:497-502`）。
  String _inputLabel(InavSitlSimulator sim, int index) {
    final fixed = sim.fixedChanMap;
    if (fixed != null && index < fixed.length) return fixed[index];
    return '${index + 1}';
  }

  // ---------------- 右栏 2：Serial receiver ----------------
  Widget _serialSection(InavSitlProvider p, InavSitlProfile profile) {
    final manual = p.isManualSerial;
    final eff = p.effectiveSerialSettings;
    // 官方：`Flight Controller Proxy` 时 UART 不可选（`tabs/sitl.js:333`、`:472`）。
    final uartLocked = profile.serialProtocol == 'Flight Controller Proxy';
    return InavWebSection(
      title: AppText.tr('串口接收机', 'Serial receiver'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _check(
            AppText.tr('启用串口接收机代理', 'Enable serial receiver'),
            profile.useSerialReceiver,
            (v) => p.update(profile.copyWith(useSerialReceiver: v)),
          ),
          const SizedBox(height: 8),
          // 官方 `#serialTcpOptions` 里的字段**始终可用**（`tabs/sitl.html:99-141`，
          // 全库没有隐藏/禁用它的样式或脚本）；只有「协议预设」会把波特率/
          // 停止位/校验位置灰并回填预设值（`sitl.js:319-342`）。
          _label(AppText.tr('串口', 'Serial port')),
          _serialPortField(p, profile),
          const SizedBox(height: 8),
          _label(AppText.tr('预设 RX 协议', 'Serial port settings preset')),
          DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: profile.serialProtocol,
              isExpanded: true,
              isDense: true,
              style: _style,
              items: [
                DropdownMenuItem(
                  value: 'manual',
                  child: Text(AppText.tr('手动', 'Manual'), style: _style),
                ),
                for (final x in inavSitlSerialProtocols)
                  DropdownMenuItem(value: x.name, child: Text(x.name)),
              ],
              onChanged: (v) {
                if (v != null) p.setSerialProtocol(v);
              },
            ),
          ),
          const SizedBox(height: 8),
          _label(AppText.tr('SITL 上的 UART', "Serial receiver on SITL's UART")),
          _gated(
            enabled: !uartLocked,
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: profile.serialUart.clamp(1, 8),
                isExpanded: true,
                isDense: true,
                style: _style,
                items: [
                  for (var u = 1; u <= 8; u++)
                    DropdownMenuItem(value: u, child: Text('UART$u')),
                ],
                onChanged: uartLocked
                    ? null
                    : (v) {
                        if (v != null) {
                          p.update(profile.copyWith(serialUart: v));
                        }
                      },
              ),
            ),
          ),
          const SizedBox(height: 8),
          _label(AppText.tr('波特率', 'Baudrate')),
          _textField(
            _baudCtrl,
            (v) {
              final n = int.tryParse(v);
              if (n != null && n > 0 && n <= 921600) {
                p.update(profile.copyWith(baudRate: n));
              }
            },
            numeric: true,
            // 官方：`manual` 才能手改，否则由预设决定（`sitl.js:326-338`）。
            enabled: manual,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label(AppText.tr('停止位', 'Stopbits')),
                    _gated(
                      enabled: manual,
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: eff.stopBits,
                          isExpanded: true,
                          isDense: true,
                          style: _style,
                          items: const [
                            DropdownMenuItem(value: 'None', child: Text('None')),
                            DropdownMenuItem(value: 'One', child: Text('One')),
                            DropdownMenuItem(value: 'Two', child: Text('Two')),
                          ],
                          onChanged: manual
                              ? (v) {
                                  if (v != null) {
                                    p.update(profile.copyWith(stopBits: v));
                                  }
                                }
                              : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label(AppText.tr('校验', 'Parity')),
                    _gated(
                      enabled: manual,
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: eff.parity,
                          isExpanded: true,
                          isDense: true,
                          style: _style,
                          items: const [
                            DropdownMenuItem(value: 'None', child: Text('None')),
                            DropdownMenuItem(value: 'Even', child: Text('Even')),
                            DropdownMenuItem(value: 'Odd', child: Text('Odd')),
                          ],
                          onChanged: manual
                              ? (v) {
                                  if (v != null) {
                                    p.update(profile.copyWith(parity: v));
                                  }
                                }
                              : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 官方串口是 `<select>`（无刷新按钮），选项完全由
  /// `SitlSerialPortUtils.pollSerialPorts()` 定时重填（`js/sitl.js:57-72`、
  /// `tabs/sitl.html:99-103`）。枚举不到端口的环境（测试 / 无串口库）
  /// 退回手填输入框，否则这一项会变成死控件。
  Widget _serialPortField(InavSitlProvider p, InavSitlProfile profile) {
    if (_ports.isEmpty) {
      return _textField(
        _serialPortCtrl,
        (v) => p.update(profile.copyWith(serialPort: v)),
      );
    }
    final items = <String>[..._ports];
    // 官方重填时是 `serialPorts_e.find('*').remove()` 后整批 append
    // （`tabs/sitl.js:144-147`），即「拔掉的端口立刻消失、选中值随之丢失」。
    // 我方把档案里已存的端口钉在首位：拔掉再插回时不必重选，也不会让
    // `--serialport=` 因为下拉被清空而整组参数消失（`js/sitl.js:163-181`）。
    if (profile.serialPort.isNotEmpty && !items.contains(profile.serialPort)) {
      items.insert(0, profile.serialPort);
    }
    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: items.contains(profile.serialPort) ? profile.serialPort : null,
        isExpanded: true,
        isDense: true,
        style: _style,
        hint: Text(AppText.tr('选择串口', 'Select port'), style: _style),
        items: [
          for (final port in items)
            DropdownMenuItem(
              value: port,
              child: Text(port, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (v) {
          if (v != null) p.update(profile.copyWith(serialPort: v));
        },
      ),
    );
  }

  // ---------------- 底部工具栏 ----------------
  Widget _toolbar(InavSitlProvider p) {
    return Row(
      children: [
        SizedBox(
          height: 28,
          child: OutlinedButton(
            onPressed: p.stop,
            style: _btnStyle,
            child: Text(AppText.tr('停止', 'Stop'), style: const TextStyle(fontSize: AgcType.bodySmall)),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          height: 28,
          child: OutlinedButton(
            onPressed: () => _showCommandDialog(p.start()),
            style: _btnStyle,
            child: Text(AppText.tr('启动', 'Start'), style: const TextStyle(fontSize: AgcType.bodySmall)),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            AppText.tr('SITL 引擎需在终端单独启动，本应用不托管进程',
                'The SITL engine must be started in a terminal; this app does not '
                    'host the process'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: 11, color: InavWebColors.textSecondary),
          ),
        ),
      ],
    );
  }

  Future<void> _showCommandDialog(String cmd) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppText.tr('启动命令', 'Launch command'),
            style: const TextStyle(fontSize: 15)),
        content: SizedBox(
          width: 620,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(
                cmd,
                style: const TextStyle(fontSize: AgcType.bodySmall, fontFamily: 'monospace'),
              ),
              const SizedBox(height: 10),
              Text(
                AppText.tr(
                  '把上面这条命令粘贴到包含 inav_SITL 可执行文件的目录执行。'
                      'EEPROM 文件与本页选择的内置档案同名（如 standard-configurator.bin）。',
                  'Run the command above in the directory containing inav_SITL. '
                      'The EEPROM file is named after the built-in profile '
                      '(e.g. standard-configurator.bin).',
                ),
                style: const TextStyle(
                    fontSize: 11, color: InavWebColors.textSecondary),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: cmd));
              if (ctx.mounted) Navigator.of(ctx).pop();
              _toast(AppText.tr('已复制到剪贴板', 'Copied'));
            },
            child: Text(AppText.tr('复制', 'Copy')),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(AppText.tr('关闭', 'Close')),
          ),
        ],
      ),
    );
  }

  Future<void> _newProfileDialog(InavSitlProvider p) async {
    _nameCtrl.clear();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppText.tr('新建 SITL 档案', 'New SITL profile'),
            style: const TextStyle(fontSize: 15)),
        content: SizedBox(
          width: 360,
          child: TextField(
            controller: _nameCtrl,
            autofocus: true,
            style: _style,
            decoration: InavWebInputDecorations.flat(
                hint: AppText.tr('档案名称', 'Profile name')),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(AppText.tr('取消', 'Cancel'))),
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(AppText.tr('创建', 'Create'))),
        ],
      ),
    );
    if (ok != true) return;
    final created = p.newProfile(_nameCtrl.text);
    if (!created) _toast(p.error ?? AppText.tr('创建失败', 'Failed'));
  }

  // ---------------- 小工具 ----------------
  static const _style =
      TextStyle(fontSize: AgcType.bodySmall, color: InavWebColors.textPrimary);

  static const _thStyle = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      color: InavWebColors.textPrimary);

  static final _btnStyle = OutlinedButton.styleFrom(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    side: const BorderSide(color: InavWebColors.panelBorder),
    foregroundColor: InavWebColors.textPrimary,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
  );

  Widget _smallBtn(String label, VoidCallback onTap) {
    return SizedBox(
      height: 26,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          minimumSize: const Size(0, 26),
          side: const BorderSide(color: InavWebColors.panelBorder),
          foregroundColor: InavWebColors.textPrimary,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
        ),
        child: Text(label, style: const TextStyle(fontSize: 11)),
      ),
    );
  }

  /// 控件置灰但不隐藏：官方用 `prop('disabled', …)`，区块与字段始终在位。
  Widget _gated({required bool enabled, required Widget child}) {
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: IgnorePointer(ignoring: !enabled, child: child),
    );
  }

  Widget _check(String label, bool value, ValueChanged<bool> onChanged,
      {bool enabled = true}) {
    return InkWell(
      onTap: enabled ? () => onChanged(!value) : null,
      child: Row(
        children: [
          SizedBox(
            width: 26,
            height: 26,
            child: Checkbox(
              value: value,
              onChanged: enabled ? (v) => onChanged(v ?? false) : null,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: AgcType.bodySmall,
                color: enabled
                    ? InavWebColors.textPrimary
                    : InavWebColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Text(text,
            style: const TextStyle(
                fontSize: 11, color: InavWebColors.textSecondary)),
      );

  Widget _textField(
    TextEditingController ctrl,
    ValueChanged<String> onChanged, {
    bool numeric = false,
    bool enabled = true,
  }) {
    return SizedBox(
      height: 28,
      child: TextField(
        controller: ctrl,
        enabled: enabled,
        keyboardType: numeric ? TextInputType.number : TextInputType.text,
        inputFormatters: numeric
            ? [FilteringTextInputFormatter.digitsOnly]
            : null,
        onChanged: onChanged,
        style: _style,
        decoration: InavWebInputDecorations.flat(),
      ),
    );
  }

  void _toast(String msg) {
    if (!mounted || msg.isEmpty) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }
}
