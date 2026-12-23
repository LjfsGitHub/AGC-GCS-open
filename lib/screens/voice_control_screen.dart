import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import '../services/voice_control/voice_control_service.dart';
import '../services/voice_control/voice_command_parser.dart';
import '../services/voice_control/voice_control_preferences.dart';
import '../l10n/app_localizations.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';
import '../utils/app_text.dart';

/// 语音控制界面（MAVLink 指令与遥测问答）
class VoiceControlScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const VoiceControlScreen({super.key, this.onBack});

  @override
  State<VoiceControlScreen> createState() => _VoiceControlScreenState();
}

class _VoiceControlScreenState extends State<VoiceControlScreen> {
  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  final VoiceControlService _voiceService = VoiceControlService.instance;
  final VoiceControlPreferences _prefs = VoiceControlPreferences.instance;
  final List<String> _commandHistory = [];
  bool _listeningSessionActive = false;

  late final TextEditingController _wakeController;
  late final void Function(ParsedVoiceInput) _parsedInputUiListener =
      _onVoiceParsedForVoiceScreenUi;

  late final void Function(String prefix, String normalizedUtterance)
      _wakePrefixMismatchHistoryListener = (prefix, _) {
    if (!mounted) return;
    final loc = AppLocalizations.of(context);
    if (loc == null) return;
    setState(() {
      _commandHistory.add(loc.voiceWakePrefixMismatch(prefix));
    });
  };

  @override
  void initState() {
    super.initState();
    _wakeController = TextEditingController();
    _attachVoiceServiceCallbacks();
    _voiceService.addParsedInputListener(_parsedInputUiListener);
    _voiceService
        .addWakePrefixMismatchListener(_wakePrefixMismatchHistoryListener);
    _voiceService.recognizedSpeechDisplay
        .addListener(_onRecognizedSpeechDisplayForHistory);
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    await _prefs.ensureInit();
    _wakeController.text = _prefs.wakePrefix;
    if (mounted) setState(() {});
    await _applyAutoListenFromPrefs();
  }

  Future<void> _applyAutoListenFromPrefs() async {
    if (!mounted) return;
    if (_prefs.enabled) {
      _voiceService.wantContinuousListening = true;
      // 勿 await listen：否则会阻塞 UI 刷新，开关长时间显示为关
      unawaited(_voiceService.startListening(notifyError: true));
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    final wakeToPersist = _wakeController.text.trim();
    _voiceService.removeParsedInputListener(_parsedInputUiListener);
    _voiceService
        .removeWakePrefixMismatchListener(_wakePrefixMismatchHistoryListener);
    _voiceService.recognizedSpeechDisplay
        .removeListener(_onRecognizedSpeechDisplayForHistory);
    _voiceService.onListeningSessionActive = null;
    // 与开关一致：连续监听仍为 true 时不停止（离开页后由地面站继续执行指令）
    if (!_voiceService.wantContinuousListening) {
      unawaited(_voiceService.stopListening());
    }
    _wakeController.dispose();
    super.dispose();
    // 清空前缀后若未点键盘「完成」，onEditingComplete 不会触发，此处保证落盘
    unawaited(Future(() async {
      await _prefs.ensureInit();
      if (wakeToPersist != _prefs.wakePrefix) {
        await _prefs.setWakePrefix(wakeToPersist);
      }
    }));
  }

  void _onRecognizedSpeechDisplayForHistory() {
    final e = _voiceService.recognizedSpeechDisplay.value;
    if (e == null || !e.isFinal || !mounted) return;
    setState(() {
      _commandHistory.add('${AppText.ui('识别：')}${e.text}');
    });
  }

  void _onVoiceParsedForVoiceScreenUi(ParsedVoiceInput parsed) {
    if (!mounted) return;
    if (_shouldShowParsedInHistory(parsed)) {
      final loc = AppLocalizations.of(context);
      if (loc != null) {
        setState(() {
          _commandHistory.add(_describeParsed(parsed, loc));
        });
      }
    }
  }

  void _attachVoiceServiceCallbacks() {
    _voiceService.onListeningSessionActive = (active) {
      if (!mounted) return;
      setState(() => _listeningSessionActive = active);
    };
  }

  /// 仅展示成功识别出的指令/问答（不展示未知语料与 STT 错误）。
  bool _shouldShowParsedInHistory(ParsedVoiceInput p) {
    if (p.isQuery && p.queryType != VoiceQueryType.unknown) return true;
    if (p.isControl && p.controlIntent != VoiceControlIntent.unknown) {
      return true;
    }
    return false;
  }

  String _describeParsed(ParsedVoiceInput p, AppLocalizations loc) {
    if (p.isQuery) {
      switch (p.queryType) {
        case VoiceQueryType.battery:
          return loc.voiceCommand(loc.voiceQueryBatteryLabel);
        case VoiceQueryType.flightMode:
          return loc.voiceCommand(loc.voiceQueryFlightModeLabel);
        case VoiceQueryType.altitude:
          return loc.voiceCommand(loc.voiceQueryAltitudeLabel);
        case VoiceQueryType.speed:
          return loc.voiceCommand(loc.voiceQuerySpeedLabel);
        case VoiceQueryType.gps:
          return loc.voiceCommand(loc.voiceQueryGpsLabel);
        case VoiceQueryType.armed:
          return loc.voiceCommand(loc.voiceQueryArmedLabel);
        case VoiceQueryType.link:
          return loc.voiceCommand(loc.voiceQueryLinkLabel);
        case VoiceQueryType.summary:
          return loc.voiceCommand(loc.voiceQuerySummaryLabel);
        case VoiceQueryType.heading:
          return loc.voiceCommand(loc.voiceQueryHeadingLabel);
        case VoiceQueryType.distanceHome:
          return loc.voiceCommand(loc.voiceQueryDistanceHomeLabel);
        default:
          return loc.voiceCommandUnknown;
      }
    }
    switch (p.controlIntent) {
      case VoiceControlIntent.rtl:
        return loc.voiceCommandRtl;
      case VoiceControlIntent.setFlightMode:
        return loc.voiceCommand(p.modeKeyword ?? '');
      case VoiceControlIntent.flyHeadingDistance:
        if (p.relativeNav != VoiceRelativeNav.none) {
          final rel = switch (p.relativeNav) {
            VoiceRelativeNav.forward => AppText.ui('前'),
            VoiceRelativeNav.back => AppText.ui('后'),
            VoiceRelativeNav.left => AppText.ui('左'),
            VoiceRelativeNav.right => AppText.ui('右'),
            _ => '',
          };
          return loc.voiceCommand('${rel}${AppText.ui('方 ')}${p.numericValue ?? 0}${'m'}');
        }
        return loc
            .voiceCommand('${p.cardinal?.name ?? ''} ${p.numericValue ?? 0}m');
      case VoiceControlIntent.altitudeRelative:
        return loc.voiceCommand(
            '${(p.numericValue ?? 0) >= 0 ? loc.voiceCommandAscend : loc.voiceCommandDescend} ${(p.numericValue ?? 0).abs()}m');
      case VoiceControlIntent.orbitHere:
        return loc.voiceCommand(loc.voiceQueryOrbitLabel);
      case VoiceControlIntent.pauseMission:
        return loc.voiceCommand(loc.voiceQueryPauseMissionLabel);
      case VoiceControlIntent.resumeMission:
        return loc.voiceCommand(loc.voiceQueryResumeMissionLabel);
      case VoiceControlIntent.requestHomeRefresh:
        return loc.voiceCommand(loc.voiceQueryHomeRefreshLabel);
      case VoiceControlIntent.altitudeAbsolute:
        return loc.voiceCommand(
            '${loc.voiceParsedAbsoluteAlt} ${p.numericValue ?? 0}m');
      case VoiceControlIntent.setYawHeading:
        if (p.numericValue != null) {
          return loc.voiceCommand(
              '${loc.voiceParsedYawHeading} ${p.numericValue!.toStringAsFixed(0)}°');
        }
        final c = p.cardinal;
        final dir = switch (c) {
          VoiceCardinal.north => loc.voiceDirNorthShort,
          VoiceCardinal.east => loc.voiceDirEastShort,
          VoiceCardinal.south => loc.voiceDirSouthShort,
          VoiceCardinal.west => loc.voiceDirWestShort,
          null => '',
        };
        return loc.voiceCommand('${loc.voiceParsedYawHeading} $dir');
      case VoiceControlIntent.arm:
        return loc.voiceCommand(loc.voiceParsedArm);
      case VoiceControlIntent.disarm:
        return loc.voiceCommand(loc.voiceParsedDisarm);
      case VoiceControlIntent.takeoff:
        return loc
            .voiceCommand('${loc.voiceParsedTakeoff} ${p.numericValue ?? 10}m');
      case VoiceControlIntent.land:
        return loc.voiceCommand(loc.voiceParsedLand);
      case VoiceControlIntent.unknown:
        return loc.voiceCommandUnknown;
    }
  }

  Future<void> _savePrefs() async {
    await _prefs.setWakePrefix(_wakeController.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final ColorScheme glass = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    Widget voiceSwitch() {
      return SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(loc.voiceControlEnabled,
            style: TextStyle(color: glass.onSurface)),
        value: _prefs.enabled,
        onChanged: (v) async {
          final messenger = ScaffoldMessenger.of(context);
          final locMsg = AppLocalizations.of(context)!;
          if (v) {
            // 先写入「启用」并刷新开关，避免用户误以为必须连飞控；识别引擎失败时再提示而非强行关回
            await _prefs.setEnabled(true);
            _voiceService.wantContinuousListening = false;
            if (mounted) setState(() {});

            final ok = await _voiceService.initialize(notifyError: false);
            if (!mounted) return;
            if (!ok) {
              final msg = switch (_voiceService.lastSetupFailure) {
                VoiceEngineSetupFailure.microphoneDenied =>
                  locMsg.voiceMicPermissionRequired,
                VoiceEngineSetupFailure.speechRecognitionDenied =>
                  locMsg.voiceSpeechRecognitionPermissionRequired,
                VoiceEngineSetupFailure.speechUnavailable =>
                  locMsg.voiceRecognizerUnavailableAutoDisabled,
                _ => locMsg.voiceError(_voiceService.currentError ?? ''),
              };
              final openSettings = _voiceService.lastSetupFailure ==
                      VoiceEngineSetupFailure.microphoneDenied ||
                  _voiceService.lastSetupFailure ==
                      VoiceEngineSetupFailure.speechRecognitionDenied;
              messenger.showSnackBar(
                SnackBar(
                  content: Text(msg),
                  action: openSettings
                      ? SnackBarAction(
                          label: locMsg.voiceOpenPermissionSettings,
                          onPressed: () {
                            unawaited(openAppSettings());
                          },
                        )
                      : null,
                ),
              );
            } else {
              _voiceService.wantContinuousListening = true;
              unawaited(_voiceService.startListening(notifyError: true));
            }
          } else {
            _voiceService.wantContinuousListening = false;
            await _prefs.setEnabled(false);
            await _voiceService.stopListening();
          }
          if (mounted) setState(() {});
        },
      );
    }

    final scrollBody = SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.onBack != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 12, 0),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(Icons.arrow_back, color: glass.onSurface),
                    onPressed: widget.onBack,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      loc.voiceControl,
                      style: TextStyle(
                        color: glass.onSurface,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              loc.voiceControlShortSubtitle,
              style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                voiceSwitch(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(loc.voiceSttPreferOnDevice,
                      style: TextStyle(color: glass.onSurface)),
                  subtitle: Text(loc.voiceSttPreferOnDeviceHint,
                      style:
                          TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall)),
                  value: _prefs.preferOnDeviceStt,
                  onChanged: (v) async {
                    await _prefs.setPreferOnDeviceStt(v);
                    setState(() {});
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(loc.voiceSttDictationMode,
                      style: TextStyle(color: glass.onSurface)),
                  subtitle: Text(loc.voiceSttDictationModeHint,
                      style:
                          TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall)),
                  value: _prefs.sttDictationMode,
                  onChanged: (v) async {
                    await _prefs.setSttDictationMode(v);
                    setState(() {});
                  },
                ),
                Text(loc.voiceWakePrefixLabel,
                    style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall)),
                const SizedBox(height: 4),
                TextField(
                  controller: _wakeController,
                  style: TextStyle(color: glass.onSurface),
                  decoration: InputDecoration(
                    hintText: loc.voiceWakePrefixHint,
                    hintStyle: TextStyle(color: glass.onSurfaceVariant),
                    filled: true,
                    fillColor: glass.surfaceContainerHighest,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AgcRadius.sm),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  onSubmitted: (_) => _savePrefs(),
                  onEditingComplete: _savePrefs,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(loc.voiceAllowModeSwitch,
                      style: TextStyle(color: glass.onSurface)),
                  value: _prefs.allowModeSwitch,
                  onChanged: (v) async {
                    await _prefs.setAllowModeSwitch(v);
                    setState(() {});
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(loc.voiceGuidedRequiresArmed,
                      style: TextStyle(color: glass.onSurface)),
                  value: _prefs.guidedRequiresArmed,
                  onChanged: (v) async {
                    await _prefs.setGuidedRequiresArmed(v);
                    setState(() {});
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(loc.voiceAllowArmTakeoffLand,
                      style: TextStyle(color: glass.onSurface)),
                  subtitle: Text(
                    loc.voiceAllowArmTakeoffLandHint,
                    style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
                  ),
                  value: _prefs.allowArmTakeoffLandViaVoice,
                  onChanged: (v) async {
                    await _prefs.setAllowArmTakeoffLandViaVoice(v);
                    setState(() {});
                  },
                ),
                Text(loc.voiceMaxGuidedDistance,
                    style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall)),
                Slider(
                  value: _prefs.maxGuidedDistanceM.clamp(100, 10000),
                  min: 100,
                  max: 10000,
                  divisions: 99,
                  label: _t(
                      zh: '${_prefs.maxGuidedDistanceM.toInt()}${AppText.ui(' 米')}',
                      en: '${_prefs.maxGuidedDistanceM.toInt()} m'),
                  onChanged: (v) async {
                    await _prefs.setMaxGuidedDistanceM(v);
                    setState(() {});
                  },
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: glass.surfaceContainerHighest,
              border: Border(
                top: BorderSide(
                  color: glass.outlineVariant.withValues(alpha: 0.2),
                  width: 1,
                ),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: !_voiceService.isEnabled
                        ? AgcSpaceColors.textTertiary
                        : (_listeningSessionActive
                            ? AgcStatus.danger
                            : AgcStatus.warning),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _prefs.enabled
                        ? loc.voiceAutoListeningStatus
                        : loc.voiceVoiceControlDisabledHint,
                    style: TextStyle(color: glass.onSurface, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            itemCount: _commandHistory.length,
            itemBuilder: (context, index) {
              final i = _commandHistory.length - 1 - index;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: glass.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(AgcRadius.sm),
                  ),
                  child: Text(
                    _commandHistory[i],
                    style: TextStyle(color: glass.onSurface, fontSize: 13),
                  ),
                ),
              );
            },
          ),
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottomInset),
            decoration: BoxDecoration(
              color: glass.surfaceContainerHighest,
              border: Border(
                top: BorderSide(
                  color: glass.outlineVariant.withValues(alpha: 0.2),
                  width: 1,
                ),
              ),
            ),
            child: Text(
              loc.voiceControlPhraseHints,
              style: TextStyle(
                  color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall, height: 1.35),
            ),
          ),
        ],
      ),
    );

    if (widget.onBack != null) {
      return SizedBox(
        width: double.infinity,
        child: AgcFlatPanel(
          radius: AgcRadius.md,
          child: scrollBody,
        ),
      );
    }
    return scrollBody;
  }
}
