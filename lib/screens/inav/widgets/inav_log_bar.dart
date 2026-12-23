import 'package:flutter/material.dart';
import '../../../theme/agc_tokens.dart';

/// 配置器左下角的日志面板（官方 `index.html:174-180` 的 `#log` + `#showlog`）。
///
/// 官方把「切换档位 / 设备重启 / EEPROM 已保存 / 加载配置」这类消息写进这块
/// 面板，用户能回看刚才发生了什么。我方此前只有 `debugPrint`，界面上看不到。
///
/// 用进程级单例：页面/provider 都不需要持有它，静态 [log] 直接写。
class InavLog extends ChangeNotifier {
  InavLog._();

  static final InavLog instance = InavLog._();

  /// 最多保留的条数（官方 DOM 也只留最近若干行）。
  static const int maxLines = 200;

  final List<InavLogEntry> _entries = <InavLogEntry>[];

  List<InavLogEntry> get entries => List.unmodifiable(_entries);

  void log(String message) {
    if (message.trim().isEmpty) return;
    final now = DateTime.now();
    _entries.add(InavLogEntry(
      time: '${now.hour.toString().padLeft(2, '0')}:'
          '${now.minute.toString().padLeft(2, '0')}:'
          '${now.second.toString().padLeft(2, '0')}',
      message: message,
    ));
    if (_entries.length > maxLines) {
      _entries.removeRange(0, _entries.length - maxLines);
    }
    notifyListeners();
  }

  void clear() {
    _entries.clear();
    notifyListeners();
  }
}

class InavLogEntry {
  final String time;
  final String message;

  const InavLogEntry({required this.time, required this.message});
}

/// 底部日志条：收起时只有一行（最新消息），点一下展开成可滚动的列表。
///
/// 三端：高度固定，展开态用 `ListView` 滚动，390 窄屏也不会溢出。
class InavLogBar extends StatefulWidget {
  const InavLogBar({super.key});

  @override
  State<InavLogBar> createState() => _InavLogBarState();
}

class _InavLogBarState extends State<InavLogBar> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: InavLog.instance,
      builder: (context, _) {
        final entries = InavLog.instance.entries;
        final latest = entries.isEmpty ? '' : entries.last.message;
        return Container(
          decoration: const BoxDecoration(
            color: Color(0xFF2A2A2A),
            border: Border(top: BorderSide(color: Color(0xFF1E1E1E))),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: () => setState(() => _open = !_open),
                child: SizedBox(
                  height: 20,
                  child: Row(
                    children: [
                      const SizedBox(width: 8),
                      Icon(_open ? Icons.expand_more : Icons.expand_less,
                          size: 13, color: const Color(0xFF9E9E9E)),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          latest.isEmpty
                              ? (Localizations.localeOf(context)
                                      .languageCode
                                      .startsWith('zh')
                                  ? '日志'
                                  : 'Log')
                              : latest,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: AgcType.micro, color: Color(0xFFBDBDBD)),
                        ),
                      ),
                      if (_open)
                        InkWell(
                          onTap: InavLog.instance.clear,
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 6),
                            child: Icon(Icons.delete_outline,
                                size: 12, color: Color(0xFF9E9E9E)),
                          ),
                        ),
                      const SizedBox(width: 6),
                    ],
                  ),
                ),
              ),
              if (_open)
                SizedBox(
                  height: 96,
                  child: ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                    itemCount: entries.length,
                    itemBuilder: (context, i) {
                      final e = entries[entries.length - 1 - i];
                      return Text(
                        '${e.time}  ${e.message}',
                        style: const TextStyle(
                            fontSize: AgcType.micro, color: Color(0xFFCFCFCF)),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
