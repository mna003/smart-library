import 'package:flutter/material.dart';

import '../../utils/app_theme.dart';
import '../../widgets/brand_widgets.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 820),
  );
  late final Animation<double> _logoOpacity = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, .56, curve: Curves.easeOut),
  );
  late final Animation<double> _logoScale = Tween<double>(begin: .92, end: 1)
      .animate(
        CurvedAnimation(
          parent: _controller,
          curve: const Interval(0, .58, curve: Curves.easeOutCubic),
        ),
      );
  late final Animation<double> _bookmarkReveal = CurvedAnimation(
    parent: _controller,
    curve: const Interval(.18, .62, curve: Curves.easeOutCubic),
  );
  late final Animation<double> _nameOpacity = CurvedAnimation(
    parent: _controller,
    curve: const Interval(.40, .76, curve: Curves.easeOut),
  );
  late final Animation<Offset> _nameOffset =
      Tween<Offset>(begin: const Offset(0, 8), end: Offset.zero).animate(
        CurvedAnimation(
          parent: _controller,
          curve: const Interval(.40, .76, curve: Curves.easeOutCubic),
        ),
      );
  late final Animation<double> _taglineOpacity = CurvedAnimation(
    parent: _controller,
    curve: const Interval(.62, .94, curve: Curves.easeOut),
  );
  late final Animation<Offset> _taglineOffset =
      Tween<Offset>(begin: const Offset(0, 10), end: Offset.zero).animate(
        CurvedAnimation(
          parent: _controller,
          curve: const Interval(.62, .94, curve: Curves.easeOutCubic),
        ),
      );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (!_controller.isAnimating && _controller.value == 0) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(
        begin: AppTheme.darkBackground,
        end: theme.scaffoldBackgroundColor,
      ),
      duration: reducedMotion ? Duration.zero : AppMotion.theme,
      curve: Curves.easeInOutCubic,
      builder: (context, background, _) => Scaffold(
        backgroundColor: background,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Center(
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) => Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Opacity(
                          opacity: _logoOpacity.value,
                          child: Transform.scale(
                            key: const ValueKey('splash-logo-scale'),
                            scale: _logoScale.value,
                            child: GoldenBookmarkMark(
                              width: 120,
                              bookmarkReveal: _bookmarkReveal.value,
                              onDarkBackground: isDark,
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),
                        Opacity(
                          opacity: _nameOpacity.value,
                          child: Transform.translate(
                            offset: _nameOffset.value,
                            child: Text(
                              'Smart Library',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.headlineMedium?.copyWith(
                                color: theme.colorScheme.onSurface,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -.7,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Opacity(
                          opacity: _taglineOpacity.value,
                          child: Transform.translate(
                            offset: _taglineOffset.value,
                            child: Text(
                              'Discover. Learn. Grow.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: AppTheme.goldFor(context),
                                fontWeight: FontWeight.w500,
                                letterSpacing: .25,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
