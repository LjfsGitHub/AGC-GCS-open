enum InavBatteryCapacityUnit { mAh, mWh }

class InavMisc {
  final int batteryCapacity;
  final int batteryCapacityWarning;
  final int batteryCapacityCritical;
  final InavBatteryCapacityUnit batteryCapacityUnit;

  final int batteryCells;
  final double vbatDetectCellVoltage;
  final double vbatMinCellVoltage;
  final double vbatMaxCellVoltage;
  final double vbatWarningCellVoltage;

  const InavMisc({
    required this.batteryCapacity,
    required this.batteryCapacityWarning,
    required this.batteryCapacityCritical,
    required this.batteryCapacityUnit,
    required this.batteryCells,
    required this.vbatDetectCellVoltage,
    required this.vbatMinCellVoltage,
    required this.vbatMaxCellVoltage,
    required this.vbatWarningCellVoltage,
  });
}
