import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/providers/auth_provider.dart';
import 'package:agc_flutter/screens/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// 登录页协议拦截的回归测试。
///
/// 背景：协议勾选栏原先贴在页面最底部，会被麦克风权限等 SnackBar 完全遮挡；
/// 用户看不到勾选框，点「登录」时被 `_ensureAgreed()` 静默 return，
/// 表现为「登录没有任何反应 / 直接报错」，App Store 审核据此判 2.1(a)。
///
/// 这里锁死三件事：
/// 1. 协议栏必须位于表单滚动区内（不会被底部提示条盖住）；
/// 2. 未勾选点登录时必须弹出可交互的模态确认，而不是静默失败；
/// 3. 点「同意并继续」后视为已同意，并继续本次登录流程。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpLogin(WidgetTester tester,
      {bool floating = false, VoidCallback? onSkip}) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>(
        create: (_) => AuthProvider(),
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: floating
                ? SizedBox(height: 700, child: LoginScreen(floating: true, onSkip: onSkip))
                : const LoginScreen(),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('协议勾选栏位于滚动区内，不贴页面底部', (tester) async {
    await pumpLogin(tester);

    final agreement = find.text('我已阅读并同意');
    expect(agreement, findsOneWidget);

    // 必须在滚动容器内：底部固定布局会被 SnackBar 覆盖。
    expect(
      find.ancestor(of: agreement, matching: find.byType(SingleChildScrollView)),
      findsWidgets,
    );
  });

  testWidgets('未勾选点登录：弹出模态确认而不是静默失败', (tester) async {
    await pumpLogin(tester);

    final loginButton = find.widgetWithText(FilledButton, '登录');
    expect(loginButton, findsOneWidget);

    await tester.tap(loginButton);
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('同意用户协议'), findsOneWidget);
    expect(find.text('同意并继续'), findsOneWidget);
  });

  testWidgets('点同意后视为已同意，并继续登录流程', (tester) async {
    await pumpLogin(tester);

    await tester.tap(find.widgetWithText(FilledButton, '登录'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('同意并继续'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    // 自定义勾选框：同意后出现对勾图标
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);

    // 继续走登录：账号密码为空 → 提示输入，而不是毫无反馈。
    expect(find.text('请输入邮箱/手机号和密码'), findsOneWidget);
  });

  testWidgets('floating 模式可渲染且带跳过入口', (tester) async {
    await pumpLogin(tester, floating: true, onSkip: () {});
    expect(find.text('暂不登录'), findsOneWidget);
    expect(find.text('我已阅读并同意'), findsOneWidget);
  });

  testWidgets('iPad 竖屏与手机小屏均无布局溢出', (tester) async {
    for (final size in const [Size(820, 1180), Size(390, 844)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider(),
          child: const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: LoginScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'size=$size');
      expect(find.text('我已阅读并同意'), findsOneWidget);
    }
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  });
}
