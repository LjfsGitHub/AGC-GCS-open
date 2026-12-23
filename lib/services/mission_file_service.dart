import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:file_picker/file_picker.dart';
import '../models/mission.dart';
import '../utils/app_text.dart';

/// 任务文件管理服务
class MissionFileService {
  /// 保存任务到文件
  Future<bool> saveMissionToFile(Mission mission) async {
    try {
      final result = await FilePicker.platform.saveFile(
        dialogTitle: AppText.ui('保存任务'),
        fileName: '${mission.metadata.name}.json',
        type: FileType.custom,
        allowedExtensions: ['json'],
      );

      if (result == null) {
        return false;
      }

      final file = File(result);
      final jsonString = jsonEncode(mission.toJson());
      await file.writeAsString(jsonString);

      return true;
    } catch (e) {
      debugPrint('保存任务文件失败: $e');
      return false;
    }
  }

  /// 从文件加载任务
  Future<Mission?> loadMissionFromFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );

      if (result == null || result.files.single.path == null) {
        return null;
      }

      final file = File(result.files.single.path!);
      final jsonString = await file.readAsString();
      final json = jsonDecode(jsonString) as Map<String, dynamic>;

      return Mission.fromJson(json);
    } catch (e) {
      debugPrint('加载任务文件失败: $e');
      return null;
    }
  }

  /// 获取默认任务目录
  Future<Directory> getDefaultMissionDirectory() async {
    final directory = await getApplicationDocumentsDirectory();
    final missionDir = Directory('${directory.path}/missions');

    if (!await missionDir.exists()) {
      await missionDir.create(recursive: true);
    }

    return missionDir;
  }

  /// 列出所有保存的任务
  Future<List<File>> listSavedMissions() async {
    try {
      final missionDir = await getDefaultMissionDirectory();
      final files = <File>[];
      await for (final entity in missionDir.list()) {
        if (entity is File && entity.path.endsWith('.json')) {
          files.add(entity);
        }
      }

      return files;
    } catch (e) {
      debugPrint('列出任务文件失败: $e');
      return [];
    }
  }

  /// 删除任务文件
  Future<bool> deleteMissionFile(String filePath) async {
    try {
      final file = File(filePath);
      if (await file.exists()) {
        await file.delete();
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('删除任务文件失败: $e');
      return false;
    }
  }
}
