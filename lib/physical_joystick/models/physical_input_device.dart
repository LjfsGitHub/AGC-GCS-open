/// 平台发现的物理输入设备。
class PhysicalInputDevice {
  const PhysicalInputDevice({
    required this.id,
    required this.name,
    required this.axisCount,
    required this.buttonCount,
    this.isGamepad = false,
    this.enabled = true,
    this.axisNames = const [],
    this.vendorId,
    this.controllerProfile = 'generic',
  });

  final String id;
  final String name;
  final int axisCount;
  final int buttonCount;
  final bool isGamepad;
  final bool enabled;
  /// 平台提供的轴语义名（如 Left X / X / Z）；为空时 UI 回退为序号。
  final List<String> axisNames;
  /// USB/BT 厂商 ID（Android 等平台可选）。
  final int? vendorId;
  /// generic | playstation_ds4 | playstation_dualsense
  final String controllerProfile;

  PhysicalInputDevice copyWith({
    String? id,
    String? name,
    int? axisCount,
    int? buttonCount,
    bool? isGamepad,
    bool? enabled,
    List<String>? axisNames,
    int? vendorId,
    String? controllerProfile,
  }) {
    return PhysicalInputDevice(
      id: id ?? this.id,
      name: name ?? this.name,
      axisCount: axisCount ?? this.axisCount,
      buttonCount: buttonCount ?? this.buttonCount,
      isGamepad: isGamepad ?? this.isGamepad,
      enabled: enabled ?? this.enabled,
      axisNames: axisNames ?? this.axisNames,
      vendorId: vendorId ?? this.vendorId,
      controllerProfile: controllerProfile ?? this.controllerProfile,
    );
  }

  factory PhysicalInputDevice.fromJson(Map<String, dynamic> json) {
    final axisRaw = json['axisNames'];
    return PhysicalInputDevice(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      axisCount: (json['axisCount'] as num?)?.toInt() ?? 0,
      buttonCount: (json['buttonCount'] as num?)?.toInt() ?? 0,
      isGamepad: json['isGamepad'] as bool? ?? false,
      enabled: json['enabled'] as bool? ?? true,
      axisNames: axisRaw is List
          ? axisRaw.map((e) => e.toString()).toList()
          : const [],
      vendorId: (json['vendorId'] as num?)?.toInt(),
      controllerProfile: json['controllerProfile'] as String? ?? 'generic',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'axisCount': axisCount,
        'buttonCount': buttonCount,
        'isGamepad': isGamepad,
        'enabled': enabled,
        if (axisNames.isNotEmpty) 'axisNames': axisNames,
        if (vendorId != null) 'vendorId': vendorId,
        if (controllerProfile != 'generic') 'controllerProfile': controllerProfile,
      };

  String axisLabel(int index, {required bool localeIsZh}) {
    if (index >= 0 && index < axisNames.length && axisNames[index].isNotEmpty) {
      return axisNames[index];
    }
    return localeIsZh ? '轴 $index' : 'Axis $index';
  }
}

/// 单设备实时读数（轴 -1..1，按钮 0/1）。
class DeviceInputState {
  const DeviceInputState({
    required this.deviceId,
    required this.axes,
    required this.buttons,
  });

  final String deviceId;
  final List<double> axes;
  final List<int> buttons;

  factory DeviceInputState.fromJson(Map<String, dynamic> json) {
    final axesRaw = json['axes'];
    final btnRaw = json['buttons'];
    return DeviceInputState(
      deviceId: json['deviceId'] as String? ?? '',
      axes: axesRaw is List
          ? axesRaw.map((e) => (e as num).toDouble()).toList()
          : const [],
      buttons: btnRaw is List
          ? btnRaw.map((e) => (e as num).toInt()).toList()
          : const [],
    );
  }
}
