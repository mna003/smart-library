import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_library/utils/app_navigation.dart';
import 'package:smart_library/utils/app_theme.dart';

void main() {
  test(
    'Flutter registers and loads all four bundled Inter font weights',
    () async {
      final manifest = jsonDecode(
        await rootBundle.loadString('FontManifest.json'),
      ) as List<dynamic>;
      final inter = manifest.cast<Map<String, dynamic>>().singleWhere(
        (family) => family['family'] == 'Inter',
      );
      final faces = (inter['fonts'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(faces.map((face) => face['weight']).toSet(), {400, 500, 600, 700});
      for (final face in faces) {
        final data = await rootBundle.load(face['asset'] as String);
        expect(data.lengthInBytes, greaterThan(100000));
      }
    },
  );

  test(
    'light and dark themes use the Inter family and readable color pairs',
    () {
      expect(AppTheme.lightTheme.textTheme.bodyMedium?.fontFamily, 'Inter');
      expect(AppTheme.darkTheme.textTheme.bodyMedium?.fontFamily, 'Inter');
      expect(AppTheme.darkTheme.brightness, Brightness.dark);
      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        final foreground = theme.colorScheme.onSurface;
        final background = theme.colorScheme.surface;
        final light = [
          foreground.computeLuminance(),
          background.computeLuminance(),
        ]..sort((a, b) => b.compareTo(a));
        expect(
          (light.first + 0.05) / (light.last + 0.05),
          greaterThanOrEqualTo(4.5),
        );
      }
    },
  );

  test(
    'dark surfaces separate clearly and primary actions use accessible gold',
    () {
      double contrast(Color a, Color b) {
        final values = [a.computeLuminance(), b.computeLuminance()]
          ..sort((a, b) => b.compareTo(a));
        return (values.first + .05) / (values.last + .05);
      }

      expect(AppTheme.darkBackground, const Color(0xFF080808));
      expect(AppTheme.darkSurface, const Color(0xFF121212));
      expect(AppTheme.darkElevatedSurface, const Color(0xFF1C1C1C));
      expect(AppTheme.darkSurface, isNot(AppTheme.darkElevatedSurface));
      expect(
        AppTheme.lightTheme.cardTheme.margin,
        const EdgeInsets.symmetric(vertical: 5),
      );
      expect(
        AppTheme.darkTheme.navigationBarTheme.backgroundColor,
        AppTheme.darkElevatedSurface.withValues(alpha: .96),
      );
      expect(
        contrast(
          AppTheme.darkTheme.colorScheme.onSurface,
          AppTheme.darkTheme.colorScheme.surface,
        ),
        greaterThanOrEqualTo(4.5),
      );
      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        final style = theme.filledButtonTheme.style!;
        final background = style.backgroundColor!.resolve({})!;
        final foreground = style.foregroundColor!.resolve({})!;
        expect(
          background,
          theme.brightness == Brightness.dark
              ? AppTheme.darkGold
              : AppTheme.primaryText,
        );
        expect(contrast(background, foreground), greaterThanOrEqualTo(4.5));
      }
    },
  );

  test('semantic controls and gold foregrounds meet WCAG contrast targets', () {
    double contrast(Color foreground, Color background) {
      final values = [
        foreground.computeLuminance(),
        background.computeLuminance(),
      ]..sort((a, b) => b.compareTo(a));
      return (values.first + .05) / (values.last + .05);
    }

    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      final primary = theme.colorScheme.primary;
      final surface = theme.scaffoldBackgroundColor;
      final textButtonForeground = theme.textButtonTheme.style!.foregroundColor!
          .resolve({})!;
      expect(contrast(textButtonForeground, surface), greaterThanOrEqualTo(4.5));
      expect(contrast(primary, surface), greaterThanOrEqualTo(4.5));
      expect(
        contrast(primary, theme.colorScheme.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(primary, theme.colorScheme.surface),
        greaterThanOrEqualTo(3),
      );
    }

    expect(
      contrast(AppTheme.lightGoldForeground, AppTheme.lightFeaturedSurface),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrast(AppTheme.lightGoldForeground, AppTheme.lightSurface),
      greaterThanOrEqualTo(3),
    );
    expect(
      contrast(AppTheme.darkGold, AppTheme.darkSurface),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrast(AppTheme.deepTeal, AppTheme.darkGold),
      greaterThanOrEqualTo(4.5),
    );
  });

  testWidgets('navigation transition honors reduced-motion preference', (
    tester,
  ) async {
    late PageRoute<dynamic> route;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () {
              route = AppNavigation.route<void>(
                context,
                (_) => const Scaffold(body: Text('Next')),
              );
              Navigator.of(context).push(route);
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    expect(route.transitionDuration, Duration.zero);
    expect(route.reverseTransitionDuration, Duration.zero);
  });
}
