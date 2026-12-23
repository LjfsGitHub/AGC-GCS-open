import 'package:flutter/material.dart';

/// IndexedStack 子页槽：已访问过的 Tab 保 State，非激活时由子页主动跳过重内容构建。
class FcSettingsPanelSlot extends StatefulWidget {
  const FcSettingsPanelSlot({
    super.key,
    required this.isActive,
    required this.builder,
  });

  final bool isActive;
  final Widget Function(BuildContext context, bool isActive) builder;

  @override
  State<FcSettingsPanelSlot> createState() => _FcSettingsPanelSlotState();
}

class _FcSettingsPanelSlotState extends State<FcSettingsPanelSlot>
    with AutomaticKeepAliveClientMixin {
  bool _visited = false;

  @override
  bool get wantKeepAlive => _visited;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (widget.isActive) {
      _visited = true;
    }
    if (!_visited && !widget.isActive) {
      return const SizedBox.shrink();
    }
    return TickerMode(
      enabled: widget.isActive,
      child: Offstage(
        offstage: !widget.isActive,
        child: widget.builder(context, widget.isActive),
      ),
    );
  }
}
