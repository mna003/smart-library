import 'package:flutter/material.dart';

import '../utils/app_theme.dart';

enum BrandLockupLayout { horizontal, centered }

/// Vector-drawn Golden Bookmark mark based on the approved SVG master.
class GoldenBookmarkMark extends StatelessWidget {
  const GoldenBookmarkMark({
    super.key,
    this.width = 44,
    this.bookmarkReveal = 1,
    this.onDarkBackground,
    this.monochrome = false,
  });

  final double width;
  final double bookmarkReveal;
  final bool? onDarkBackground;
  final bool monochrome;

  @override
  Widget build(BuildContext context) {
    final isDark =
        onDarkBackground ?? Theme.of(context).brightness == Brightness.dark;
    final bookColor = monochrome
        ? Colors.white
        : isDark
        ? AppTheme.lightBackground
        : AppTheme.primaryText;
    final bookmarkColor = monochrome
        ? Colors.white
        : isDark
        ? AppTheme.darkGold
        : AppTheme.gold;
    return Semantics(
      image: true,
      label: 'Golden Bookmark logo',
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(width, width * 2 / 3),
          painter: _GoldenBookmarkPainter(
            bookColor: bookColor,
            bookmarkColor: bookmarkColor,
            bookmarkReveal: bookmarkReveal.clamp(0, 1),
          ),
        ),
      ),
    );
  }
}

class _GoldenBookmarkPainter extends CustomPainter {
  const _GoldenBookmarkPainter({
    required this.bookColor,
    required this.bookmarkColor,
    required this.bookmarkReveal,
  });

  final Color bookColor;
  final Color bookmarkColor;
  final double bookmarkReveal;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 240;
    canvas.save();
    canvas.scale(scale);

    final outline = Path()
      ..moveTo(120, 137)
      ..quadraticBezierTo(78, 106, 27, 117)
      ..lineTo(27, 36)
      ..quadraticBezierTo(78, 23, 120, 59)
      ..quadraticBezierTo(162, 23, 213, 36)
      ..lineTo(213, 117)
      ..quadraticBezierTo(162, 106, 120, 137)
      ..close();
    final stroke = Paint()
      ..color = bookColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    canvas.drawPath(outline, stroke);
    canvas.drawLine(
      const Offset(120, 59),
      const Offset(120, 137),
      Paint()
        ..color = bookColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..isAntiAlias = true,
    );

    final bookmark = Path()
      ..moveTo(157, 30)
      ..lineTo(157, 81)
      ..lineTo(171, 69)
      ..lineTo(185, 81)
      ..lineTo(185, 30)
      ..close();
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(157, 30, 185, 30 + 51 * bookmarkReveal));
    canvas.drawPath(bookmark, Paint()..color = bookmarkColor);
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GoldenBookmarkPainter oldDelegate) =>
      oldDelegate.bookColor != bookColor ||
      oldDelegate.bookmarkColor != bookmarkColor ||
      oldDelegate.bookmarkReveal != bookmarkReveal;
}

/// Responsive wordmark lockup for splash, onboarding, or About surfaces.
class SmartLibraryBrand extends StatelessWidget {
  const SmartLibraryBrand({
    super.key,
    this.layout = BrandLockupLayout.horizontal,
    this.showTagline = false,
    this.onDarkBackground,
    this.symbolWidth = 64,
    this.bookmarkReveal = 1,
  });

  final BrandLockupLayout layout;
  final bool showTagline;
  final bool? onDarkBackground;
  final double symbolWidth;
  final double bookmarkReveal;

  @override
  Widget build(BuildContext context) {
    final dark =
        onDarkBackground ?? Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? AppTheme.darkPrimaryText : AppTheme.primaryText;
    final supporting = dark
        ? AppTheme.darkGold
        : AppTheme.lightGoldForeground;
    final name = Text(
      'Smart Library',
      textAlign: layout == BrandLockupLayout.centered
          ? TextAlign.center
          : TextAlign.start,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
        color: ink,
        fontWeight: FontWeight.w700,
        letterSpacing: -.4,
      ),
    );
    final tagline = showTagline
        ? Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Discover. Learn. Grow.',
              textAlign: layout == BrandLockupLayout.centered
                  ? TextAlign.center
                  : TextAlign.start,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: supporting, fontWeight: FontWeight.w500),
            ),
          )
        : const SizedBox.shrink();

    if (layout == BrandLockupLayout.centered) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GoldenBookmarkMark(
            width: symbolWidth,
            bookmarkReveal: bookmarkReveal,
            onDarkBackground: dark,
          ),
          const SizedBox(height: 18),
          name,
          tagline,
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final small = constraints.maxWidth < 340;
        final markWidth = small ? symbolWidth * .82 : symbolWidth;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GoldenBookmarkMark(
              width: markWidth,
              bookmarkReveal: bookmarkReveal,
              onDarkBackground: dark,
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [name, tagline],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Compact header used by student, administrator and authentication screens.
class AppHeader extends StatelessWidget {
  const AppHeader({super.key, this.eyebrow = 'SMART LIBRARY'});
  final String eyebrow;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const GoldenBookmarkMark(width: 38),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Smart Library',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            Text(
              eyebrow,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppTheme.secondaryTextFor(context),
                letterSpacing: 1.1,
                fontSize: 9,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
