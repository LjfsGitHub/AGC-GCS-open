import 'package:flutter/material.dart';

class MobilePageScaffold extends StatelessWidget {
  const MobilePageScaffold({
    super.key,
    this.appBar,
    required this.body,
    this.bottomBar,
    this.padding = const EdgeInsets.all(12),
    this.backgroundColor,
  });

  final PreferredSizeWidget? appBar;
  final Widget body;
  final Widget? bottomBar;
  final EdgeInsetsGeometry padding;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final safeBottom = mediaQuery.viewPadding.bottom;
    final keyboardBottom = mediaQuery.viewInsets.bottom;
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: appBar,
      body: SafeArea(
        top: false,
        child: Padding(
          padding: padding,
          child: body,
        ),
      ),
      bottomNavigationBar: bottomBar == null
          ? null
          : AnimatedPadding(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              padding: EdgeInsets.only(
                bottom: keyboardBottom > 0 ? keyboardBottom : safeBottom,
              ),
              child: SafeArea(
                top: false,
                child: bottomBar!,
              ),
            ),
    );
  }
}
