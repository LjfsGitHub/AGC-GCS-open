import 'package:flutter/material.dart';
import '../config/app_theme.dart';

/// 与快速设置-机架预设一致的「飞控正在重启 / 正在导入剩余参数」持久化等待对话框
/// 用于：下载网络配置、全部参数导入 等根参数→重启→剩余参数 流程
/// [progressNotifier] 可选，0.0~1.0 表示导入进度，非 null 时显示进度条
/// [progressLabelNotifier] 可选，如 "500 / 1456"
class RebootWaitingOverlayDialog extends StatelessWidget {
  final ValueNotifier<String> primaryText;
  final String secondaryText;
  final ValueNotifier<double?>? progressNotifier;
  final ValueNotifier<String?>? progressLabelNotifier;

  const RebootWaitingOverlayDialog({
    super.key,
    required this.primaryText,
    required this.secondaryText,
    this.progressNotifier,
    this.progressLabelNotifier,
  });

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    return AlertDialog(
      content: ValueListenableBuilder<String>(
        valueListenable: primaryText,
        builder: (_, msg, __) {
          final hasProgress =
              progressNotifier != null || progressLabelNotifier != null;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasProgress && progressNotifier != null)
                ValueListenableBuilder<double?>(
                  valueListenable: progressNotifier!,
                  builder: (_, progress, __) {
                    if (progress != null && progress >= 0 && progress <= 1) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          LinearProgressIndicator(value: progress),
                          if (progressLabelNotifier != null)
                            ValueListenableBuilder<String?>(
                              valueListenable: progressLabelNotifier!,
                              builder: (_, label, __) => Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  label ?? '',
                                  style: TextStyle(
                                    color: glass.textSecondary,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ),
                          const SizedBox(height: 16),
                        ],
                      );
                    }
                    return const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 24),
                      ],
                    );
                  },
                )
              else
                const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 24),
                  ],
                ),
              Text(
                msg,
                style: TextStyle(
                  color: glass.textPrimary,
                  fontSize: 16,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                secondaryText,
                style: TextStyle(
                  color: glass.textSecondary,
                  fontSize: 14,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          );
        },
      ),
    );
  }
}
