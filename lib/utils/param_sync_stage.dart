import 'dart:typed_data';

/// 参数同步阶段。
///
/// USB / TCP 等带宽充足的链路会先尝试 `@PARAM/param.pck`（MAVFTP 快速路径，
/// 见 `_loadParametersMpStyle`）。下载期间不会有任何 `PARAM_VALUE` 到达，
/// 若仍按「已收参数数 / 参数总数」算进度，界面就会长时间停在 1%，
/// 等文件解码完一次性写入全部参数后瞬间跳到完成。
enum ParamSyncStage {
  /// 未加载或已结束。
  idle,

  /// 正在通过 MAVFTP 下载并解析 param.pck。
  ftpDownload,

  /// 回退到传统 PARAM_REQUEST_LIST / 按名拉参。
  paramList,
}

/// 是否用 MAVFTP 下载进度替代「按 PARAM_VALUE 计数」的进度。
///
/// 只在加载事务仍在进行、且确实处于 FTP 阶段时生效；完成、取消、回退后
/// 立刻回到原逻辑，避免旧进度残留。
bool shouldUseFtpParamProgress(ParamSyncStage stage, bool isLoading) =>
    isLoading && stage == ParamSyncStage.ftpDownload;

/// 把 MAVFTP `onProgress` 的 0–100（或 -1 表示无进度）映射到参数同步条。
///
/// 上限留 5%：文件读完还要解码并写入整份参数缓存，提前显示 100%
/// 反而会造成「到顶了却还没好」的错觉。负数与溢出一律钳住。
double mapFtpProgressToParamProgress(int ftpPercent) {
  if (ftpPercent <= 0) return 0.0;
  return (ftpPercent / 100.0 * 0.95).clamp(0.0, 0.95);
}

/// 同步条文案用的百分比整数，与 [mapFtpProgressToParamProgress] 同规则。
int ftpProgressPercent(int ftpPercent) => ftpPercent.clamp(0, 100);

/// 两次下载的 param.pck 字节是否完全一致。
///
/// 字节一致却仍然解码失败，说明问题不在链路丢包（重试也拿不到更好的数据），
/// 而在格式/解码器不兼容，应立即停止重试并回退，别让用户白等。
bool sameParamPckPayload(Uint8List? previous, Uint8List current) {
  if (previous == null || previous.length != current.length) return false;
  for (var i = 0; i < current.length; i++) {
    if (previous[i] != current[i]) return false;
  }
  return true;
}

/// 把异常压成一行短文本，供告警与日志显示，避免整条堆栈刷屏。
String compactParamPckError(Object? error, {int maxChars = 90}) {
  var text = (error ?? 'unknown error')
      .toString()
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (text.isEmpty) text = 'unknown error';
  if (text.length <= maxChars) return text;
  return '${text.substring(0, maxChars - 1)}…';
}
