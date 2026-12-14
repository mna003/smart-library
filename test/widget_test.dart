import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_library/utils/app_theme.dart';
import 'package:smart_library/widgets/auth_page_layout.dart';
import 'package:smart_library/widgets/custom_button.dart';

void main() {
  testWidgets('shows branded sign-in content and an enabled action', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: AuthPageLayout(
          title: 'Welcome back',
          subtitle: 'Sign in to continue to your library.',
          child: CustomButton(label: 'Sign in', onPressed: () {}),
        ),
      ),
    );

    expect(find.text('Smart Library'), findsOneWidget);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets('auth content remains scrollable with keyboard and larger text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: AuthPageLayout(
          title: 'Create your account',
          subtitle: 'Finish your details.',
          child: Column(
            children: [
              const TextField(decoration: InputDecoration(labelText: 'Email')),
              const SizedBox(height: 420),
              CustomButton(label: 'Continue', onPressed: () {}),
            ],
          ),
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.2)),
          child: child!,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(800, 400);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: AuthPageLayout(
          title: 'Create your account',
          subtitle: 'Finish your details.',
          child: Column(
            children: [
              const TextField(decoration: InputDecoration(labelText: 'Email')),
              CustomButton(label: 'Continue', onPressed: () {}),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    tester.view.resetViewInsets();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
