import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../utils/app_theme.dart';

@immutable
class LiquidNavigationDestination {
  const LiquidNavigationDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// A compact, clipped glass capsule with a spring-driven active indicator.
class LiquidNavigationBar extends StatefulWidget {
  const LiquidNavigationBar({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
  }) : assert(destinations.length > 1);

  final List<LiquidNavigationDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  @override
  State<LiquidNavigationBar> createState() => _LiquidNavigationBarState();
}

class _LiquidNavigationBarState extends State<LiquidNavigationBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _position;
  bool _reducedMotion = false;

  @override
  void initState() {
    super.initState();
    _position = AnimationController.unbounded(
      vsync: this,
      value: widget.selectedIndex.toDouble(),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion && !_reducedMotion) {
      _position.stop();
      _position.value = widget.selectedIndex.toDouble();
    }
    _reducedMotion = reduceMotion;
  }

  @override
  void didUpdateWidget(covariant LiquidNavigationBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex == widget.selectedIndex) return;
    final target = widget.selectedIndex.toDouble();
    if (_reducedMotion) {
      _position.value = target;
    } else {
      final seconds = AppMotion.liquidTab.inMilliseconds / 1000;
      final angularFrequency = 2 * math.pi / seconds;
      final stiffness = angularFrequency * angularFrequency;
      _position.animateWith(
        SpringSimulation(
          SpringDescription(
            mass: 1,
            stiffness: stiffness,
            damping: 2 * .84 * math.sqrt(stiffness),
          ),
          _position.value,
          target,
          _position.velocity,
        ),
      );
    }
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    if (media.viewInsets.bottom > 0) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final surface = dark ? AppTheme.darkElevatedSurface : AppTheme.surface;
    final textScale = media.textScaler.scale(11) / 11;
    final barHeight = (58 + ((textScale - 1).clamp(0, 1) * 12))
        .clamp(58.0, 70.0)
        .toDouble();

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 7),
      child: SizedBox(
        height: barHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final slot =
                      constraints.maxWidth / widget.destinations.length;
                  final indicatorWidth = slot - 8;
                  return AnimatedBuilder(
                    animation: _position,
                    builder: (context, _) {
                      final value = _position.value
                          .clamp(0, widget.destinations.length - 1)
                          .toDouble();
                      final stretch = _reducedMotion
                          ? 1.0
                          : (1 + (_position.velocity.abs() / 1800))
                                .clamp(1.0, 1.075)
                                .toDouble();
                      final width = indicatorWidth * stretch;
                      final left = (slot * value + (slot - width) / 2)
                          .clamp(3.0, constraints.maxWidth - width - 3)
                          .toDouble();
                      return RepaintBoundary(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadii.pill),
                          child: _reducedMotion
                              ? _glassContainer(
                                  theme: theme,
                                  dark: dark,
                                  surface: surface,
                                  barHeight: barHeight,
                                  value: value,
                                  width: width,
                                  left: left,
                                )
                              : BackdropFilter(
                                  filter: ui.ImageFilter.blur(
                                    sigmaX: 9,
                                    sigmaY: 9,
                                  ),
                                  child: _glassContainer(
                                    theme: theme,
                                    dark: dark,
                                    surface: surface,
                                    barHeight: barHeight,
                                    value: value,
                                    width: width,
                                    left: left,
                                  ),
                                ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _glassContainer({
    required ThemeData theme,
    required bool dark,
    required Color surface,
    required double barHeight,
    required double value,
    required double width,
    required double left,
  }) => Container(
    key: const ValueKey('liquid-nav-capsule'),
    height: barHeight,
    decoration: BoxDecoration(
      color: surface.withValues(
        alpha: _reducedMotion
            ? 1
            : dark
            ? .90
            : .88,
      ),
      borderRadius: BorderRadius.circular(AppRadii.pill),
      border: Border.all(
        color: theme.colorScheme.outline.withValues(alpha: .75),
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: dark ? .28 : .10),
          blurRadius: 20,
          offset: const Offset(0, 7),
        ),
        BoxShadow(
          color: Colors.white.withValues(alpha: dark ? .045 : .72),
          blurRadius: 1,
          offset: const Offset(0, 1),
        ),
      ],
    ),
    child: Stack(
      children: [
        Positioned(
          left: left,
          top: 4,
          bottom: 4,
          width: width,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.pill),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: dark
                    ? [AppTheme.darkInteractiveSurface, AppTheme.darkSurface]
                    : [AppTheme.interactiveSurface, AppTheme.elevatedSurface],
              ),
              border: Border.all(
                color: theme.colorScheme.outline.withValues(alpha: .42),
              ),
            ),
          ),
        ),
        Row(
          children: [
            for (var i = 0; i < widget.destinations.length; i++)
              Expanded(
                child: _destination(
                  index: i,
                  value: value,
                  selectedColor: dark
                      ? AppTheme.darkGold
                      : AppTheme.primaryText,
                  unselectedColor: theme.colorScheme.onSurfaceVariant,
                  height: barHeight,
                ),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _destination({
    required int index,
    required double value,
    required Color selectedColor,
    required Color unselectedColor,
    required double height,
  }) {
    final destination = widget.destinations[index];
    final selected = index == widget.selectedIndex;
    final proximity = (1 - (value - index).abs()).clamp(0.0, 1.0);
    final color = Color.lerp(unselectedColor, selectedColor, proximity)!;
    final icon = proximity >= .5 ? destination.selectedIcon : destination.icon;
    final scale = 1 + (proximity * .085);

    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      child: ExcludeSemantics(
        child: Tooltip(
          message: destination.label,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              key: ValueKey(
                'liquid-tab-${destination.label.toLowerCase().replaceAll(' ', '-')}',
              ),
              borderRadius: BorderRadius.circular(AppRadii.pill),
              onTap: () => widget.onDestinationSelected(index),
              child: SizedBox(
                height: height,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Transform.scale(
                      scale: scale,
                      child: Icon(icon, size: 21, color: color),
                    ),
                    const SizedBox(height: 3),
                    AnimatedDefaultTextStyle(
                      duration: _reducedMotion
                          ? Duration.zero
                          : AppMotion.filter,
                      curve: AppMotion.emphasisCurve,
                      style: TextStyle(
                        color: color,
                        fontFamily: AppTheme.fontFamily,
                        fontSize: 10.5,
                        height: 1.1,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                      child: Text(
                        destination.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Keeps each tab subtree mounted while animating only its entry and pausing
/// tickers for hidden tabs.
class PersistentTabStack extends StatefulWidget {
  const PersistentTabStack({
    super.key,
    required this.index,
    required this.children,
  }) : assert(children.length > 0);

  final int index;
  final List<Widget> children;

  @override
  State<PersistentTabStack> createState() => _PersistentTabStackState();
}

class _PersistentTabStackState extends State<PersistentTabStack> {
  final Set<int> _builtTabs = {0};

  @override
  void didUpdateWidget(covariant PersistentTabStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    _builtTabs.add(widget.index);
  }

  @override
  Widget build(BuildContext context) => IndexedStack(
    index: widget.index,
    children: [
      for (var i = 0; i < widget.children.length; i++)
        _builtTabs.contains(i)
            ? TickerMode(
                enabled: i == widget.index,
                child: _PersistentTabEntry(
                  key: ValueKey('persistent-tab-$i'),
                  active: i == widget.index,
                  child: widget.children[i],
                ),
              )
            : const SizedBox.shrink(),
    ],
  );
}

class _PersistentTabEntry extends StatefulWidget {
  const _PersistentTabEntry({
    super.key,
    required this.active,
    required this.child,
  });

  final bool active;
  final Widget child;

  @override
  State<_PersistentTabEntry> createState() => _PersistentTabEntryState();
}

class _PersistentTabEntryState extends State<_PersistentTabEntry>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entry;
  late final Animation<double> _fade;
  bool _reducedMotion = false;

  @override
  void initState() {
    super.initState();
    _entry = AnimationController(vsync: this, duration: AppMotion.screen)
      ..value = 0;
    _fade = CurvedAnimation(parent: _entry, curve: AppMotion.emphasisCurve);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.active) return;
      if (_reducedMotion) {
        _entry.value = 1;
      } else {
        _entry.forward();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion && !_reducedMotion) {
      _entry.value = 1;
    }
    _reducedMotion = reduceMotion;
  }

  @override
  void didUpdateWidget(covariant _PersistentTabEntry oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active == widget.active) return;
    if (_reducedMotion) {
      _entry.value = 1;
    } else if (widget.active) {
      _entry.forward(from: 0);
    } else {
      _entry.value = 0;
    }
  }

  @override
  void dispose() {
    _entry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _reducedMotion
      ? widget.child
      : FadeTransition(
          opacity: _fade,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, .012),
              end: Offset.zero,
            ).animate(_fade),
            child: widget.child,
          ),
        );
}
