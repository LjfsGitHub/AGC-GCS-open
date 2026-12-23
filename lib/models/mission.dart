import 'mission_execution_policy.dart';
import 'mission_item.dart';
import 'mission_takeoff_landing_settings.dart';
import '../utils/app_text.dart';

/// 任务数据模型
/// 包含完整的任务项列表和元数据
class Mission {
  /// 任务项列表
  final List<MissionItem> items;

  /// 当前任务序号
  final int? currentSeq;

  /// 任务元数据
  final MissionMetadata metadata;

  Mission({
    required this.items,
    this.currentSeq,
    MissionMetadata? metadata,
  }) : metadata = metadata ??
            MissionMetadata(
              createdAt: DateTime.now(),
              modifiedAt: DateTime.now(),
            );

  /// 创建空任务
  factory Mission.empty() {
    return Mission(items: []);
  }

  /// 添加任务项
  Mission addItem(MissionItem item) {
    final newItems = List<MissionItem>.from(items);
    newItems.add(item);
    return Mission(
      items: newItems,
      currentSeq: currentSeq,
      metadata: metadata,
    );
  }

  /// 批量添加任务项（性能优化，避免循环调用addItem）
  Mission addItems(List<MissionItem> itemsToAdd) {
    if (itemsToAdd.isEmpty) {
      return this;
    }
    final newItems = List<MissionItem>.from(items);
    newItems.addAll(itemsToAdd);
    return Mission(
      items: newItems,
      currentSeq: currentSeq,
      metadata: metadata,
    );
  }

  /// 插入任务项
  Mission insertItem(int index, MissionItem item) {
    final newItems = List<MissionItem>.from(items);
    newItems.insert(index, item);
    // 更新序号
    final updatedItems = _updateSequences(newItems);
    return Mission(
      items: updatedItems,
      currentSeq: currentSeq,
      metadata: metadata,
    );
  }

  /// 更新任务项
  Mission updateItem(int index, MissionItem item) {
    final newItems = List<MissionItem>.from(items);
    if (index >= 0 && index < newItems.length) {
      final oldItem = newItems[index];
      // 保持原有的seq值（HOME点保持0，航点保持原有序号）
      newItems[index] = item.copyWith(seq: oldItem.seq);
    }
    return Mission(
      items: newItems,
      currentSeq: currentSeq,
      metadata: metadata,
    );
  }

  /// 删除任务项
  Mission removeItem(int index) {
    final newItems = List<MissionItem>.from(items);
    if (index >= 0 && index < newItems.length) {
      newItems.removeAt(index);
      // 更新序号
      final updatedItems = _updateSequences(newItems);
      return Mission(
        items: updatedItems,
        currentSeq: currentSeq,
        metadata: metadata,
      );
    }
    return this;
  }

  /// 移动任务项
  Mission moveItem(int fromIndex, int toIndex) {
    final newItems = List<MissionItem>.from(items);
    if (fromIndex >= 0 &&
        fromIndex < newItems.length &&
        toIndex >= 0 &&
        toIndex < newItems.length) {
      final item = newItems.removeAt(fromIndex);
      newItems.insert(toIndex, item);
      // 更新序号
      final updatedItems = _updateSequences(newItems);
      return Mission(
        items: updatedItems,
        currentSeq: currentSeq,
        metadata: metadata,
      );
    }
    return this;
  }

  /// 规划器编辑用：列表中若没有任何 seq==0 则整体编为 1..n；否则按 HOME(seq0)+航点 规则整理（与 [insertItem] 一致）。
  Mission normalizePlanningSequences() {
    if (items.isEmpty) return this;
    if (!items.any((e) => e.seq == 0)) {
      return Mission(
        items: [
          for (var i = 0; i < items.length; i++) items[i].copyWith(seq: i + 1),
        ],
        currentSeq: currentSeq,
        metadata: metadata,
      );
    }
    return Mission(
      items: _updateSequences(List<MissionItem>.from(items)),
      currentSeq: currentSeq,
      metadata: metadata,
    );
  }

  /// 更新所有任务项的序号
  /// 注意：HOME点（seq=0）保持不变，航点序号从1开始重新编号
  List<MissionItem> _updateSequences(List<MissionItem> items) {
    // 分离HOME点（seq=0）和航点（seq>0）
    final homePoints = items.where((item) => item.seq == 0).toList();
    final waypoints = items.where((item) => item.seq != 0).toList();

    // 重新编号航点：从1开始
    final renumberedWaypoints = waypoints.asMap().entries.map((entry) {
      return entry.value.copyWith(seq: entry.key + 1); // 从1开始编号
    }).toList();

    // 合并HOME点和重新编号的航点（HOME点在前）
    return [...homePoints, ...renumberedWaypoints];
  }

  /// 清除所有任务项
  Mission clear() {
    return Mission.empty();
  }

  /// 获取任务项数量
  int get count => items.length;

  /// 转换为JSON
  Map<String, dynamic> toJson() {
    return {
      'items': items.map((item) => item.toJson()).toList(),
      'currentSeq': currentSeq,
      'metadata': metadata.toJson(),
    };
  }

  /// 从JSON创建
  factory Mission.fromJson(Map<String, dynamic> json) {
    final itemsJson = json['items'] as List<dynamic>? ?? [];
    final items = itemsJson
        .map((itemJson) =>
            MissionItem.fromJson(itemJson as Map<String, dynamic>))
        .toList();

    return Mission(
      items: items,
      currentSeq: json['currentSeq'] as int?,
      metadata: json['metadata'] != null
          ? MissionMetadata.fromJson(json['metadata'] as Map<String, dynamic>)
          : MissionMetadata(),
    );
  }

  @override
  String toString() {
    return 'Mission(items: ${items.length}, currentSeq: $currentSeq)';
  }
}

/// 任务元数据
class MissionMetadata {
  /// 任务名称
  final String name;

  /// 创建时间
  final DateTime? createdAt;

  /// 最后修改时间
  final DateTime? modifiedAt;

  /// 描述
  final String? description;

  /// 高级设置：转弯/爬升/闭合/循环/结束行为/返航点/起始点等
  final MissionExecutionPolicy executionPolicy;

  /// 自定义返回点（WGS84）；当 executionPolicy.returnPoint=custom 时使用
  final double? customReturnLatitude;
  final double? customReturnLongitude;

  /// 自定义起始点（WGS84）；当 executionPolicy.startPoint=custom 时使用
  final double? customStartLatitude;
  final double? customStartLongitude;

  /// 起飞/降落盘旋模板参数（与「起飞盘旋」「下降盘旋」插入及起降盘旋参数面板一致）
  final MissionTakeoffLandingSettings takeoffLandingSettings;

  MissionMetadata({
    this.name = '未命名任务',
    DateTime? createdAt,
    DateTime? modifiedAt,
    this.description,
    MissionExecutionPolicy? executionPolicy,
    this.customReturnLatitude,
    this.customReturnLongitude,
    this.customStartLatitude,
    this.customStartLongitude,
    MissionTakeoffLandingSettings? takeoffLandingSettings,
  })  : createdAt = createdAt ?? DateTime.now(),
        modifiedAt = modifiedAt ?? DateTime.now(),
        executionPolicy = executionPolicy ?? MissionExecutionPolicy.defaults(),
        takeoffLandingSettings =
            takeoffLandingSettings ?? MissionTakeoffLandingSettings.defaults();

  /// 转换为JSON
  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'createdAt': createdAt?.toIso8601String(),
      'modifiedAt': modifiedAt?.toIso8601String(),
      'description': description,
      'executionPolicy': executionPolicy.toJson(),
      'customReturnLatitude': customReturnLatitude,
      'customReturnLongitude': customReturnLongitude,
      'customStartLatitude': customStartLatitude,
      'customStartLongitude': customStartLongitude,
      'takeoffLandingSettings': takeoffLandingSettings.toJson(),
    };
  }

  /// 从JSON创建
  factory MissionMetadata.fromJson(Map<String, dynamic> json) {
    return MissionMetadata(
      name: json['name'] as String? ?? AppText.ui('未命名任务'),
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String)
          : null,
      modifiedAt: json['modifiedAt'] != null
          ? DateTime.parse(json['modifiedAt'] as String)
          : null,
      description: json['description'] as String?,
      executionPolicy: json['executionPolicy'] != null
          ? MissionExecutionPolicy.fromJson(
              json['executionPolicy'] as Map<String, dynamic>,
            )
          : null,
      customReturnLatitude: (json['customReturnLatitude'] as num?)?.toDouble(),
      customReturnLongitude:
          (json['customReturnLongitude'] as num?)?.toDouble(),
      customStartLatitude: (json['customStartLatitude'] as num?)?.toDouble(),
      customStartLongitude: (json['customStartLongitude'] as num?)?.toDouble(),
      takeoffLandingSettings: MissionTakeoffLandingSettings.fromJson(
        json['takeoffLandingSettings'] as Map<String, dynamic>?,
      ),
    );
  }

  /// 复制并更新
  MissionMetadata copyWith({
    String? name,
    DateTime? createdAt,
    DateTime? modifiedAt,
    String? description,
    MissionExecutionPolicy? executionPolicy,
    double? customReturnLatitude,
    double? customReturnLongitude,
    bool clearCustomReturnCoordinates = false,
    double? customStartLatitude,
    double? customStartLongitude,
    MissionTakeoffLandingSettings? takeoffLandingSettings,
  }) {
    return MissionMetadata(
      name: name ?? this.name,
      createdAt: createdAt ?? this.createdAt,
      modifiedAt: modifiedAt ?? DateTime.now(),
      description: description ?? this.description,
      executionPolicy: executionPolicy ?? this.executionPolicy,
      customReturnLatitude: clearCustomReturnCoordinates
          ? null
          : (customReturnLatitude ?? this.customReturnLatitude),
      customReturnLongitude: clearCustomReturnCoordinates
          ? null
          : (customReturnLongitude ?? this.customReturnLongitude),
      customStartLatitude: customStartLatitude ?? this.customStartLatitude,
      customStartLongitude: customStartLongitude ?? this.customStartLongitude,
      takeoffLandingSettings:
          takeoffLandingSettings ?? this.takeoffLandingSettings,
    );
  }
}
