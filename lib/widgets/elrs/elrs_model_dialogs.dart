import 'package:flutter/material.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../../elrs/model/elrs_channel_models.dart';
import '../../services/storage_service.dart';
import '../../elrs/elrs_rc_pipeline.dart';
import '../../utils/app_text.dart';

const _mixSources = ['roll', 'pitch', 'throttle', 'yaw'];

/// 通道混合（每路主源）。
Future<void> showElrsChannelMixDialog(
    BuildContext context, StorageService storage) async {
  final l10n = AppLocalizations.of(context)!;
  final isZh =
      Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
  String sourceLabel(String source) {
    if (!isZh) return source;
    switch (source) {
      case 'roll':
        return AppText.ui('横滚');
      case 'pitch':
        return AppText.ui('俯仰');
      case 'throttle':
        return AppText.ui('油门');
      case 'yaw':
        return AppText.ui('偏航');
      default:
        return source;
    }
  }
  await storage.init();
  if (!context.mounted) return;
  var mix = ElrsChannelMixConfigV1.fromJsonString(
      storage.getString(ElrsRcStorageKeys.mix));

  await showDialog<void>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setLocal) {
          return AlertDialog(
            title: Text(l10n.elrsChannelMixTitle),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(4, (i) {
                  final list = mix.perChannel[i];
                  final cur = (list != null && list.isNotEmpty)
                      ? list.first.sourceId
                      : _mixSources[i];
                  return ListTile(
                    title: Text('CH${i + 1}'),
                    trailing: DropdownButton<String>(
                      value: cur,
                      items: _mixSources
                          .map(
                              (s) => DropdownMenuItem(value: s, child: Text(sourceLabel(s))))
                          .toList(),
                      onChanged: (v) {
                        if (v == null) return;
                        final m =
                            Map<int, List<ElrsMixSource>>.from(mix.perChannel);
                        m[i] = [ElrsMixSource(sourceId: v, weight: 100)];
                        mix = ElrsChannelMixConfigV1(perChannel: m);
                        setLocal(() {});
                      },
                    ),
                  );
                }),
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(l10n.cancel)),
              FilledButton(
                onPressed: () async {
                  await storage.setString(
                      ElrsRcStorageKeys.mix, mix.toJsonString());
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: Text(l10n.save),
              ),
            ],
          );
        },
      );
    },
  );
}

/// 通道输出对话框（CH1–4 极值与反向）。
Future<void> showElrsChannelOutputDialog(
    BuildContext context, StorageService storage) async {
  final l10n = AppLocalizations.of(context)!;
  final isZh =
      Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
  await storage.init();
  final base = ElrsChannelOutputConfigV1.fromJsonString(
      storage.getString(ElrsRcStorageKeys.output));
  final minC = List.generate(
      4, (i) => TextEditingController(text: '${base.rows[i]?.minUs ?? 172}'));
  final maxC = List.generate(
      4, (i) => TextEditingController(text: '${base.rows[i]?.maxUs ?? 1811}'));
  var rev = List.generate(4, (i) => base.rows[i]?.reverse ?? false);
  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setLocal) {
          return AlertDialog(
            title: Text(l10n.elrsChannelOutputTitle),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(4, (i) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 56,
                          child: Text('CH${i + 1}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                        Expanded(
                          child: TextField(
                            decoration: InputDecoration(
                                labelText: isZh ? AppText.tr('最小值 µs', 'Min µs') : 'min µs',
                                isDense: true),
                            controller: minC[i],
                            keyboardType: TextInputType.number,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: TextField(
                            decoration: InputDecoration(
                                labelText: isZh ? AppText.tr('最大值 µs', 'Max µs') : 'max µs',
                                isDense: true),
                            controller: maxC[i],
                            keyboardType: TextInputType.number,
                          ),
                        ),
                        DropdownButton<bool>(
                          value: rev[i],
                          items: [
                            DropdownMenuItem(
                                value: false, child: Text(l10n.elrsForward)),
                            DropdownMenuItem(
                                value: true, child: Text(l10n.elrsReverse)),
                          ],
                          onChanged: (v) {
                            if (v == null) return;
                            rev[i] = v;
                            setLocal(() {});
                          },
                        ),
                      ],
                    ),
                  );
                }),
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(l10n.cancel)),
              FilledButton(
                onPressed: () async {
                  final m = <int, ElrsChannelOutputRow>{};
                  for (var i = 0; i < 4; i++) {
                    final a = int.tryParse(minC[i].text) ?? 172;
                    final b = int.tryParse(maxC[i].text) ?? 1811;
                    m[i] = ElrsChannelOutputRow(
                      minUs: a.clamp(172, 1810),
                      maxUs: b.clamp(173, 1811),
                      reverse: rev[i],
                    );
                  }
                  final cfg = ElrsChannelOutputConfigV1(rows: m);
                  await storage.setString(
                      ElrsRcStorageKeys.output, cfg.toJsonString());
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: Text(l10n.save),
              ),
            ],
          );
        },
      );
    },
  );
}

/// 通道输入（比例 / 指数 / 死区）。
Future<void> showElrsChannelInputDialog(
    BuildContext context, StorageService storage) async {
  final l10n = AppLocalizations.of(context)!;
  final isZh =
      Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
  String axisText(String en) {
    if (!isZh) return en;
    switch (en) {
      case 'Roll':
        return AppText.ui('横滚');
      case 'Pitch':
        return AppText.ui('俯仰');
      case 'Yaw':
        return AppText.ui('偏航');
      case 'Throttle':
        return AppText.ui('油门');
      default:
        return en;
    }
  }
  await storage.init();
  if (!context.mounted) return;
  var cfg = ElrsChannelInputConfigV1.fromJsonString(
      storage.getString(ElrsRcStorageKeys.input));

  Future<void> editAxis(String title, ElrsAxisInput current,
      void Function(ElrsAxisInput v) apply) async {
    final ratioC =
        TextEditingController(text: (current.ratio * 100).round().toString());
    final expoC =
        TextEditingController(text: (current.expo * 100).round().toString());
    final dzC = TextEditingController(
        text: (current.deadzone * 100).round().toString());
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                decoration: InputDecoration(labelText: l10n.elrsRatio),
                controller: ratioC),
            TextField(
                decoration: InputDecoration(labelText: l10n.elrsExpo),
                controller: expoC),
            TextField(
                decoration: InputDecoration(labelText: l10n.elrsDeadzone),
                controller: dzC),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: Text(l10n.cancel)),
          FilledButton(
            onPressed: () {
              apply(ElrsAxisInput(
                ratio: (int.tryParse(ratioC.text) ?? 100) / 100.0,
                expo: (int.tryParse(expoC.text) ?? 0) / 100.0,
                deadzone: (int.tryParse(dzC.text) ?? 5) / 100.0,
              ));
              Navigator.pop(ctx);
            },
            child: Text(l10n.save),
          ),
        ],
      ),
    );
  }

  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setLocal) {
          return AlertDialog(
            title: Text(l10n.elrsChannelInputTitle),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    title: Text(axisText('Roll')),
                    subtitle: Text(
                        '${cfg.roll.ratio} / ${cfg.roll.expo} / ${cfg.roll.deadzone}'),
                    onTap: () async {
                      await editAxis(axisText('Roll'), cfg.roll, (v) {
                        cfg = ElrsChannelInputConfigV1(
                          roll: v,
                          pitch: cfg.pitch,
                          yaw: cfg.yaw,
                          throttle: cfg.throttle,
                          arm: cfg.arm,
                        );
                        setLocal(() {});
                      });
                    },
                  ),
                  ListTile(
                    title: Text(axisText('Pitch')),
                    subtitle: Text(
                        '${cfg.pitch.ratio} / ${cfg.pitch.expo} / ${cfg.pitch.deadzone}'),
                    onTap: () async {
                      await editAxis(axisText('Pitch'), cfg.pitch, (v) {
                        cfg = ElrsChannelInputConfigV1(
                          roll: cfg.roll,
                          pitch: v,
                          yaw: cfg.yaw,
                          throttle: cfg.throttle,
                          arm: cfg.arm,
                        );
                        setLocal(() {});
                      });
                    },
                  ),
                  ListTile(
                    title: Text(axisText('Yaw')),
                    subtitle: Text(
                        '${cfg.yaw.ratio} / ${cfg.yaw.expo} / ${cfg.yaw.deadzone}'),
                    onTap: () async {
                      await editAxis(axisText('Yaw'), cfg.yaw, (v) {
                        cfg = ElrsChannelInputConfigV1(
                          roll: cfg.roll,
                          pitch: cfg.pitch,
                          yaw: v,
                          throttle: cfg.throttle,
                          arm: cfg.arm,
                        );
                        setLocal(() {});
                      });
                    },
                  ),
                  ListTile(
                    title: Text(axisText('Throttle')),
                    subtitle: Text(
                        '${cfg.throttle.ratio} / ${cfg.throttle.expo} / ${cfg.throttle.deadzone}'),
                    onTap: () async {
                      await editAxis(axisText('Throttle'), cfg.throttle, (v) {
                        cfg = ElrsChannelInputConfigV1(
                          roll: cfg.roll,
                          pitch: cfg.pitch,
                          yaw: cfg.yaw,
                          throttle: v,
                          arm: cfg.arm,
                        );
                        setLocal(() {});
                      });
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(l10n.cancel)),
              FilledButton(
                onPressed: () async {
                  await storage.setString(
                      ElrsRcStorageKeys.input, cfg.toJsonString());
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: Text(l10n.save),
              ),
            ],
          );
        },
      );
    },
  );
}

/// 摇杆微调。
Future<void> showElrsStickTrimDialog(
    BuildContext context, StorageService storage) async {
  final l10n = AppLocalizations.of(context)!;
  await storage.init();
  if (!context.mounted) return;
  var trim =
      ElrsStickTrimV1.fromJsonString(storage.getString(ElrsRcStorageKeys.trim));
  await showDialog<void>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setLocal) {
          Widget trimRow(
              String label, double Function() get, void Function(double) set) {
            return Row(
              children: [
                SizedBox(width: 72, child: Text(label)),
                IconButton(
                  icon: const Icon(Icons.remove),
                  onPressed: () {
                    set((get() - 0.02).clamp(-0.2, 0.2));
                    setLocal(() {});
                  },
                ),
                Text(get().toStringAsFixed(2)),
                IconButton(
                  icon: const Icon(Icons.add),
                  onPressed: () {
                    set((get() + 0.02).clamp(-0.2, 0.2));
                    setLocal(() {});
                  },
                ),
              ],
            );
          }

          return AlertDialog(
            title: Text(l10n.elrsStickTrimTitle),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                trimRow(
                  l10n.elrsTrimThrottle,
                  () => trim.leftY,
                  (nv) => trim = ElrsStickTrimV1(
                      leftX: trim.leftX,
                      leftY: nv,
                      rightX: trim.rightX,
                      rightY: trim.rightY),
                ),
                trimRow(
                  l10n.elrsTrimYaw,
                  () => trim.leftX,
                  (nv) => trim = ElrsStickTrimV1(
                      leftX: nv,
                      leftY: trim.leftY,
                      rightX: trim.rightX,
                      rightY: trim.rightY),
                ),
                trimRow(
                  l10n.elrsTrimPitch,
                  () => trim.rightY,
                  (nv) => trim = ElrsStickTrimV1(
                      leftX: trim.leftX,
                      leftY: trim.leftY,
                      rightX: trim.rightX,
                      rightY: nv),
                ),
                trimRow(
                  l10n.elrsTrimRoll,
                  () => trim.rightX,
                  (nv) => trim = ElrsStickTrimV1(
                      leftX: trim.leftX,
                      leftY: trim.leftY,
                      rightX: nv,
                      rightY: trim.rightY),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () {
                    trim = const ElrsStickTrimV1();
                    setLocal(() {});
                  },
                  child: Text(l10n.elrsReset),
                ),
              ],
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(l10n.cancel)),
              FilledButton(
                onPressed: () async {
                  await storage.setString(
                      ElrsRcStorageKeys.trim, trim.toJsonString());
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: Text(l10n.save),
              ),
            ],
          );
        },
      );
    },
  );
}
