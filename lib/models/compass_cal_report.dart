/// MAG_CAL_REPORT（192）解析出的结构化罗盘校准报告。
///
/// 仅以该结构判断校准结果，不再依赖 STATUSTEXT 文本子串。
class CompassCalReport {
  const CompassCalReport({
    required this.compassId,
    required this.calMask,
    required this.calStatus,
    required this.autosaved,
    required this.fitness,
    required this.ofsX,
    required this.ofsY,
    required this.ofsZ,
  });

  /// 0 起的罗盘实例号（0=罗盘1，1=罗盘2，2=罗盘3）。
  final int compassId;

  /// 本次校准掩码（bit0=罗盘1）。
  final int calMask;

  /// MAG_CAL_STATUS：0~3 进行中，4 成功，>=5 失败
  /// （5=FAILED，6=FAILED_ORIENTATION，7=FAILED_RADIUS，8=FAILED_OFFSETS，
  /// 9=FAILED_DIAG_SCALING，10=FAILED_RESIDUALS_HIGH）。
  final int calStatus;

  /// 1=已写入参数；0=仍需 MAV_CMD_DO_ACCEPT_MAG_CAL 确认。
  final int autosaved;
  final double fitness;
  final double ofsX;
  final double ofsY;
  final double ofsZ;

  bool get isSuccess => calStatus == 4;
  bool get isFailure => calStatus >= 5;
  bool get isSaved => autosaved == 1;
}
