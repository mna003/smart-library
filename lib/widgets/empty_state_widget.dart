import 'package:flutter/material.dart';

class EmptyStateWidget extends StatelessWidget {
  const EmptyStateWidget({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.inbox_outlined,
    this.action,
  });

  final String title;
  final String message;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            constraints.maxHeight < 340 || constraints.maxWidth < 360;
        final dimension = compact ? 56.0 : 76.0;
        final content = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: dimension,
              height: dimension,
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: colors.primary, size: compact ? 27 : 34),
            ),
            SizedBox(height: compact ? 10 : 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: compact
                  ? Theme.of(context).textTheme.titleMedium
                  : Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: colors.onSurfaceVariant, height: 1.5),
            ),
            if (action != null) ...[
              SizedBox(height: compact ? 12 : 20),
              action!,
            ],
          ],
        );
        if (constraints.maxHeight < 340) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: SizedBox(width: double.infinity, child: content),
          );
        }
        return Center(
          child: Padding(
            padding: EdgeInsets.all(compact ? 20 : 32),
            child: content,
          ),
        );
      },
    );
  }
}
