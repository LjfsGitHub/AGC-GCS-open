// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_update_info.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

AppUpdateInfo _$AppUpdateInfoFromJson(Map<String, dynamic> json) =>
    AppUpdateInfo(
      latestVersion: json['latestVersion'] as String,
      buildNumber: (json['buildNumber'] as num).toInt(),
      downloadUrls: Map<String, String>.from(json['downloadUrls'] as Map),
      updateContent: (json['updateContent'] as List<dynamic>)
          .map((e) => e as String)
          .toList(),
      isForced: json['isForced'] as bool? ?? false,
      minSupportedVersion: json['minSupportedVersion'] as String?,
      releaseDate: json['releaseDate'] as String?,
      fileSizes: (json['fileSizes'] as Map<String, dynamic>?)?.map(
        (k, e) => MapEntry(k, (e as num).toInt()),
      ),
      patchUrl: json['patchUrl'] as String?,
      patchFromVersion: json['patchFromVersion'] as String?,
      patchSize: (json['patchSize'] as num?)?.toInt(),
    );

Map<String, dynamic> _$AppUpdateInfoToJson(AppUpdateInfo instance) =>
    <String, dynamic>{
      'latestVersion': instance.latestVersion,
      'buildNumber': instance.buildNumber,
      'downloadUrls': instance.downloadUrls,
      'updateContent': instance.updateContent,
      'isForced': instance.isForced,
      'minSupportedVersion': instance.minSupportedVersion,
      'releaseDate': instance.releaseDate,
      'fileSizes': instance.fileSizes,
      'patchUrl': instance.patchUrl,
      'patchFromVersion': instance.patchFromVersion,
      'patchSize': instance.patchSize,
    };
