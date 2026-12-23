import 'package:json_annotation/json_annotation.dart';

part 'app_update_info.g.dart';

/// Apply更新信息模型
@JsonSerializable()
class AppUpdateInfo {
  /// 最新版本号（如：1.2.5）
  final String latestVersion;

  /// 构建号（如：1340）
  final int buildNumber;

  /// 各平台下载链接
  final Map<String, String> downloadUrls;

  /// 更新内容列表
  final List<String> updateContent;

  /// 是否强制更新
  final bool isForced;

  /// 最低支持版本（低于此版本必须更新）
  final String? minSupportedVersion;

  /// 发布日期
  final String? releaseDate;

  /// 文件大小（字节）
  final Map<String, int>? fileSizes;

  /// 【Android 增量更新】补丁下载地址（旧版本→当前最新版），仅当客户端版本等于 [patchFromVersion] 时使用
  @JsonKey(name: 'patchUrl')
  final String? patchUrl;

  /// 【Android 增量更新】补丁对应的“源版本”，与当前安装版本一致时才走差量更新
  @JsonKey(name: 'patchFromVersion')
  final String? patchFromVersion;

  /// 【Android 增量更新】补丁文件大小（字节），用于展示
  @JsonKey(name: 'patchSize')
  final int? patchSize;

  AppUpdateInfo({
    required this.latestVersion,
    required this.buildNumber,
    required this.downloadUrls,
    required this.updateContent,
    this.isForced = false,
    this.minSupportedVersion,
    this.releaseDate,
    this.fileSizes,
    this.patchUrl,
    this.patchFromVersion,
    this.patchSize,
  });

  /// 从JSON创建对象
  factory AppUpdateInfo.fromJson(Map<String, dynamic> json) =>
      _$AppUpdateInfoFromJson(json);

  /// 转换为JSON
  Map<String, dynamic> toJson() => _$AppUpdateInfoToJson(this);

  /// 获取当前平台的下载链接
  String? getDownloadUrl(String platform) {
    return downloadUrls[platform];
  }

  /// 获取当前平台的文件大小
  int? getFileSize(String platform) {
    return fileSizes?[platform];
  }

  /// 是否支持从当前版本通过补丁增量更新（仅 Android，且需 patchUrl、patchFromVersion 与当前版本一致）
  bool canUsePatch(String platform, String currentVersion) {
    if (platform != 'android') return false;
    if (patchUrl == null || patchUrl!.isEmpty) return false;
    if (patchFromVersion == null || patchFromVersion!.isEmpty) return false;
    return patchFromVersion == currentVersion;
  }

  /// 补丁文件大小（用于 Android 增量更新展示）
  int? getPatchSize() => patchSize;

  /// 格式化文件大小
  String getFormattedFileSize(String platform) {
    final size = getFileSize(platform);
    if (size == null) return '';

    if (size < 1024) {
      return '$size B';
    } else if (size < 1024 * 1024) {
      return '${(size / 1024).toStringAsFixed(2)} KB';
    } else {
      return '${(size / (1024 * 1024)).toStringAsFixed(2)} MB';
    }
  }
}
