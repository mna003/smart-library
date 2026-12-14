import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_library/screens/auth/splash_screen.dart';
import 'package:smart_library/utils/app_theme.dart';
import 'package:smart_library/widgets/brand_widgets.dart';

void main() {
  setUpAll(() async {
    final materialIcons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await materialIcons.load();
    final inter = FontLoader(AppTheme.fontFamily)
      ..addFont(rootBundle.load('assets/fonts/inter/Inter-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/inter/Inter-Medium.ttf'))
      ..addFont(rootBundle.load('assets/fonts/inter/Inter-SemiBold.ttf'))
      ..addFont(rootBundle.load('assets/fonts/inter/Inter-Bold.ttf'));
    await inter.load();
  });

  testWidgets('Golden Bookmark lockup renders in light and dark themes', (
    tester,
  ) async {
    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: Center(
              child: SmartLibraryBrand(
                layout: BrandLockupLayout.horizontal,
                showTagline: true,
              ),
            ),
          ),
        ),
      );
      expect(find.byType(GoldenBookmarkMark), findsOneWidget);
      expect(find.text('Smart Library'), findsOneWidget);
      expect(find.text('Discover. Learn. Grow.'), findsOneWidget);
      expect(find.bySemanticsLabel('Golden Bookmark logo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('compact brand header fits phone, tablet and landscape widths', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    for (final size in [
      const Size(320, 640),
      const Size(360, 740),
      const Size(390, 844),
      const Size(430, 932),
      const Size(600, 800),
      const Size(800, 1024),
      const Size(800, 400),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.6)),
            child: child!,
          ),
          home: Scaffold(
            appBar: AppBar(
              title: const AppHeader(eyebrow: 'LIBRARIAN WORKSPACE'),
            ),
            body: const SmartLibraryBrand(showTagline: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Smart Library'), findsNWidgets(2));
      expect(tester.takeException(), isNull, reason: 'layout $size');
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('Flutter splash animates brand and honors reduced motion', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: SplashScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Smart Library'), findsOneWidget);
    expect(find.text('Discover. Learn. Grow.'), findsOneWidget);
    expect(find.byType(GoldenBookmarkMark), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: const SplashScreen(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Smart Library'), findsOneWidget);
    final logoOpacity = tester.widget<Opacity>(
      find
          .ancestor(
            of: find.byType(GoldenBookmarkMark),
            matching: find.byType(Opacity),
          )
          .first,
    );
    expect(logoOpacity.opacity, 1);
    expect(
      tester
          .widget<Transform>(find.byKey(const ValueKey('splash-logo-scale')))
          .transform
          .getMaxScaleOnAxis(),
      1,
    );
    expect(tester.takeException(), isNull);

    tester.view.devicePixelRatio = 1;
    for (final size in [
      const Size(320, 640),
      const Size(360, 740),
      const Size(390, 844),
      const Size(430, 932),
      const Size(600, 800),
      const Size(800, 1024),
      const Size(800, 400),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: const TextScaler.linear(1.6),
            ),
            child: child!,
          ),
          home: const SplashScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'splash layout $size');
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('Obsidian and Ivory splash final frames match reviewed goldens', (
    tester,
  ) async {
    for (final entry in [
      ('light', AppTheme.lightTheme),
      ('dark', AppTheme.darkTheme),
    ]) {
      await tester.pumpWidget(
        MaterialApp(theme: entry.$2, home: const SplashScreen()),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(SplashScreen),
        matchesGoldenFile('goldens/splash_${entry.$1}.png'),
      );
      expect(tester.takeException(), isNull);
    }
  });

  test('production SVG and raster branding assets are bundled', () async {
    for (final asset in [
      'assets/branding/golden_bookmark_master.svg',
      'assets/branding/golden_bookmark_dark.svg',
      'assets/branding/golden_bookmark_light.svg',
      'assets/branding/golden_bookmark_monochrome.svg',
      'assets/branding/brand_lockup_horizontal_dark.svg',
      'assets/branding/brand_lockup_horizontal_light.svg',
      'assets/branding/brand_lockup_centered_dark.svg',
      'assets/branding/brand_lockup_centered_light.svg',
      'assets/branding/golden_bookmark_symbol_dark.png',
      'assets/branding/golden_bookmark_symbol_light.png',
      'assets/branding/square_launcher_master.png',
      'assets/branding/adaptive_foreground_master.png',
      'assets/branding/monochrome_icon_master.png',
    ]) {
      final data = await rootBundle.load(asset);
      expect(data.lengthInBytes, greaterThan(100), reason: asset);
    }
  });
}
