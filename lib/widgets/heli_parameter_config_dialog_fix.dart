// 这是 heli_parameter_config_dialog.dart 的修复版本
// 修复内容：
// 1. 添加 initialHeliType 参数到 HeliParameterConfigDialog 类
// 2. 在 _HeliParameterConfigDialogState 中添加 initState 方法来使用 initialHeliType
//
// 请将以下修改Apply到 lib/widgets/heli_parameter_config_dialog.dart：

// ========== 修改1：在 HeliParameterConfigDialog 类中添加参数 ==========
// 在第16行附近添加：
// final HeliType? initialHeliType;
//
// 在第23行构造函数中添加：
// this.initialHeliType,

// ========== 修改2：在 _HeliParameterConfigDialogState 类中 ==========
// 将第31行从：
//   HeliType _selectedHeliType = HeliType.traditional;
// 改为：
//   late HeliType _selectedHeliType;
//
// 在第35行后（_totalParams = 0; 后）添加：
//
//   @override
//   void initState() {
//     super.initState();
//     _selectedHeliType = widget.initialHeliType ?? HeliType.traditional;
//   }

// ========== quick_settings.dart 的修改 ==========
// 在第23行确保导入语句为：
// import '../../models/heli_parameter_config.dart' hide ServoChannelConfig;
//
// 在第11011行确保使用显式类型：
// final configuredServoNumbers = servoChannels.map((ServoChannelConfig s) => s.servoNumber).toSet();
