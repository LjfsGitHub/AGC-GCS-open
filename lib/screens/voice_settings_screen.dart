import 'dart:async';

import 'package:flutter/material.dart';
import '../services/storage_service.dart';
import '../services/tts/tts_model_catalog.dart';
import '../services/tts/tts_model_manager.dart';
import '../services/voice_service.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../widgets/agc/agc.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc_page_scaffold.dart';

/// 语音播报设置界面
class VoiceSettingsScreen extends StatefulWidget {
  final VoidCallback? onBack;

  /// 浮层形态（300px，给地面站侧边面板用）。
  /// 作为整页路由打开时必须传 false —— 否则整页里只会出现一条窄浮层。
  final bool embedded;

  const VoiceSettingsScreen({
    super.key,
    this.onBack,
    this.embedded = true,
  });

  @override
  State<VoiceSettingsScreen> createState() => _VoiceSettingsScreenState();
}

class _VoiceSettingsScreenState extends State<VoiceSettingsScreen> {
  bool _enableVoiceBroadcast = true; // 默认开启
  bool _speedAlarmEnabled = false; // 默认关闭
  double _speedAlarmValue = 10.0; // 默认10.0 km/h
  bool _voltageAlarmEnabled = false; // 默认关闭
  double _voltageAlarmValue = 12.0; // 默认12.0 V（总电压）
  bool _altitudeAlarmEnabled = false; // 默认关闭
  double _altitudeAlarmValue = 0.0; // 默认0.0 m
  bool _flightModeBroadcast = true; // 默认开启
  bool _unlockStatusBroadcast = true; // 默认开启
  double _telemetryBroadcastInterval = 30.0; // 默认30秒（最小10秒）

  final StorageService _storageService = StorageService();
  final TextEditingController _speedAlarmController = TextEditingController();
  final TextEditingController _voltageAlarmController = TextEditingController();
  final TextEditingController _altitudeAlarmController =
      TextEditingController();

  @override
  void initState() {
    super.initState();
    _speedAlarmController.text = _speedAlarmValue.toStringAsFixed(1);
    _voltageAlarmController.text = _voltageAlarmValue.toStringAsFixed(1);
    _altitudeAlarmController.text = _altitudeAlarmValue.toStringAsFixed(1);
    _loadSettings();
    _ensureVoiceEngine();
  }

  /// 打开设置页时确认播报后端已就绪（WinRT → SAPI 的降级在 init 里完成），
  /// 这样“播报引擎”一行显示的是真实状态而不是“检测中”。
  Future<void> _ensureVoiceEngine() async {
    final service = VoiceService();
    if (!service.isInitialized) {
      await service.init();
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _speedAlarmController.dispose();
    _voltageAlarmController.dispose();
    _altitudeAlarmController.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    try {
      if (!_storageService.isInitialized) {
        await _storageService.init();
      }

      _enableVoiceBroadcast =
          _storageService.getBool('enable_voice_broadcast', true);
      _speedAlarmEnabled =
          _storageService.getBool('speed_alarm_enabled', false);
      _speedAlarmValue = _storageService.getDouble('speed_alarm_value', 10.0);
      _voltageAlarmEnabled =
          _storageService.getBool('voltage_alarm_enabled', false);
      _voltageAlarmValue =
          _storageService.getDouble('voltage_alarm_value', 12.0);
      _altitudeAlarmEnabled =
          _storageService.getBool('altitude_alarm_enabled', false);
      _altitudeAlarmValue =
          _storageService.getDouble('altitude_alarm_value', 0.0);
      _flightModeBroadcast =
          _storageService.getBool('flight_mode_broadcast', true);
      _unlockStatusBroadcast =
          _storageService.getBool('unlock_status_broadcast', true);
      _telemetryBroadcastInterval =
          _storageService.getDouble('telemetry_broadcast_interval', 30.0);
      // 确保最小值不小于10秒
      if (_telemetryBroadcastInterval < 10.0) {
        _telemetryBroadcastInterval = 10.0;
        await _saveSetting(
            'telemetry_broadcast_interval', _telemetryBroadcastInterval);
      }

      _speedAlarmController.text = _speedAlarmValue.toStringAsFixed(1);
      _voltageAlarmController.text = _voltageAlarmValue.toStringAsFixed(1);
      _altitudeAlarmController.text = _altitudeAlarmValue.toStringAsFixed(1);

      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      debugPrint('加载语音设置失败: $e');
    }
  }

  Future<void> _saveSetting(String key, dynamic value) async {
    if (value is bool) {
      await _storageService.setBool(key, value);
    } else if (value is double) {
      await _storageService.setDouble(key, value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context)!;
    final panel = _panel(context);
    if (widget.embedded) return panel;
    return AgcPageScaffold(
      title: localizations.voiceSettings,
      onBack: widget.onBack,
      // 宽屏上限：这两个页面内容少，铺满 1600 会变成大片空白
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: panel,
        ),
      ),
    );
  }

  Widget _panel(BuildContext context) {
    final localizations = AppLocalizations.of(context)!;
    final ColorScheme glass = Theme.of(context).colorScheme;

    return SizedBox(
      // 整页模式下必须铺满：写死 300 会变成"整页标题 + 一条窄浮层"
      width: widget.embedded ? 300 : double.infinity,
      child: AgcFlatPanel(
        radius: AgcRadius.md,
        child: Column(
          children: [
            // 标题栏
            // 整页模式下已经有 AgcPageScaffold 的标题栏，这里不再重复
            if (widget.embedded) _buildHeader(context, localizations, glass),
            // 内容区域
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 语音设置
                    AgcSettingsSection(
                      title: localizations.voiceSettings,
                      children: [
                    _buildSwitchRow(
                      glass: glass,
                      title: localizations.enableVoiceBroadcast,
                      value: _enableVoiceBroadcast,
                      onChanged: (value) {
                        setState(() {
                          _enableVoiceBroadcast = value;
                        });
                        _saveSetting('enable_voice_broadcast', value);
                      },
                    ),
                      ],
                    ),

                    // 警报设置：三档合成一张卡，数值横向对齐
                    AgcSettingsSection(
                      title: localizations.alarmSettings,
                      children: [
                    _buildAlarmRow(
                      glass: glass,
                      title: localizations.speedAlarm,
                      unit: localizations.kmh,
                      value: _speedAlarmValue,
                      controller: _speedAlarmController,
                      enabled: _speedAlarmEnabled,
                      onEnabledChanged: (value) {
                        setState(() {
                          _speedAlarmEnabled = value;
                        });
                        _saveSetting('speed_alarm_enabled', value);
                      },
                      onValueChanged: (value) {
                        _speedAlarmValue = value;
                        _saveSetting('speed_alarm_value', value);
                      },
                    ),
                    _buildAlarmRow(
                      glass: glass,
                      title: localizations.voltageAlarm,
                      unit: 'V',
                      value: _voltageAlarmValue,
                      controller: _voltageAlarmController,
                      enabled: _voltageAlarmEnabled,
                      onEnabledChanged: (value) {
                        setState(() {
                          _voltageAlarmEnabled = value;
                        });
                        _saveSetting('voltage_alarm_enabled', value);
                      },
                      onValueChanged: (value) {
                        _voltageAlarmValue = value;
                        _saveSetting('voltage_alarm_value', value);
                      },
                    ),
                    _buildAlarmRow(
                      glass: glass,
                      title: localizations.altitudeAlarm,
                      unit: 'm',
                      value: _altitudeAlarmValue,
                      controller: _altitudeAlarmController,
                      enabled: _altitudeAlarmEnabled,
                      onEnabledChanged: (value) {
                        setState(() {
                          _altitudeAlarmEnabled = value;
                        });
                        _saveSetting('altitude_alarm_enabled', value);
                      },
                      onValueChanged: (value) {
                        _altitudeAlarmValue = value;
                        _saveSetting('altitude_alarm_value', value);
                      },
                    ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // 播报设置
                    AgcSettingsSection(
                      title: localizations.broadcastSettings,
                      children: [
                        _buildSwitchRow(
                          glass: glass,
                          title: localizations.flightModeBroadcast,
                          value: _flightModeBroadcast,
                          onChanged: (value) {
                            setState(() {
                              _flightModeBroadcast = value;
                            });
                            _saveSetting('flight_mode_broadcast', value);
                          },
                        ),
                        _buildSwitchRow(
                          glass: glass,
                          title: localizations.unlockStatusBroadcast,
                          value: _unlockStatusBroadcast,
                          onChanged: (value) {
                            setState(() {
                              _unlockStatusBroadcast = value;
                            });
                            _saveSetting('unlock_status_broadcast', value);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // 遥测播报间隔设置
                    _buildIntervalCard(localizations, glass),
                    const SizedBox(height: 16),

                    // 离线语音包（系统没有可用语音时唯一能出声的路径）
                    _OfflineVoicePackCard(
                      glass: glass,
                      // 安装/删除后让父级重建，诊断行才会跟着变。
                      onChanged: () => setState(() {}),
                    ),
                    const SizedBox(height: 12),

                    // 测试按钮
                    _buildTestButton(context, localizations),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTestButton(
      BuildContext context, AppLocalizations localizations) {
    return Container(
      width: double.infinity,
      height: 48,
      decoration: BoxDecoration(
        // 品牌强调色，不用 Material Blue：开关是页面上最高频的控件，
        // 它一蓝得不对，整页就像别人的 App。
        color: AgcSurface.accent(context),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () async {
            debugPrint('🔊 [语音设置] 测试按钮被点击');
            final voiceService = VoiceService();
            // 确保TTS已初始化
            if (!voiceService.isInitialized) {
              await voiceService.init();
            }
            if (!context.mounted) return;
            // 离线语音包不依赖系统语音组件，必须优先放行。
            // 鸿蒙（卓易通等安卓兼容层）没有系统 TTS 服务，ttsPluginMissing
            // 恒为 true；若先判它，会把已经装好的离线引擎误拦成“无法播报”。
            if (voiceService.usingNeuralTts) {
              await voiceService.testSpeak();
              return;
            }
            if (voiceService.ttsPluginMissing) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(AppText.tr(
                    '本机没有可用的语音组件，也没有安装离线语音包。请在下方「离线语音包」中下载，或安装系统语音引擎。',
                    'No system speech component or offline pack found. Download the offline pack below, or install a system TTS engine.',
                  )),
                  duration: const Duration(seconds: 5),
                ),
              );
              return;
            }
            // 工单#27：华为等无GMS设备常见两类问题——系统没有任何 TTS 引擎、
            // 或引擎未安装中文语音包。给出明确指引而不是静默无声。
            final reason = voiceService.ttsUnavailableReason;
            if (reason == 'no_engine') {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(AppText.ui(
                      '本机未安装任何语音引擎，无法播报。请在系统「设置 → 系统和更新 → 语言和输入法 → 文字转语音」中启用语音引擎（华为设备可开启小艺语音引擎，或安装讯飞语记），安装后重启本应用。')),
                  duration: const Duration(seconds: 6),
                ),
              );
              return;
            }
            if (reason == 'no_zh_voice') {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(AppText.ui(
                      '当前语音引擎「${voiceService.ttsEngineName ?? '系统引擎'}」未安装中文语音数据，中文可能无声。请在系统「文字转语音」设置中安装中文语音包，或将引擎切换为支持中文的引擎（如华为语音引擎/讯飞）。')),
                  duration: const Duration(seconds: 6),
                ),
              );
              return;
            }
            // 测试播报
            await voiceService.testSpeak();
          },
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          child: Center(
            child: Text(
              localizations.testVoiceBroadcast,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onPrimary,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    AppLocalizations localizations,
    ColorScheme glass,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back, color: glass.onSurface),
            onPressed: () {
              if (widget.onBack != null) {
                widget.onBack!();
              } else {
                Navigator.pop(context);
              }
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              localizations.voiceSettings,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSwitchRow({
    required ColorScheme glass,
    required String title,
    required bool value,
    required Function(bool) onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 16,
              ),
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _buildAlarmRow({
    required ColorScheme glass,
    required String title,
    required String unit,
    required double value,
    required TextEditingController controller,
    required bool enabled,
    required Function(bool) onEnabledChanged,
    required Function(double) onValueChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: glass.onSurface,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    SizedBox(
                      width: 80,
                      child: TextField(
                        controller: controller,
                        style:
                            TextStyle(color: glass.onSurface, fontSize: 14),
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        enabled: enabled,
                        decoration: InputDecoration(
                          hintText: '0.0',
                          hintStyle: TextStyle(color: glass.onSurfaceVariant),
                          filled: true,
                          fillColor: enabled
                              ? glass.surfaceContainerHighest
                              : glass.surfaceContainerHighest.withOpacity(0.5),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AgcRadius.xs),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                        ),
                        onChanged: (text) {
                          final newValue = double.tryParse(text);
                          if (newValue != null) {
                            onValueChanged(newValue);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      unit,
                      style: TextStyle(
                        color: glass.onSurfaceVariant,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Switch(
            value: enabled,
            onChanged: onEnabledChanged,
          ),
        ],
      ),
    );
  }

  Widget _buildIntervalCard(
      AppLocalizations localizations, ColorScheme glass) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: glass.outlineVariant,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            localizations.telemetryBroadcastInterval,
            style: TextStyle(
              color: glass.onSurface,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            localizations.telemetryBroadcastIntervalDescription,
            style: TextStyle(
              color: glass.onSurfaceVariant,
              fontSize: AgcType.bodySmall,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Slider(
                  value: _telemetryBroadcastInterval,
                  min: 10.0,
                  max: 300.0,
                  divisions: 29, // (300-10)/10 = 29个间隔
                  label: AppText.tr('${_telemetryBroadcastInterval.toInt()}秒', '${_telemetryBroadcastInterval.toInt()}s'),
                        inactiveColor: AgcSurface.lineStrong(context),
                  onChanged: (value) {
                    setState(() {
                      _telemetryBroadcastInterval = value;
                    });
                    _saveSetting('telemetry_broadcast_interval', value);
                  },
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 60,
                child: Text(
                  '${_telemetryBroadcastInterval.toInt()}${AppText.ui('秒')}',
                  style: TextStyle(
                    color: glass.onSurface,
                    fontSize: 14,
                  ),
                  textAlign: TextAlign.right,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 离线语音包卡片：引擎随包、模型按需下载（约 114MB，不进安装包）。
///
/// 这是唯一不依赖系统语音组件的播报路径——OEM 精简 Windows 没有 OneCore/
/// 桌面语音、华为等无引擎 Android，都只能靠它出声。
class _OfflineVoicePackCard extends StatefulWidget {
  const _OfflineVoicePackCard({required this.glass, this.onChanged});

  final ColorScheme glass;

  /// 模型装/删后回调，用于刷新父级的播报引擎诊断行。
  final VoidCallback? onChanged;

  @override
  State<_OfflineVoicePackCard> createState() => _OfflineVoicePackCardState();
}

class _OfflineVoicePackCardState extends State<_OfflineVoicePackCard> {
  static const TtsModelSpec _spec = kVitsZhFanchenC;

  bool _installed = false;
  bool _busy = false;
  double? _ratio;
  String? _status;
  bool _statusIsError = false;
  int _installedBytes = 0;
  StreamSubscription<TtsModelInstallProgress>? _sub;

  /// 音色选择（fanchen-C 内置 187 个说话人）。
  int _speakerId = 0;
  bool _previewing = false;

  @override
  void initState() {
    super.initState();
    _sub = TtsModelManager.instance.progress.listen(_onProgress);
    _speakerId = VoiceService().neuralSpeakerId;
    _refresh();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  /// 模型装好后切到离线引擎：reload 是异步的，必须等它完成再刷新 UI，
  /// 否则卡片还显示“当前播报：系统语音”。
  Future<void> _activateNeural() async {
    await VoiceService().reloadNeuralTts();
    widget.onChanged?.call();
    if (mounted) setState(() {});
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    final installed = await TtsModelManager.instance.isInstalled(_spec);
    final bytes = installed
        ? await TtsModelManager.instance.installedSize(_spec)
        : 0;
    if (!mounted) return;
    setState(() {
      _installed = installed;
      _installedBytes = bytes;
    });
  }

  /// 上/下切换音色并立即持久化。选完即用新音色播报后续告警。
  Future<void> _changeSpeaker(int delta) async {
    final count = VoiceService().neuralSpeakerCount;
    final next = (_speakerId + delta + count) % count;
    setState(() => _speakerId = next);
    await VoiceService().selectNeuralSpeaker(next);
  }

  /// 试听当前音色：不弹系统 TTS 的诊断，直接离线合成一句代表告警的文本。
  Future<void> _previewSpeaker() async {
    if (_previewing) return;
    setState(() => _previewing = true);
    try {
      await VoiceService().previewNeuralSpeaker(
            _speakerId,
            AppText.tr('注意电压，已解锁，手动模式',
                'Caution voltage, armed, manual mode'),
          );
    } finally {
      if (mounted) setState(() => _previewing = false);
    }
  }

  void _onProgress(TtsModelInstallProgress progress) {
    if (!mounted) return;
    switch (progress.stage) {
      case TtsModelInstallStage.downloading:
        final total = progress.total;
        setState(() {
          _busy = true;
          _ratio = progress.ratio;
          _status = total > 0
              ? '下载中 ${(progress.received / 1048576).toStringAsFixed(0)}'
                  ' / ${(total / 1048576).toStringAsFixed(0)} MB'
              : '下载中…';
        });
        break;
      case TtsModelInstallStage.extracting:
        setState(() {
          _busy = true;
          _ratio = null;
          _status = '解压安装中…';
        });
        break;
      case TtsModelInstallStage.done:
        setState(() {
          _busy = false;
          _ratio = null;
          _statusIsError = false;
          _status = '安装完成，已启用离线播报';
        });
        unawaited(_activateNeural());
        break;
      case TtsModelInstallStage.failed:
        setState(() {
          _busy = false;
          _ratio = null;
          _statusIsError = true;
          _status = progress.message ?? '安装失败';
        });
        break;
    }
  }

  Future<void> _download() async {
    setState(() {
      _busy = true;
      _status = '准备下载…';
      _ratio = 0;
    });
    final ok = await TtsModelManager.instance.install(_spec);
    if (!ok && mounted) {
      setState(() {
        _busy = false;
        _ratio = null;
        _status = '下载失败，请检查网络后重试';
      });
    }
  }

  Future<void> _delete() async {
    setState(() {
      _busy = true;
      _status = null;
    });
    await TtsModelManager.instance.delete(_spec);
    await VoiceService().reloadNeuralTts();
    await _refresh();
    widget.onChanged?.call();
    if (mounted) setState(() {});
    if (mounted) {
      setState(() {
        _busy = false;
        _statusIsError = false;
        _status = '已删除，将回退到系统语音';
      });
    }
  }

  Widget _speakerArrow({
    required IconData icon,
    required String semantic,
    required VoidCallback onTap,
  }) {
    return Semantics(
      label: semantic,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            border: Border.all(color: widget.glass.outlineVariant),
            borderRadius: BorderRadius.circular(AgcRadius.sm),
          ),
          child: Icon(icon, size: 16, color: widget.glass.onSurfaceVariant),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final glass = widget.glass;
    final sizeLabel = (_installedBytes / 1048576).toStringAsFixed(0);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: glass.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(color: glass.outlineVariant.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.record_voice_over_outlined,
                size: 16,
                color: glass.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                AppText.tr('离线语音包', 'Offline voice pack'),
                style: TextStyle(
                  fontSize: AgcType.label,
                  fontWeight: FontWeight.w600,
                  color: glass.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _installed
                ? '${_spec.displayName} · ${AppText.tr('已安装', 'installed')} '
                    '$sizeLabel MB'
                : '${_spec.displayName} · ${_spec.sizeLabel} · '
                    '${AppText.tr('系统没有可用语音时用它播报', 'used when the system has no voice')}',
            style: TextStyle(
              fontSize: AgcType.caption,
              color: glass.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          // 当前实际生效的后端：放在卡片内部，不依赖页面布局，不会被裁。
          Row(
            children: [
              Icon(
                VoiceService().usingNeuralTts
                    ? Icons.check_circle_outline
                    : Icons.info_outline,
                size: 13,
                color: VoiceService().usingNeuralTts
                    ? AgcStatus.success
                    : glass.onSurfaceVariant,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  VoiceService().usingNeuralTts
                      ? AppText.tr('当前播报：离线语音包（不依赖系统语音）',
                          'Now speaking: offline pack')
                      : AppText.tr('当前播报：系统语音',
                          'Now speaking: system voice'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AgcType.caption,
                    color: glass.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          // 音色选择：fanchen-C 内置 187 个说话人，试听后选定，零下载。
          if (_installed && VoiceService().usingNeuralTts) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: glass.surfaceContainerHighest.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(AgcRadius.sm),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${AppText.tr('音色', 'Voice')} ${_speakerId + 1}/${VoiceService().neuralSpeakerCount}',
                      style: TextStyle(
                        fontSize: AgcType.caption,
                        color: glass.onSurfaceVariant,
                      ),
                    ),
                  ),
                  _speakerArrow(
                    icon: Icons.chevron_left,
                    semantic: AppText.tr('上一个音色', 'Previous voice'),
                    onTap: () => _changeSpeaker(-1),
                  ),
                  const SizedBox(width: 4),
                  _speakerArrow(
                    icon: Icons.chevron_right,
                    semantic: AppText.tr('下一个音色', 'Next voice'),
                    onTap: () => _changeSpeaker(1),
                  ),
                  const SizedBox(width: 4),
                  TextButton(
                    onPressed: _previewing ? null : _previewSpeaker,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 28),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      textStyle: const TextStyle(fontSize: AgcType.caption),
                    ),
                    child: Text(_previewing
                        ? AppText.tr('试听中…', 'Playing…')
                        : AppText.tr('试听', 'Preview')),
                  ),
                ],
              ),
            ),
          ],
          if (_busy && _ratio != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(AgcRadius.pill),
              child: LinearProgressIndicator(value: _ratio, minHeight: 4),
            ),
          ],
          if (_status != null) ...[
            const SizedBox(height: 6),
            Text(
              _status!,
              style: TextStyle(
                fontSize: AgcType.caption,
                color: _busy
                    ? glass.onSurfaceVariant
                    : (_statusIsError ? AgcStatus.danger : AgcStatus.success),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              if (!_installed)
                FilledButton.tonal(
                  onPressed: _busy ? null : _download,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    minimumSize: const Size(0, 34),
                    textStyle: const TextStyle(fontSize: AgcType.label),
                  ),
                  child: Text(
                    _busy
                        ? AppText.tr('处理中…', 'Working…')
                        : AppText.tr('下载并安装', 'Download'),
                  ),
                )
              else ...[
                const Icon(
                  Icons.check_circle_outline,
                  size: 15,
                  color: AgcStatus.success,
                ),
                const SizedBox(width: 4),
                Text(
                  AppText.tr('已启用', 'Enabled'),
                  style: TextStyle(
                    fontSize: AgcType.caption,
                    color: glass.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: _busy ? null : _delete,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 30),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    textStyle: const TextStyle(fontSize: AgcType.caption),
                  ),
                  child: Text(AppText.tr('删除', 'Delete')),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
