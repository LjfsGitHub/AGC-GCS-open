import 'dart:convert';

/// UOM 直连报送配置。
class UomConfig {
  const UomConfig({
    required this.appId,
    required this.appKey,
    required this.source,
    required this.uasModel,
    required this.uscCode,
    required this.platform,
    required this.registrationMark,
    this.comm = 0,
    this.defaultHeightMeters = 0,
    this.enabledOptionalFields = const <int>{},
    this.operationCategory = 1,
    this.aircraftCategory = 1,
    this.rcPositionType = 1,
    this.coordSystemType = 0,
  });

  static const int sourceDirect = 1;
  static const int sourceModule = 3;

  final String appId;
  final String appKey;
  final int source;
  final String uasModel;
  final String uscCode;
  final String platform;
  final String registrationMark;
  final int comm;
  final int defaultHeightMeters;
  final Set<int> enabledOptionalFields;
  final int operationCategory;
  final int aircraftCategory;
  final int rcPositionType;
  final int coordSystemType;

  bool get isValid =>
      appId.trim().isNotEmpty &&
      appKey.trim().isNotEmpty &&
      uasModel.trim().isNotEmpty &&
      uscCode.trim().isNotEmpty &&
      platform.trim().isNotEmpty &&
      (source == sourceDirect || source == sourceModule);

  UomConfig copyWith({
    String? appId,
    String? appKey,
    int? source,
    String? uasModel,
    String? uscCode,
    String? platform,
    String? registrationMark,
    int? comm,
    int? defaultHeightMeters,
    Set<int>? enabledOptionalFields,
    int? operationCategory,
    int? aircraftCategory,
    int? rcPositionType,
    int? coordSystemType,
  }) {
    return UomConfig(
      appId: appId ?? this.appId,
      appKey: appKey ?? this.appKey,
      source: source ?? this.source,
      uasModel: uasModel ?? this.uasModel,
      uscCode: uscCode ?? this.uscCode,
      platform: platform ?? this.platform,
      registrationMark: registrationMark ?? this.registrationMark,
      comm: comm ?? this.comm,
      defaultHeightMeters: defaultHeightMeters ?? this.defaultHeightMeters,
      enabledOptionalFields:
          enabledOptionalFields ?? this.enabledOptionalFields,
      operationCategory: operationCategory ?? this.operationCategory,
      aircraftCategory: aircraftCategory ?? this.aircraftCategory,
      rcPositionType: rcPositionType ?? this.rcPositionType,
      coordSystemType: coordSystemType ?? this.coordSystemType,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'appId': appId,
      'appKey': appKey,
      'source': source,
      'uasModel': uasModel,
      'uscCode': uscCode,
      'platform': platform,
      'registrationMark': registrationMark,
      'comm': comm,
      'defaultHeightMeters': defaultHeightMeters,
      'enabledOptionalFields': enabledOptionalFields.toList()..sort(),
      'operationCategory': operationCategory,
      'aircraftCategory': aircraftCategory,
      'rcPositionType': rcPositionType,
      'coordSystemType': coordSystemType,
    };
  }

  String toStorageJson() => jsonEncode(toJson());

  static UomConfig fromJson(Map<String, dynamic> json) {
    final list =
        (json['enabledOptionalFields'] as List<dynamic>? ?? const <dynamic>[])
            .map((dynamic e) => int.tryParse('$e') ?? -1)
            .where((int e) => e > 0)
            .toSet();
    return UomConfig(
      appId: '${json['appId'] ?? ''}',
      appKey: '${json['appKey'] ?? ''}',
      source: int.tryParse('${json['source'] ?? sourceDirect}') ?? sourceDirect,
      uasModel: '${json['uasModel'] ?? ''}',
      uscCode: '${json['uscCode'] ?? ''}',
      platform: '${json['platform'] ?? ''}',
      registrationMark: '${json['registrationMark'] ?? ''}',
      comm: int.tryParse('${json['comm'] ?? 0}') ?? 0,
      defaultHeightMeters:
          int.tryParse('${json['defaultHeightMeters'] ?? 0}') ?? 0,
      enabledOptionalFields: list,
      operationCategory: int.tryParse('${json['operationCategory'] ?? 1}') ?? 1,
      aircraftCategory: int.tryParse('${json['aircraftCategory'] ?? 1}') ?? 1,
      rcPositionType: int.tryParse('${json['rcPositionType'] ?? 1}') ?? 1,
      coordSystemType: int.tryParse('${json['coordSystemType'] ?? 0}') ?? 0,
    );
  }

  static UomConfig defaultValue() {
    return const UomConfig(
      appId: '',
      appKey: '',
      source: sourceDirect,
      uasModel: '',
      uscCode: '',
      platform: 'AGC GCS',
      registrationMark: '',
      enabledOptionalFields: <int>{11, 12, 14},
    );
  }
}
