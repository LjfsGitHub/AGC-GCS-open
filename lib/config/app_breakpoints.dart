import 'package:flutter/material.dart';

class AppBreakpoints {
  AppBreakpoints._();

  static const double phoneCompact = 360;
  static const double phone = 600;
  static const double tablet = 1024;

  static bool isPhoneCompact(BuildContext context) =>
      MediaQuery.sizeOf(context).width < phoneCompact;

  static bool isPhone(BuildContext context) =>
      MediaQuery.sizeOf(context).width < phone;

  static bool isTablet(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return width >= phone && width < tablet;
  }

  static bool isDesktop(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= tablet;

  static bool isCompactHeight(BuildContext context) =>
      MediaQuery.sizeOf(context).height < 560;
}
