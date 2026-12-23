/// ArduPilot 固件版本解析（如 STATUSTEXT 中的 `V4.6.3`）。
class ApFirmwareVersion implements Comparable<ApFirmwareVersion> {
  final int major;
  final int minor;
  final int patch;

  const ApFirmwareVersion({
    required this.major,
    required this.minor,
    this.patch = 0,
  });

  /// 4.7+ 起 Copter 大量参数改为 SI 单位并重命名（ANGLE_MAX→ATC_ANGLE_MAX 等）。
  bool get usesCopterSiUnits => compareTo(const ApFirmwareVersion(major: 4, minor: 7)) >= 0;

  /// 4.5.x / 4.6.x 共用 legacy 命名（ANGLE_MAX 百分度、WPNAV_* cm/s 等）。
  bool get usesCopterLegacyUnits =>
      major == 4 && minor >= 5 && minor < 7;

  static ApFirmwareVersion? parse(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final m = RegExp(r'(\d+)\.(\d+)(?:\.(\d+))?').firstMatch(raw.trim());
    if (m == null) return null;
    final major = int.tryParse(m.group(1)!);
    final minor = int.tryParse(m.group(2)!);
    if (major == null || minor == null) return null;
    final patch = int.tryParse(m.group(3) ?? '0') ?? 0;
    return ApFirmwareVersion(major: major, minor: minor, patch: patch);
  }

  @override
  int compareTo(ApFirmwareVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    return patch.compareTo(other.patch);
  }
}
