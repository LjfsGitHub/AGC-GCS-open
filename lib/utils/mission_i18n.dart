/// 任务规划相关文案的 locale 辅助（航点编辑、命令目录、参数标签等）。
bool missionLocaleIsZh(String localeName) =>
    localeName.toLowerCase().startsWith('zh');

/// 按当前 locale 返回中文或英文。
String missionL(String zh, String en, String localeName) =>
    missionLocaleIsZh(localeName) ? zh : en;

/// 将 MAV_CMD 英文名格式化为可读英文标签。
String humanizeMavCommandName(String mavName) {
  if (mavName.isEmpty) return mavName;
  return mavName
      .split('_')
      .where((p) => p.isNotEmpty)
      .map((p) {
        if (p.length == 1) return p.toUpperCase();
        return '${p[0]}${p.substring(1).toLowerCase()}';
      })
      .join(' ');
}
