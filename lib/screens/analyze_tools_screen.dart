import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../providers/telemetry_provider.dart';
import '../services/mavlink_inspector_service.dart';
import '../theme/agc_tokens.dart';
import 'mavlink_inspector_screen.dart';
import 'vibration_analyze_screen.dart';

/// 分析工具全屏页：顶部 Tab + 下方内容。
class AnalyzeToolsScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const AnalyzeToolsScreen({super.key, this.onBack});

  @override
  State<AnalyzeToolsScreen> createState() => _AnalyzeToolsScreenState();
}

class _AnalyzeToolsScreenState extends State<AnalyzeToolsScreen>
    with SingleTickerProviderStateMixin {
  /// dispose 用的缓存引用（initState 里赋值）。
  TelemetryProvider? _telemetry;

  late TabController _tabController;
  final Set<int> _visitedTabs = {0};

  @override
  void initState() {
    super.initState();
    _telemetry = context.read<TelemetryProvider>();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_onTabChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncMavlinkInspectorEnabled();
    });
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging) return;
    if (!_visitedTabs.contains(_tabController.index)) {
      setState(() => _visitedTabs.add(_tabController.index));
    }
    _syncMavlinkInspectorEnabled();
  }

  void _syncMavlinkInspectorEnabled() {
    try {
      final tp = context.read<TelemetryProvider>();
      tp.mavlinkInspectorService.setEnabled(_tabController.index == 0);
    } catch (_) {}
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    // 用 initState 缓存的引用：dispose 里 context.read 会抛异常被吞，
    // 检查器的 setEnabled(false) 就白写了（退出后仍在收包）。
    _telemetry?.mavlinkInspectorService.setEnabled(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    // 只订阅连接状态；遥测高频 notify 不再重建整页（2026-11-30 G1-7）。
    final connected = context.select<TelemetryProvider, bool>(
        (provider) => provider.connectionService.isConnected);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(loc.analyzeToolsTitle),
        leading:
            widget.onBack != null ? BackButton(onPressed: widget.onBack) : null,
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          indicatorColor: scheme.primary,
          labelColor: scheme.onSurface,
          unselectedLabelColor: scheme.onSurfaceVariant,
          tabs: [
            Tab(text: loc.mavlinkInspectorTitle),
            Tab(text: loc.vibrationAnalyzeTitle),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!connected)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Text(
                  loc.analyzeToolsRequiresConnection,
                  style: const TextStyle(
                    color: AgcStatus.warning,
                    fontSize: AgcType.bodySmall,
                  ),
                ),
              ),
            Expanded(child: _buildContent(loc)),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(AppLocalizations loc) {
    return AnimatedBuilder(
      animation: _tabController,
      builder: (context, _) {
        return IndexedStack(
          index: _tabController.index,
          children: [
            ChangeNotifierProvider<MavlinkInspectorService>.value(
              value: context.read<TelemetryProvider>().mavlinkInspectorService,
              child: const MavlinkInspectorScreen(),
            ),
            _visitedTabs.contains(1)
                ? ChangeNotifierProvider.value(
                    value: context.read<TelemetryProvider>().vibrationProvider,
                    child: const VibrationAnalyzeScreen(),
                  )
                : const SizedBox.shrink(),
          ],
        );
      },
    );
  }
}
