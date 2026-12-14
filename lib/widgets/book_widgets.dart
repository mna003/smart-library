import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/book_model.dart';
import '../utils/app_theme.dart';
import '../utils/book_categories.dart';
export 'brand_widgets.dart'
    show AppHeader, GoldenBookmarkMark, SmartLibraryBrand, BrandLockupLayout;

class SectionHeading extends StatelessWidget {
  const SectionHeading({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  });
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      if (actionLabel != null && onAction != null)
        TextButton(
          onPressed: onAction,
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.primary,
            visualDensity: VisualDensity.compact,
          ),
          child: Text(
            actionLabel!,
            style: TextStyle(color: Theme.of(context).colorScheme.primary),
          ),
        ),
    ],
  );
}

class AppSearchField extends StatelessWidget {
  const AppSearchField({
    super.key,
    required this.hintText,
    required this.onChanged,
    this.controller,
    this.readOnly = false,
    this.onTap,
    this.autofocus = false,
  });
  final String hintText;
  final ValueChanged<String>? onChanged;
  final TextEditingController? controller;
  final bool readOnly;
  final VoidCallback? onTap;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    readOnly: readOnly,
    autofocus: autofocus,
    onTap: onTap,
    onChanged: onChanged,
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      hintText: hintText,
      prefixIcon: const Icon(Icons.search_rounded, size: 21),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
  );
}

class BookCoverPlaceholder extends StatelessWidget {
  const BookCoverPlaceholder({
    super.key,
    required this.book,
    this.height = 150,
    this.width,
    this.heroTag,
  });
  final BookModel book;
  final double height;
  final double? width;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final category = BookCategories.forName(book.category);
    final cover = BookCoverImage(
      coverUrl: book.coverUrl,
      allowRemote:
          book.coverUrl != null && BookModel.isSupportedCoverUrl(book.coverUrl),
      height: height,
      width: width,
      category: book.category,
      bookId: book.id,
      title: book.title,
      author: book.author,
      fallbackIcon: category.icon,
      fallbackColor: BookCategories.colorFor(context, category.name),
    );
    if (heroTag == null) return cover;
    return Hero(tag: heroTag!, child: cover);
  }
}

class BookCoverImage extends StatelessWidget {
  const BookCoverImage({
    super.key,
    required this.coverUrl,
    this.allowRemote = false,
    required this.category,
    this.bookId = '',
    required this.title,
    this.author = '',
    required this.fallbackIcon,
    required this.fallbackColor,
    this.height = 150,
    this.width,
  });

  final String? coverUrl;
  final bool allowRemote;
  final String category;
  final String bookId;
  final String title;
  final String author;
  final IconData fallbackIcon;
  final Color fallbackColor;
  final double height;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final frameWidth = math.min(width ?? height * 2 / 3, height * 2 / 3);
    final frameHeight = frameWidth * 1.5;
    final baseColor = dark ? AppTheme.darkSurface : AppTheme.surface;
    final inkColor = dark ? AppTheme.darkPrimaryText : AppTheme.primaryText;
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            baseColor,
            Color.lerp(baseColor, fallbackColor, dark ? .22 : .12)!,
          ],
        ),
      ),
      child: SizedBox.expand(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxHeight < 105;
            return Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _CustomCoverPatternPainter(
                      accent: fallbackColor,
                      category: category,
                      seed: bookId.isEmpty ? title : bookId,
                    ),
                  ),
                ),
                Positioned(
                  top: compact ? 5 : 8,
                  left: compact ? 6 : 9,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: baseColor.withValues(alpha: .82),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Text(
                        'CUSTOM COVER',
                        style: TextStyle(
                          color: inkColor.withValues(alpha: .76),
                          fontSize: compact ? 4.5 : 5.5,
                          letterSpacing: .65,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    compact ? 7 : 11,
                    compact ? 21 : 27,
                    compact ? 7 : 11,
                    compact ? 7 : 11,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Icon(
                        fallbackIcon,
                        size: compact ? 16 : 20,
                        color: fallbackColor,
                      ),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            title,
                            maxLines: compact ? 3 : 5,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: inkColor,
                              fontSize: compact ? 9 : 12,
                              height: 1.12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: .08,
                              fontFamily: AppTheme.fontFamily,
                            ),
                          ),
                        ),
                      ),
                      if (author.isNotEmpty)
                        Text(
                          author,
                          maxLines: compact ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: inkColor.withValues(alpha: .88),
                            fontSize: compact ? 6 : 8,
                            height: 1.15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: 5,
                  child: Container(
                    height: 2,
                    color: fallbackColor.withValues(alpha: .8),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
    final size = frameHeight >= 200 ? 'L' : 'M';
    final safeUrl = allowRemote ? _sizedCoverUrl(coverUrl, size) : null;
    Widget content = fallback;
    if (safeUrl != null) {
      final pixelRatio = MediaQuery.devicePixelRatioOf(context);
      final physicalWidth = (frameWidth * pixelRatio).round();
      final physicalHeight = (frameHeight * pixelRatio).round();
      // Open Library's M rendition is roughly 180px wide and L is roughly 500px.
      // Decoding beyond the source dimension only wastes memory without improving detail.
      final sourceWidthLimit = size == 'L' ? 520 : 220;
      final decodeWidth = math.min(physicalWidth, sourceWidthLimit);
      final decodeHeight = math.min(
        physicalHeight,
        (sourceWidthLimit / (2 / 3)).round(),
      );
      content = CachedNetworkImage(
        imageUrl: safeUrl,
        fit: BoxFit.contain,
        fadeInDuration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : AppMotion.image,
        fadeOutDuration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : AppMotion.image,
        memCacheWidth: decodeWidth,
        memCacheHeight: decodeHeight,
        maxWidthDiskCache: sourceWidthLimit,
        placeholder: (_, _) => fallback,
        errorWidget: (_, _, _) => fallback,
      );
    }
    return SizedBox(
      width: frameWidth,
      height: frameHeight,
      child: ClipRRect(borderRadius: BorderRadius.circular(10), child: content),
    );
  }

  static String? _sizedCoverUrl(String? value, String size) {
    if (!BookModel.isSupportedCoverUrl(value) ||
        value == null ||
        value.isEmpty) {
      return null;
    }
    return value.replaceFirst(RegExp(r'-[SML]\.jpg'), '-$size.jpg');
  }
}

class _CustomCoverPatternPainter extends CustomPainter {
  const _CustomCoverPatternPainter({
    required this.accent,
    required this.category,
    required this.seed,
  });

  final Color accent;
  final String category;
  final String seed;

  @override
  void paint(Canvas canvas, Size size) {
    final color = accent.withValues(alpha: .27);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15;
    final fill = Paint()..color = accent.withValues(alpha: .16);
    final right = size.width * .76;
    final top = size.height * .25;
    final family = category.toLowerCase();
    final variation =
        seed.codeUnits.fold<int>(0, (value, unit) => value + unit) % 3;

    final medallion = Offset(
      size.width * (.77 - variation * .025),
      size.height * (.22 + variation * .018),
    );
    canvas.drawCircle(medallion, size.width * .28, fill);
    canvas.drawArc(
      Rect.fromCircle(center: medallion, radius: size.width * .34),
      math.pi * (.12 + variation * .08),
      math.pi * 1.42,
      false,
      line,
    );
    final diagonal = Path()
      ..moveTo(0, size.height * .68)
      ..lineTo(size.width * .36, size.height)
      ..lineTo(0, size.height);
    canvas.drawPath(diagonal, fill);

    if (family.contains('physics') ||
        family.contains('chem') ||
        family.contains('bio')) {
      for (var i = 0; i < 3; i++) {
        final rect = Rect.fromCenter(
          center: Offset(right, top + i * 7),
          width: size.width * (.47 + i * .07),
          height: size.height * (.15 + i * .025),
        );
        canvas.drawOval(rect, line);
      }
      canvas.drawCircle(
        Offset(right, top),
        size.width * (.035 + variation * .01),
        fill,
      );
    } else if (family.contains('computer') || family.contains('engineering')) {
      final path = Path()..moveTo(size.width * .46, size.height * .25);
      for (var i = 0; i < 4; i++) {
        path
          ..lineTo(
            size.width * (.58 + i * .09),
            size.height * (.25 + (i.isEven ? .07 : 0)),
          )
          ..lineTo(
            size.width * (.58 + i * .09),
            size.height * (.31 + (i.isEven ? .07 : 0)),
          );
      }
      canvas.drawPath(path, line);
      for (var i = 0; i < 4; i++) {
        canvas.drawCircle(
          Offset(
            size.width * (.58 + i * .09),
            size.height * (.33 + (i.isEven ? .07 : 0)),
          ),
          2,
          fill,
        );
      }
    } else if (family.contains('business') || family.contains('management')) {
      for (var i = 0; i < 4; i++) {
        final barWidth = size.width * .085;
        final barHeight = size.height * (.09 + ((i + variation) % 4) * .035);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              size.width * (.48 + i * .105),
              top + size.height * .19 - barHeight,
              barWidth,
              barHeight,
            ),
            const Radius.circular(2),
          ),
          fill,
        );
      }
      canvas.drawLine(
        Offset(size.width * .46, top + size.height * .2),
        Offset(size.width * .91, top + size.height * .2),
        line,
      );
    } else if (family.contains('mathematics') || family.contains('economics')) {
      final center = Offset(right, top + size.height * .08);
      canvas.drawCircle(center, size.width * .18, line);
      canvas.drawLine(
        Offset(size.width * .50, top + size.height * .22),
        Offset(size.width * .92, top - size.height * .04),
        line,
      );
      canvas.drawCircle(
        Offset(size.width * .73, top + size.height * .085),
        size.width * .035,
        fill,
      );
    } else if (family.contains('history')) {
      final base = top + size.height * .20;
      for (var i = 0; i < 3; i++) {
        final x = size.width * (.58 + i * .13);
        canvas.drawLine(
          Offset(x, top - size.height * .02),
          Offset(x, base),
          line,
        );
      }
      canvas.drawLine(
        Offset(size.width * .52, base),
        Offset(size.width, base),
        line,
      );
      canvas.drawArc(
        Rect.fromLTWH(
          size.width * .55,
          top - size.height * .08,
          size.width * .38,
          size.height * .12,
        ),
        math.pi,
        math.pi,
        false,
        line,
      );
    } else if (family.contains('social')) {
      final nodes = [
        Offset(size.width * .58, top + 4),
        Offset(size.width * .85, top - 5),
        Offset(size.width * .72, top + 22),
        Offset(size.width * .96, top + 24),
      ];
      for (final pair in [(0, 1), (0, 2), (2, 1), (2, 3)]) {
        canvas.drawLine(nodes[pair.$1], nodes[pair.$2], line);
      }
      for (final node in nodes) {
        canvas.drawCircle(node, size.width * .035, fill);
        canvas.drawCircle(node, size.width * .035, line);
      }
    } else if (family.contains('islamic')) {
      final center = Offset(right, top + size.height * .07);
      for (var i = 0; i < 3; i++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(center.dx, center.dy + i * 4),
              width: size.width * (.34 + i * .1),
              height: size.height * (.19 + i * .03),
            ),
            Radius.circular(size.width * .16),
          ),
          line,
        );
      }
    } else if (family.contains('literature') || family.contains('english')) {
      final center = Offset(right, top + size.height * .07);
      canvas.drawArc(
        Rect.fromCenter(
          center: center,
          width: size.width * .50,
          height: size.height * .22,
        ),
        math.pi,
        math.pi,
        false,
        line,
      );
      canvas.drawArc(
        Rect.fromCenter(
          center: center,
          width: size.width * .50,
          height: size.height * .22,
        ),
        0,
        math.pi,
        false,
        line,
      );
      canvas.drawLine(
        Offset(right, top - size.height * .04),
        Offset(right, top + size.height * .18),
        line,
      );
      for (var i = 0; i < 3; i++) {
        canvas.drawLine(
          Offset(size.width * .55, top + i * 5),
          Offset(size.width * .70, top + i * 5),
          line,
        );
        canvas.drawLine(
          Offset(size.width * .82, top + i * 5),
          Offset(size.width * .97, top + i * 5),
          line,
        );
      }
    } else {
      final spacing = size.width * .12;
      for (var i = 0; i < 4; i++) {
        canvas.drawLine(
          Offset(size.width * .5 + i * spacing, top - 10),
          Offset(size.width * .5 + i * spacing, top + 24),
          line,
        );
      }
      canvas.drawLine(
        Offset(size.width * .49, top + 7),
        Offset(size.width * .94, top + 7),
        line,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CustomCoverPatternPainter oldDelegate) =>
      oldDelegate.accent != accent ||
      oldDelegate.category != category ||
      oldDelegate.seed != seed;
}

class AvailabilityBadge extends StatelessWidget {
  const AvailabilityBadge({super.key, required this.availableCopies});
  final int availableCopies;

  @override
  Widget build(BuildContext context) {
    final available = availableCopies > 0;
    final color = available
        ? AppTheme.successFor(context)
        : AppTheme.errorFor(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : AppMotion.selection,
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SizeTransition(
            sizeFactor: animation,
            axis: Axis.horizontal,
            child: child,
          ),
        ),
        child: Text(
          available ? '$availableCopies available' : 'Unavailable',
          key: ValueKey('${availableCopies > 0}:$availableCopies'),
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: color, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

class BookGridCard extends StatelessWidget {
  const BookGridCard({
    super.key,
    required this.book,
    required this.onTap,
    this.heroTag,
  });
  final BookModel book;
  final VoidCallback onTap;
  final String? heroTag;

  @override
  Widget build(BuildContext context) => Card(
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => Center(
                  child: BookCoverPlaceholder(
                    book: book,
                    height: constraints.maxHeight,
                    width: constraints.maxWidth,
                    heroTag: heroTag,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 9),
            Text(
              book.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700, height: 1.25),
            ),
            const SizedBox(height: 2),
            Text(
              book.author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: AppTheme.secondaryTextFor(context)),
            ),
            const SizedBox(height: 7),
            AvailabilityBadge(availableCopies: book.availableCopies),
          ],
        ),
      ),
    ),
  );
}

class BookCard extends StatelessWidget {
  const BookCard({
    super.key,
    required this.book,
    required this.onTap,
    this.admin = false,
    this.onEdit,
    this.onArchive,
    this.heroTag,
  });
  final BookModel book;
  final VoidCallback onTap;
  final bool admin;
  final VoidCallback? onEdit;
  final VoidCallback? onArchive;
  final String? heroTag;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 10),
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            BookCoverPlaceholder(
              book: book,
              height: 110,
              width: 78,
              heroTag: heroTag,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    book.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: AppTheme.secondaryTextFor(context)),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    book.category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 7),
                  AvailabilityBadge(availableCopies: book.availableCopies),
                  if (admin) ...[
                    const SizedBox(height: 5),
                    Text(
                      '${book.availableCopies} available · ${book.totalCopies} total',
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: AppTheme.secondaryTextFor(context)),
                    ),
                  ],
                ],
              ),
            ),
            if (admin)
              PopupMenuButton<String>(
                tooltip: 'Book actions',
                onSelected: (value) {
                  if (value == 'edit') onEdit?.call();
                  if (value == 'archive') onArchive?.call();
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'edit', child: Text('Edit book')),
                  PopupMenuItem(
                    value: 'archive',
                    child: Text(book.isActive ? 'Archive' : 'Restore'),
                  ),
                ],
              ),
          ],
        ),
      ),
    ),
  );
}

class CategoryChip extends StatelessWidget {
  const CategoryChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.icon,
  });
  final String label;
  final bool selected;
  final VoidCallback onSelected;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => ChoiceChip(
    selected: selected,
    chipAnimationStyle: ChipAnimationStyle(
      selectAnimation: AnimationStyle(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : AppMotion.filter,
        reverseDuration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : AppMotion.filter,
      ),
    ),
    onSelected: (_) {
      if (!selected) HapticFeedback.selectionClick();
      onSelected();
    },
    avatar: icon == null ? null : Icon(icon, size: 15),
    label: Text(label),
    visualDensity: VisualDensity.compact,
  );
}

class BookCoverSkeleton extends StatelessWidget {
  const BookCoverSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduced ? 1 : .72, end: 1),
      duration: reduced ? Duration.zero : const Duration(milliseconds: 500),
      builder: (context, opacity, child) =>
          Opacity(opacity: opacity, child: child),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: 2 / 3,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: ColoredBox(
                        color: Theme.of(context).brightness == Brightness.dark
                            ? AppTheme.darkSurface
                            : AppTheme.background,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: CustomPaint(
                                painter: const _CustomCoverPatternPainter(
                                  accent: AppTheme.gold,
                                  category: 'General Knowledge',
                                  seed: 'catalog-loading',
                                ),
                              ),
                            ),
                            const Center(
                              child: Icon(
                                Icons.auto_stories_rounded,
                                size: 30,
                                color: AppTheme.gold,
                              ),
                            ),
                            Positioned(
                              left: 10,
                              right: 10,
                              bottom: 8,
                              child: Text(
                                'SMART LIBRARY',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color:
                                          Theme.of(context).brightness ==
                                              Brightness.dark
                                          ? AppTheme.darkPrimaryText
                                          : AppTheme.primaryText,
                                      letterSpacing: 1,
                                      fontSize: 7,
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
              const SizedBox(height: 10),
              Container(
                height: 12,
                width: 120,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 7),
              Container(
                height: 10,
                width: 80,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 18),
            ],
          ),
        ),
      ),
    );
  }
}
