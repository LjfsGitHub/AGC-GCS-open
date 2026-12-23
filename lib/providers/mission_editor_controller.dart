import 'package:flutter/foundation.dart';

import '../models/mission.dart';

/// 任务规划编辑态与 [TelemetryProvider.missionFromFc] 飞控快照分离的锚点（渐进迁移用）。
///
/// 当前由 [MissionPlanningEmbedded] 在每次 [_mission] 变更后 [absorbDraft] 同步草稿引用；
/// 后续可将地图嵌入层改为 [Selector]/[ListenableBuilder] 仅监听本控制器，减少全量 [TelemetryProvider] 广播。
class MissionEditorController extends ChangeNotifier {
  Mission _draft = Mission.empty();

  Mission get draft => _draft;

  void absorbDraft(Mission mission) {
    _draft = mission;
    notifyListeners();
  }
}
