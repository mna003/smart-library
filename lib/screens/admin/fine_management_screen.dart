import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../utils/app_navigation.dart';

import '../../models/library_models.dart';
import '../../providers/borrowing_provider.dart';

class FineManagementScreen extends StatefulWidget {
  const FineManagementScreen({super.key, required this.adminId});
  final String adminId;
  @override
  State<FineManagementScreen> createState() => _FineManagementScreenState();
}

class _FineManagementScreenState extends State<FineManagementScreen> {
  String _status = 'unpaid';
  String _search = '';
  final Set<String> _processing = {};
  final Map<String, Stream<List<FineModel>>> _fineStreams = {};

  Stream<List<FineModel>> _streamForStatus() => _fineStreams.putIfAbsent(
    _status,
    () => context.read<BorrowingProvider>().allFines(status: _status),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Fine management')),
    body: StreamBuilder<List<FineModel>>(
      stream: _streamForStatus(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('Fines could not be loaded.'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final items = snapshot.data!;
        final filtered = items
            .where(
              (fine) =>
                  '${fine.studentName} ${fine.bookTitle} ${fine.studentId} ${fine.bookId}'
                      .toLowerCase()
                      .contains(_search.toLowerCase()),
            )
            .toList();
        final totals = <String, int>{};
        for (final fine in filtered.where((fine) => fine.status == 'unpaid')) {
          totals[fine.currency] = (totals[fine.currency] ?? 0) + fine.amount;
        }
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  labelText: 'Search student or book',
                ),
                onChanged: (value) => setState(() => _search = value),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'Outstanding in latest-250 query: ${totals.isEmpty ? '0' : totals.entries.map((e) => '${e.value} ${e.key}').join(', ')}',
                    ),
                  ),
                  DropdownButton<String>(
                    value: _status,
                    items: const [
                      DropdownMenuItem(
                        value: 'unpaid',
                        child: Text('Outstanding'),
                      ),
                      DropdownMenuItem(value: 'paid', child: Text('Paid')),
                    ],
                    onChanged: (value) =>
                        setState(() => _status = value ?? 'unpaid'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        _search.isEmpty
                            ? 'No ${_status == 'paid' ? 'paid' : 'outstanding'} fines.'
                            : 'No matching fines.',
                      ),
                    )
                  : ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (context, index) =>
                          _fineCard(context, filtered[index]),
                    ),
            ),
          ],
        );
      },
    ),
  );

  Widget _fineCard(BuildContext context, FineModel fine) => Card(
    margin: const EdgeInsets.fromLTRB(14, 4, 14, 6),
    child: ListTile(
      title: Text(fine.bookTitle),
      subtitle: Text(
        '${fine.studentName} · ${fine.studentId}\n${fine.chargeableOverdueDays} started day(s) × ${fine.dailyFineRate} ${fine.currency}\nDue ${DateFormat.yMMMd().format(fine.effectiveDueAt.toLocal())} · returned ${DateFormat.yMMMd().format(fine.returnedAt.toLocal())} · ${fine.status.toUpperCase()}',
      ),
      isThreeLine: true,
      trailing: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('${fine.amount} ${fine.currency}'),
          if (fine.status == 'unpaid')
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.primary,
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: EdgeInsets.zero,
              ),
              onPressed: _processing.contains(fine.id)
                  ? null
                  : () => _confirmPayment(fine),
              child: Text(
                _processing.contains(fine.id) ? 'Saving…' : 'Mark paid',
                style: TextStyle(color: Theme.of(context).colorScheme.primary),
              ),
            ),
        ],
      ),
      onTap: () => AppNavigation.dialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(fine.bookTitle),
          content: Text(
            'Student: ${fine.studentName}\nStudent ID: ${fine.studentId}\nFine: ${fine.amount} ${fine.currency}\nStatus: ${fine.status}\nAssessed: ${DateFormat.yMMMMd().format(fine.assessedAt.toLocal())}${fine.paidAt == null ? '' : '\nPaid: ${DateFormat.yMMMMd().format(fine.paidAt!.toLocal())}'}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> _confirmPayment(FineModel fine) async {
    final controller = TextEditingController();
    final reference = await AppNavigation.dialog<String?>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Record payment'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Confirm receipt of ${fine.amount} ${fine.currency} from ${fine.studentName}?',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: 'Optional reference or note',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Confirm received'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (reference == null || !mounted) return;
    setState(() => _processing.add(fine.id));
    try {
      await context.read<BorrowingProvider>().recordFinePayment(
        fine,
        widget.adminId,
        reference: reference,
      );
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Payment recorded.')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Payment was not recorded: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _processing.remove(fine.id));
    }
  }
}
