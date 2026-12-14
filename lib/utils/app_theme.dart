import 'package:flutter/material.dart';

abstract final class AppTheme {
  static const Color background = Color(0xFFF5F0E8);
  static const Color surface = Color(0xFFFFFDF8);
  static const Color lightBackground = background;
  static const Color lightSurface = surface;
  static const Color elevatedSurface = Color(0xFFEDE5D8);
  static const Color interactiveSurface = Color(0xFFE4DACB);
  static const Color outline = Color(0xFFD8CDBF);
  static const Color primaryText = Color(0xFF242424);
  static const Color secondaryText = Color(0xFF68645E);
  static const Color gold = Color(0xFF98702D);
  static const Color lightGoldForeground = Color(0xFF765313);
  static const Color darkBackground = Color(0xFF080808);
  static const Color darkSurface = Color(0xFF121212);
  static const Color darkElevatedSurface = Color(0xFF1C1C1C);
  static const Color darkInteractiveSurface = Color(0xFF282828);
  static const Color darkOutline = Color(0xFF383838);
  static const Color darkPrimaryText = Color(0xFFF5F5F5);
  static const Color darkSecondaryText = Color(0xFFAAAAAA);
  static const Color darkGold = Color(0xFFDDBB77);
  static const Color accent = gold;
  static const Color deepTeal =
      primaryText; // Kept as a compatibility alias for existing widgets.
  static const Color primary = primaryText;
  static const Color brightTeal = darkGold;
  static const Color softMint = elevatedSurface;
  static const Color lightFeaturedSurface = elevatedSurface;
  static const Color lightSecondarySurface = interactiveSurface;
  static const Color lightOutline = outline;
  static const Color success = Color(0xFF16834B);
  static const Color darkSuccess = Color(0xFF86EFAC);
  static const Color warning = Color(0xFFB77900);
  static const Color darkWarning = Color(0xFFFBBF24);
  static const Color error = Color(0xFFB42318);
  static const Color darkError = Color(0xFFF87171);
  static const String fontFamily = 'Inter';

  static ThemeData get lightTheme => _build(Brightness.light);
  static ThemeData get darkTheme => _build(Brightness.dark);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;
  static Color secondaryTextFor(BuildContext context) =>
      isDark(context) ? darkSecondaryText : secondaryText;
  static Color primaryTextFor(BuildContext context) =>
      isDark(context) ? darkPrimaryText : primaryText;
  static Color successFor(BuildContext context) =>
      isDark(context) ? darkSuccess : success;
  static Color goldFor(BuildContext context) =>
      isDark(context) ? darkGold : lightGoldForeground;
  static Color featuredSurfaceFor(BuildContext context) =>
      isDark(context) ? darkElevatedSurface : elevatedSurface;
  static Color secondarySurfaceFor(BuildContext context) =>
      isDark(context) ? darkInteractiveSurface : interactiveSurface;
  static Color errorFor(BuildContext context) =>
      isDark(context) ? darkError : error;

  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final page = dark ? darkBackground : background;
    final panel = dark ? darkSurface : surface;
    final elevated = dark ? darkElevatedSurface : elevatedSurface;
    final ink = dark ? darkPrimaryText : primaryText;
    final muted = dark ? darkSecondaryText : secondaryText;
    final border = dark ? darkOutline : outline;
    final goldAccent = dark ? darkGold : gold;
    final primaryActionInk = dark ? darkSurface : surface;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: goldAccent,
          brightness: brightness,
        ).copyWith(
          primary: dark ? darkGold : primaryText,
          onPrimary: primaryActionInk,
          primaryContainer: elevated,
          onPrimaryContainer: ink,
          secondary: dark ? darkGold : primaryText,
          onSecondary: primaryActionInk,
          tertiary: goldAccent,
          surface: panel,
          onSurface: ink,
          onSurfaceVariant: muted,
          outline: border,
          outlineVariant: border,
          error: dark ? darkError : error,
          onError: dark ? darkSurface : Colors.white,
        );
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: page,
      fontFamily: fontFamily,
      fontFamilyFallback: const ['sans-serif', 'Arial'],
      visualDensity: VisualDensity.standard,
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
    );
    final textTheme = base.textTheme
        .apply(
          fontFamily: fontFamily,
          fontFamilyFallback: const ['sans-serif', 'Arial'],
          bodyColor: ink,
          displayColor: ink,
        )
        .copyWith(
          headlineLarge: base.textTheme.headlineLarge?.copyWith(
            fontSize: 32,
            height: 1.15,
            fontWeight: FontWeight.w700,
            letterSpacing: -.7,
          ),
          headlineMedium: base.textTheme.headlineMedium?.copyWith(
            fontSize: 28,
            height: 1.2,
            fontWeight: FontWeight.w700,
            letterSpacing: -.5,
          ),
          headlineSmall: base.textTheme.headlineSmall?.copyWith(
            fontSize: 24,
            height: 1.25,
            fontWeight: FontWeight.w700,
            letterSpacing: -.35,
          ),
          titleLarge: base.textTheme.titleLarge?.copyWith(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -.2,
          ),
          titleMedium: base.textTheme.titleMedium?.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.45),
          bodySmall: base.textTheme.bodySmall?.copyWith(height: 1.4),
        );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.control),
    );
    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: page,
        foregroundColor: ink,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: ink,
          fontFamily: fontFamily,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: panel,
        elevation: dark ? 1 : 0,
        shadowColor: Colors.black.withValues(alpha: dark ? .18 : .035),
        margin: const EdgeInsets.symmetric(vertical: 5),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.card),
          side: BorderSide(color: border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? darkInteractiveSurface : surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 14,
        ),
        hintStyle: TextStyle(color: muted, fontSize: 14),
        labelStyle: TextStyle(color: muted),
        prefixIconColor: muted,
        border: _inputBorder(border),
        enabledBorder: _inputBorder(border),
        focusedBorder: _inputBorder(goldAccent, width: 1.5),
        errorBorder: _inputBorder(dark ? darkError : error),
        focusedErrorBorder: _inputBorder(dark ? darkError : error, width: 1.5),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: dark ? darkGold : primaryText,
          foregroundColor: primaryActionInk,
          disabledBackgroundColor: (dark ? darkGold : primaryText).withValues(
            alpha: .45,
          ),
          disabledForegroundColor: primaryActionInk,
          animationDuration: AppMotion.button,
          minimumSize: const Size(48, 50),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          shape: shape,
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: dark ? darkGold : primaryText,
          foregroundColor: primaryActionInk,
          disabledBackgroundColor: (dark ? darkGold : primaryText).withValues(
            alpha: .45,
          ),
          disabledForegroundColor: primaryActionInk,
          animationDuration: AppMotion.button,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: shape,
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          animationDuration: AppMotion.button,
          side: BorderSide(color: border),
          minimumSize: const Size(48, 46),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          shape: shape,
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: ink,
          animationDuration: AppMotion.button,
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        side: BorderSide(color: border),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.pill),
        ),
        labelStyle: TextStyle(
          color: ink,
          fontFamily: fontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
        selectedColor: elevated,
        secondarySelectedColor: elevated,
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: (dark ? darkElevatedSurface : surface).withValues(
          alpha: .96,
        ),
        elevation: 0,
        height: 70,
        indicatorColor: dark ? darkInteractiveSurface : interactiveSurface,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? goldAccent : muted,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: fontFamily,
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: states.contains(WidgetState.selected) ? ink : muted,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: panel,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: panel,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: ink,
          fontFamily: fontFamily,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        contentTextStyle: TextStyle(
          color: muted,
          fontFamily: fontFamily,
          fontSize: 14,
          height: 1.45,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? darkElevatedSurface : primaryText,
        contentTextStyle: TextStyle(
          color: Colors.white,
          fontFamily: fontFamily,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? goldAccent : null,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: goldAccent,
        linearTrackColor: goldAccent.withValues(alpha: .15),
      ),
    );
  }

  static OutlineInputBorder _inputBorder(Color color, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.control),
        borderSide: BorderSide(color: color, width: width),
      );
}

abstract final class AppSpacing {
  static const double xs = 4, sm = 8, md = 12, lg = 16, xl = 24, xxl = 32;
}

abstract final class AppRadii {
  static const double control = 12, card = 14, hero = 20, pill = 24;
}

abstract final class AppMotion {
  static const Duration button = Duration(milliseconds: 110);
  static const Duration theme = Duration(milliseconds: 270);
  static const Duration selection = Duration(milliseconds: 200);
  static const Duration dialog = Duration(milliseconds: 220);
  static const Duration filter = Duration(milliseconds: 200);
  static const Duration navigation = Duration(milliseconds: 260);
  static const Duration screen = navigation;
  static const Duration liquidTab = Duration(milliseconds: 360);
  static const Duration page = navigation;
  static const Duration image = Duration(milliseconds: 250);
  static const Duration sheet = Duration(milliseconds: 300);
  static const Duration hero = Duration(milliseconds: 350);
  static const Curve emphasisCurve = Curves.easeOutCubic;
  static const Curve pressCurve = Curves.easeOutCubic;
}
