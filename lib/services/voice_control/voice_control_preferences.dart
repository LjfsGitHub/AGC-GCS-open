import '../storage_service.dart';

/// 语音控制可配置项（持久化）。
class VoiceControlPreferences {
  VoiceControlPreferences._();
  static final VoiceControlPreferences instance = VoiceControlPreferences._();

  static const String keyEnabled = 'voice_control_enabled';
  static const String keyWakePrefix = 'voice_control_wake_prefix';

  /// 唤醒成功后，若干秒内可直接说指令而无需再说唤醒前缀（秒）。
  static const String keyWakeCommandWindowSeconds =
      'voice_control_wake_command_window_sec';
  static const String keyPreferOnDeviceStt =
      'voice_control_prefer_on_device_stt';
  static const String keySttDictationMode = 'voice_control_stt_dictation_mode';
  static const String keyAllowModeSwitch = 'voice_control_allow_mode_switch';
  static const String keyMaxGuidedDistanceM =
      'voice_control_max_guided_distance_m';
  static const String keyGuidedRequiresArmed =
      'voice_control_guided_requires_armed';
  static const String keyDefaultOrbitRadiusM =
      'voice_control_default_orbit_radius_m';

  /// 允许语音下发解锁/上锁/起飞/降落（默认关闭，需在语音控制页开启）。
  static const String keyAllowArmTakeoffLand =
      'voice_control_allow_arm_takeoff_land';

  final StorageService _storage = StorageService();

  Future<void> ensureInit() async {
    await _storage.init();
  }

  /// 未写入过键时默认关闭：部分机型无系统语音识别，首启即开会在地面站触发 STT 报错。
  /// 升级用户若曾写入 `true` 则仍保持开启。
  bool get enabled => _storage.getBool(keyEnabled, false);

  Future<void> setEnabled(bool v) async {
    await _storage.setBool(keyEnabled, v);
  }

  /// 优先走设备端识别（弱网可试）；不支持时由 [VoiceControlService] 回退。
  bool get preferOnDeviceStt => _storage.getBool(keyPreferOnDeviceStt, false);

  Future<void> setPreferOnDeviceStt(bool v) async {
    await _storage.setBool(keyPreferOnDeviceStt, v);
  }

  /// false = [ListenMode.search]（默认），true = [ListenMode.dictation]。
  bool get sttDictationMode => _storage.getBool(keySttDictationMode, false);

  Future<void> setSttDictationMode(bool v) async {
    await _storage.setBool(keySttDictationMode, v);
  }

  /// 识别文本需以前缀开头（去掉前后空白后匹配），为空则不要求。
  String get wakePrefix => _storage.getString(keyWakePrefix) ?? '';

  Future<void> setWakePrefix(String v) async {
    await _storage.setString(keyWakePrefix, v);
  }

  /// 默认 25s；限制在 10～120，避免过短难用、过长误触。
  int get wakeCommandWindowSeconds =>
      _storage.getInt(keyWakeCommandWindowSeconds, 25).clamp(10, 120);

  Future<void> setWakeCommandWindowSeconds(int v) async {
    await _storage.setInt(keyWakeCommandWindowSeconds, v.clamp(10, 120));
  }

  bool get allowModeSwitch => _storage.getBool(keyAllowModeSwitch, true);

  Future<void> setAllowModeSwitch(bool v) async {
    await _storage.setBool(keyAllowModeSwitch, v);
  }

  double get maxGuidedDistanceM =>
      _storage.getDouble(keyMaxGuidedDistanceM, 5000);

  Future<void> setMaxGuidedDistanceM(double v) async {
    await _storage.setDouble(keyMaxGuidedDistanceM, v);
  }

  bool get guidedRequiresArmed =>
      _storage.getBool(keyGuidedRequiresArmed, true);

  Future<void> setGuidedRequiresArmed(bool v) async {
    await _storage.setBool(keyGuidedRequiresArmed, v);
  }

  double get defaultOrbitRadiusM =>
      _storage.getDouble(keyDefaultOrbitRadiusM, 50);

  Future<void> setDefaultOrbitRadiusM(double v) async {
    await _storage.setDouble(keyDefaultOrbitRadiusM, v);
  }

  bool get allowArmTakeoffLandViaVoice =>
      _storage.getBool(keyAllowArmTakeoffLand, false);

  Future<void> setAllowArmTakeoffLandViaVoice(bool v) async {
    await _storage.setBool(keyAllowArmTakeoffLand, v);
  }

  /// 计划中的起飞/降落等模式：语音切换默认禁止。
  bool isModeDisallowedForVoice(int customMode, int mavType) {
    const mavPlane = 1;
    const mavCopter = 2;
    const mavHeli = 4;

    if (mavType == mavCopter || mavType == mavHeli) {
      if (customMode == 9) return true; // COPTER_MODE_LAND
    }
    if (mavType == mavPlane) {
      if (customMode == 13 || customMode == 20) return true; // TAKEOFF, QLAND
    }
    return false;
  }
}
