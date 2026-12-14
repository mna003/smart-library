import 'dart:ui';

import 'package:flutter/material.dart';

/// Lightweight theme aware glass treatment for floating controls and panels.
/// Uses a solid tonal surface when the platform requests reduced transparency.
class GlassSurface extends StatelessWidget {
  const GlassSurface({super.key, required this.child, this.padding, this.radius = 18, this.blur = 12, this.tint});

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final double blur;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final reduceTransparency = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final base = tint ?? (dark ? const Color(0xFF1C1C1C) : const Color(0xFFFFFDF8));
    final shape = BorderRadius.circular(radius);
    final childWithPadding = Padding(padding: padding ?? const EdgeInsets.all(12), child: child);
    final fill = base.withValues(alpha: reduceTransparency ? 1 : (dark ? .90 : .88));
    final content = reduceTransparency
        ? Container(decoration: BoxDecoration(color: fill, borderRadius: shape), child: childWithPadding)
        : ClipRRect(borderRadius: shape, child: BackdropFilter(filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur), child: Container(color: fill, child: childWithPadding)));
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: shape, border: Border.all(color: theme.colorScheme.outline.withValues(alpha: .78)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? .22 : .08), blurRadius: 18, offset: const Offset(0, 6))]),
      child: content,
    );
  }
}
