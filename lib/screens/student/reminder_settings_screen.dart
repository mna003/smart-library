import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/borrowing_provider.dart';
import '../../services/local_reminder_service.dart';

class ReminderSettingsScreen extends StatefulWidget {
  const ReminderSettingsScreen({super.key, required this.uid, this.service});
  final String uid;
  final LocalReminderService? service;
  @override
  State<ReminderSettingsScreen> createState() => _ReminderSettingsScreenState();
}

class _ReminderSettingsScreenState extends State<ReminderSettingsScreen> {
  late final LocalReminderService _service =
      widget.service ?? LocalReminderService();
  late Future<ReminderPreferences> _preferences = _service.preferencesFor(
    widget.uid,
  );
  bool _saving = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Loan reminders')),
    body: FutureBuilder<ReminderPreferences>(
      future: _preferences,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Reminder preferences could not be loaded.'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final value = snapshot.data!;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SwitchListTile(
              title: const Text('Enable local reminders'),
              subtitle: const Text(
                'Notifications are scheduled on this device.',
              ),
              value: value.enabled,
              onChanged: _saving
                  ? null
                  : (enabled) => _save(value.copy(enabled: enabled)),
            ),
            SwitchListTile(
              title: const Text('Due-soon reminders'),
              subtitle: const Text('Three days, one day and the due date.'),
              value: value.dueSoon,
              onChanged: _saving
                  ? null
                  : (enabled) => _save(value.copy(dueSoon: enabled)),
            ),
            SwitchListTile(
              title: const Text('Overdue reminder'),
              subtitle: const Text('One day after the due date.'),
              value: value.overdue,
              onChanged: _saving
                  ? null
                  : (enabled) => _save(value.copy(overdue: enabled)),
            ),
            if (_saving) const LinearProgressIndicator(),
            const SizedBox(height: 12),
            const Text(
              'Android may delay inexact reminders because of Doze or device battery settings. Loan changes are synchronized when the app is open; remote changes cannot be detected while it is closed.',
            ),
          ],
        );
      },
    ),
  );

  Future<void> _save(ReminderPreferences value) async {
    setState(() => _saving = true);
    final borrowing = context.read<BorrowingProvider>();
    try {
      final saved = await _service.setPreferences(widget.uid, value);
      final loans = await borrowing.loansFor(widget.uid).first;
      await _service.sync(widget.uid, loans, preferences: saved);
      if (!mounted) return;
      setState(() {
        _preferences = Future.value(saved);
        _saving = false;
      });
      if (value.enabled && !saved.enabled) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Notifications are disabled or permission was denied.',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) setState(() => _saving = false);
    }
  }
}

extension on ReminderPreferences {
  ReminderPreferences copy({bool? enabled, bool? dueSoon, bool? overdue}) =>
      ReminderPreferences(
        enabled: enabled ?? this.enabled,
        dueSoon: dueSoon ?? this.dueSoon,
        overdue: overdue ?? this.overdue,
      );
}
