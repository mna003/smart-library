import 'package:flutter/material.dart';

import 'app_theme.dart';

abstract final class AppNavigation {
  static Future<T?> dialog<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    bool barrierDismissible = true,
    Color? barrierColor,
    String? barrierLabel,
    bool useSafeArea = true,
    bool useRootNavigator = true,
    RouteSettings? routeSettings,
    Offset? anchorPoint,
    TraversalEdgeBehavior? traversalEdgeBehavior,
    bool? requestFocus,
  }) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return showDialog<T>(
      context: context,
      builder: builder,
      barrierDismissible: barrierDismissible,
      barrierColor: barrierColor,
      barrierLabel: barrierLabel,
      useSafeArea: useSafeArea,
      useRootNavigator: useRootNavigator,
      routeSettings: routeSettings,
      anchorPoint: anchorPoint,
      traversalEdgeBehavior: traversalEdgeBehavior,
      requestFocus: requestFocus,
      animationStyle: reduced
          ? AnimationStyle.noAnimation
          : AnimationStyle(
              duration: AppMotion.dialog,
              reverseDuration: AppMotion.dialog,
              curve: AppMotion.emphasisCurve,
              reverseCurve: Curves.easeInCubic,
            ),
    );
  }

  static PageRoute<T> route<T>(BuildContext context, WidgetBuilder builder) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return PageRouteBuilder<T>(
      pageBuilder: (context, animation, secondaryAnimation) => builder(context),
      transitionDuration: reduced ? Duration.zero : AppMotion.page,
      reverseTransitionDuration: reduced ? Duration.zero : AppMotion.page,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        if (reduced) return child;
        final curved = CurvedAnimation(
          parent: animation,
          curve: AppMotion.emphasisCurve,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, .018),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    );
  }
}
