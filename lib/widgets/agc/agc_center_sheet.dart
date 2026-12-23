import 'package:flutter/material.dart';

import '../../theme/agc_tokens.dart';

/// 居中模态弹窗（全应用统一替代 [showModalBottomSheet]）。
///
/// 默认在小屏上超出 [maxHeightFactor] 时由外层 [SingleChildScrollView] 滚动。
/// 若 [builder] 返回自带滚动的 [ListView] 等，请设 [scrollable] 为 false，
/// 并在 builder 内用 [agcCenterSheetMaxHeight] 约束高度。
Future<T?> showAgcCenterSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool useRootNavigator = false,
  bool scrollable = true,
  double? maxWidth,
  double maxHeightFactor = 0.86,
  Color? backgroundColor,
  bool backgroundTransparent = false,
  EdgeInsets? insetPadding,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    useRootNavigator: useRootNavigator,
    builder: (dialogContext) {
      final size = MediaQuery.sizeOf(dialogContext);
      final viewInsets = MediaQuery.viewInsetsOf(dialogContext);
      final horizontal = size.width > 900 ? 96.0 : 24.0;
      final vertical = size.height > 620 ? 48.0 : 24.0;
      final maxW =
          maxWidth ?? (size.width - horizontal * 2).clamp(280.0, 720.0);
      final maxH = size.height * maxHeightFactor - viewInsets.vertical;

      Widget body = Builder(builder: builder);

      if (scrollable) {
        body = SingleChildScrollView(
          padding: EdgeInsets.only(bottom: viewInsets.bottom),
          child: body,
        );
      }

      final constrained = ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW, maxHeight: maxH),
        child: body,
      );

      final padding = insetPadding ??
          EdgeInsets.symmetric(horizontal: horizontal, vertical: vertical);

      if (backgroundTransparent) {
        return Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: padding,
          child: constrained,
        );
      }

      return Dialog(
        backgroundColor: backgroundColor ?? AgcSurface.panel(dialogContext),
        insetPadding: padding,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: AgcSpaceColors.lineStrong),
        ),
        child: constrained,
      );
    },
  );
}

/// 居中弹窗内容区可用最大高度（供自带 [ListView] 的 builder 使用）。
double agcCenterSheetMaxHeight(BuildContext context, {double factor = 0.86}) {
  final size = MediaQuery.sizeOf(context);
  final viewInsets = MediaQuery.viewInsetsOf(context);
  return size.height * factor - viewInsets.vertical;
}
