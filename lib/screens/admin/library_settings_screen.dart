import 'package:provider/provider.dart';
import 'package:flutter/material.dart';

import '../../models/library_models.dart';
import '../../providers/borrowing_provider.dart';
import '../../services/fine_calculator.dart';

class LibrarySettingsScreen extends StatefulWidget {
  const LibrarySettingsScreen({super.key});

  @override
  State<LibrarySettingsScreen> createState() => _LibrarySettingsScreenState();
}

class _LibrarySettingsScreenState extends State<LibrarySettingsScreen> {
  BorrowingProvider get _service => context.read<BorrowingProvider>();
  late final Future<LibrarySettingsModel> _future = _service.settings();
  final _max = TextEditingController();
  final _days = TextEditingController();
  final _reservations = TextEditingController();
  final _claimHours = TextEditingController();
  final _extensionDays = TextEditingController();
  final _maxExtensions = TextEditingController();
  final _finePerDay = TextEditingController();
  final _fineCurrency = TextEditingController();
  final _fineGraceDays = TextEditingController();
  bool _allowOverdue = false;
  bool _blockWhenReserved = true;
  bool _finesEnabled = true;
  bool _saving = false;
  bool _loaded = false;

  @override
  void dispose() {
    _max.dispose();
    _days.dispose();
    _reservations.dispose();
    _claimHours.dispose();
    _extensionDays.dispose();
    _maxExtensions.dispose();
    _finePerDay.dispose();
    _fineCurrency.dispose();
    _fineGraceDays.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Library settings')),
    body: FutureBuilder<LibrarySettingsModel>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('Settings could not be loaded.'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (!_loaded) {
          _max.text = '${snapshot.data!.maxActiveLoans}';
          _days.text = '${snapshot.data!.loanDurationDays}';
          _reservations.text = '${snapshot.data!.maxActiveReservations}';
          _claimHours.text = '${snapshot.data!.reservationClaimHours}';
          _extensionDays.text = '${snapshot.data!.extensionDurationDays}';
          _maxExtensions.text = '${snapshot.data!.maxExtensionsPerLoan}';
          _finePerDay.text = '${snapshot.data!.finePerDay}';
          _fineCurrency.text = snapshot.data!.fineCurrency;
          _fineGraceDays.text = '${snapshot.data!.fineGraceDays}';
          _allowOverdue = snapshot.data!.allowOverdueExtensions;
          _blockWhenReserved = snapshot.data!.blockExtensionWhenReserved;
          _finesEnabled = snapshot.data!.finesEnabled;
          _loaded = true;
        }
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Borrowing policy',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _max,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Maximum active loans per student',
                helperText: 'Allowed range: 1–20',
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _days,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Loan duration in days',
                helperText: 'Allowed range: 1–90',
              ),
            ),
            const SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Require administrator approval'),
              value: true,
              onChanged: null,
            ),
            const SizedBox(height: 12),
            const Divider(height: 32),
            Text('Reservations', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            TextField(
              controller: _reservations,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Maximum active reservations per student',
                helperText: 'Allowed range: 1–10',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _claimHours,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Claim window in hours',
                helperText: 'Allowed range: 1–168',
              ),
            ),
            const Divider(height: 32),
            Text(
              'Loan extensions',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _extensionDays,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Extension duration in days',
                helperText: 'Allowed range: 1–30',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _maxExtensions,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Maximum extensions per loan',
                helperText: 'Allowed range: 0–3',
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Allow extensions for overdue loans'),
              value: _allowOverdue,
              onChanged: (value) => setState(() => _allowOverdue = value),
            ),
            const Divider(height: 32),
            Text(
              'Overdue fines',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Assess overdue fines'),
              value: _finesEnabled,
              onChanged: (value) => setState(() => _finesEnabled = value),
            ),
            TextField(
              controller: _finePerDay,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText:
                    'Fine per started overdue day (${_fineCurrency.text})',
                helperText:
                    'Whole currency units, maximum $maxFinePerDay per day',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _fineCurrency,
              textCapitalization: TextCapitalization.characters,
              maxLength: 3,
              decoration: const InputDecoration(
                labelText: 'Currency code',
                helperText: 'Three uppercase letters, for example PKR',
              ),
            ),
            TextField(
              controller: _fineGraceDays,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Fine grace period in days',
                helperText: 'Allowed range: 0–365',
              ),
            ),
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.info_outline),
              title: Text('Unpaid-fine borrowing block is disabled'),
              subtitle: Text(
                'Finalized fines are tracked securely; the optional borrowing restriction is left off until a lower-cost atomic account design is available.',
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Block extensions while reservations are waiting',
              ),
              value: _blockWhenReserved,
              onChanged: (value) => setState(() => _blockWhenReserved = value),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const CircularProgressIndicator()
                  : const Text('Save settings'),
            ),
          ],
        );
      },
    ),
  );

  Future<void> _save() async {
    final maxLoans = int.tryParse(_max.text);
    final duration = int.tryParse(_days.text);
    final reservations = int.tryParse(_reservations.text);
    final claimHours = int.tryParse(_claimHours.text);
    final extensionDays = int.tryParse(_extensionDays.text);
    final maxExtensions = int.tryParse(_maxExtensions.text);
    final finePerDay = int.tryParse(_finePerDay.text);
    final fineGraceDays = int.tryParse(_fineGraceDays.text);
    final currency = _fineCurrency.text.trim().toUpperCase();
    if (maxLoans == null ||
        duration == null ||
        reservations == null ||
        claimHours == null ||
        extensionDays == null ||
        maxExtensions == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter valid whole numbers.')),
      );
      return;
    }
    if (finePerDay == null ||
        finePerDay < 0 ||
        finePerDay > maxFinePerDay ||
        fineGraceDays == null ||
        fineGraceDays < 0 ||
        fineGraceDays > 365 ||
        !RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Enter a valid fine rate, currency code, and grace period.',
          ),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await _service.saveSettings(
        LibrarySettingsModel(
          maxActiveLoans: maxLoans,
          loanDurationDays: duration,
          maxActiveReservations: reservations,
          reservationClaimHours: claimHours,
          extensionDurationDays: extensionDays,
          maxExtensionsPerLoan: maxExtensions,
          allowOverdueExtensions: _allowOverdue,
          blockExtensionWhenReserved: _blockWhenReserved,
          finePerDay: finePerDay,
          fineCurrency: currency,
          fineGraceDays: fineGraceDays,
          finesEnabled: _finesEnabled,
          blockBorrowingWithUnpaidFines: false,
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Library settings saved.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
