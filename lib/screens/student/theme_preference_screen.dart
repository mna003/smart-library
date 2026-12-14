import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/theme_preference_provider.dart';
import '../../utils/app_theme.dart';

class ThemePreferenceScreen extends StatelessWidget {
  const ThemePreferenceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final preference = context.watch<ThemePreferenceController>();
    return Scaffold(
      appBar: AppBar(title: const Text('Appearance')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text(
            'Choose a theme',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Use your device setting or choose a preferred appearance for Smart Library.',
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: AppTheme.secondaryTextFor(context)),
          ),
          const SizedBox(height: AppSpacing.lg),
          Card(
            child: RadioGroup<ThemeMode>(
              groupValue: preference.themeMode,
              onChanged: (value) {
                if (value != null) {
                  context.read<ThemePreferenceController>().setThemeMode(value);
                }
              },
              child: Column(
                children: const [
                  _ThemeOption(
                    mode: ThemeMode.system,
                    title: 'System default',
                    subtitle: 'Follow your device appearance',
                    icon: Icons.brightness_auto_rounded,
                  ),
                  Divider(height: 1),
                  _ThemeOption(
                    mode: ThemeMode.light,
                    title: 'Light',
                    subtitle: 'A bright, paper-like reading space',
                    icon: Icons.light_mode_outlined,
                  ),
                  Divider(height: 1),
                  _ThemeOption(
                    mode: ThemeMode.dark,
                    title: 'Dark',
                    subtitle: 'A softer view in low light',
                    icon: Icons.dark_mode_outlined,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeOption extends StatelessWidget {
  const _ThemeOption({
    required this.mode,
    required this.title,
    required this.subtitle,
    required this.icon,
  });
  final ThemeMode mode;
  final String title;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) => RadioListTile<ThemeMode>(
    value: mode,
    secondary: Icon(icon, color: Theme.of(context).colorScheme.primary),
    title: Text(title),
    subtitle: Text(subtitle),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
  );
}
