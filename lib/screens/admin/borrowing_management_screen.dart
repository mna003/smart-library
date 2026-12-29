import 'package:provider/provider.dart';
import 'package:flutter/material.dart';

import '../../utils/app_navigation.dart';

import '../../models/library_models.dart';
import '../../providers/borrowing_provider.dart';

class BorrowingManagementScreen extends StatefulWidget {
  const BorrowingManagementScreen({super.key, required this.adminId});
  final String adminId;
  @override
  State<BorrowingManagementScreen> createState() =>
      _BorrowingManagementScreenState();
}

class _BorrowingManagementScreenState extends State<BorrowingManagementScreen> {
  int tab = 0;
  String statusFilter = 'pending';
  String search = '';
  Stream<List<IssueRequestModel>>? _requestStream;
  Stream<List<IssuedBookModel>>? _loanStream;
  BorrowingProvider get service => context.read<BorrowingProvider>();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _requestStream ??= service.allRequests();
    _loanStream ??= service.allLoans();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact =
          constraints.maxWidth < 480 ||
          MediaQuery.textScalerOf(context).scale(1) > 1.25;
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SegmentedButton<int>(
              segments: [
                const ButtonSegment(
                  value: 0,
                  label: Text(
                    'Requests',
                    key: ValueKey('admin-requests-segment'),
                  ),
                ),
                ButtonSegment(
                  value: 1,
                  label: Text(
                    compact ? 'Loans & returns' : 'Active loans & returns',
                    key: const ValueKey('admin-loans-returns-segment'),
                  ),
                ),
              ],
              selected: {tab},
              onSelectionChanged: (value) => setState(() => tab = value.first),
            ),
          ),
          Expanded(child: tab == 0 ? _requests() : _returns()),
        ],
      );
    },
  );
  Widget _requests() => StreamBuilder<List<IssueRequestModel>>(
    stream: _requestStream,
    builder: (context, s) {
      if (s.hasError) return const Center(child: Text('Requests unavailable.'));
      if (!s.hasData) return const Center(child: CircularProgressIndicator());
      final items = s.data!.where((r) {
        final q = search.trim().toLowerCase();
        return r.status == statusFilter &&
            (q.isEmpty ||
                r.bookTitle.toLowerCase().contains(q) ||
                r.studentName.toLowerCase().contains(q) ||
                r.studentEmail.toLowerCase().contains(q));
      }).toList();
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search students and books',
              ),
              onChanged: (v) => setState(() => search = v),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final status in const [
                  'pending',
                  'approved',
                  'rejected',
                  'cancelled',
                ])
                  Padding(
                    padding: const EdgeInsets.all(4),
                    child: ChoiceChip(
                      label: Text(
                        status[0].toUpperCase() + status.substring(1),
                      ),
                      selected: statusFilter == status,
                      onSelected: (_) => setState(() => statusFilter = status),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Text(
                      'No $statusFilter requests.',
                      key: ValueKey('admin-requests-empty-$statusFilter'),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final r = items[index];
                      return Card(
                        child: ListTile(
                          title: Text(r.bookTitle),
                          subtitle: Text(
                            '${r.studentName} · ${r.studentEmail}\n${r.status} · ${r.createdAt?.toLocal() ?? 'Submitted'}${r.rejectionReason == null ? '' : '\nReason: ${r.rejectionReason}'}',
                          ),
                          isThreeLine: true,
                          trailing: r.status == 'pending'
                              ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'Approve',
                                      icon: const Icon(
                                        Icons.check_circle_outline,
                                      ),
                                      onPressed: () => _act(r, true),
                                    ),
                                    IconButton(
                                      tooltip: 'Reject',
                                      icon: const Icon(Icons.cancel_outlined),
                                      onPressed: () => _act(r, false),
                                    ),
                                  ],
                                )
                              : null,
                        ),
                      );
                    },
                  ),
          ),
        ],
      );
    },
  );
  Widget _returns() => StreamBuilder<List<IssuedBookModel>>(
    stream: _loanStream,
    builder: (context, s) {
      if (s.hasError) return const Center(child: Text('Loans unavailable.'));
      if (!s.hasData) return const Center(child: CircularProgressIndicator());
      final items = s.data!.where((l) => l.status == 'active').toList();
      return ListView.builder(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final l = items[index];
          return Card(
            child: ListTile(
              title: Text(l.bookTitle),
              subtitle: Text(
                '${l.studentName} · due ${l.dueAt?.toLocal().toString().split(' ').first ?? '—'}${l.isOverdue ? ' · OVERDUE' : (l.dueAt != null && l.dueAt!.difference(DateTime.now()).inHours <= 72 ? ' · DUE SOON' : '')}',
              ),
              trailing: TextButton(
                onPressed: () => _return(l),
                child: const Text('Confirm return'),
              ),
            ),
          );
        },
      );
    },
  );
  Future<void> _act(IssueRequestModel r, bool approve) async {
    String? reason;
    if (!approve) {
      reason = await AppNavigation.dialog<String>(
        context: context,
        builder: (c) {
          final ctrl = TextEditingController();
          return AlertDialog(
            title: const Text('Reject request'),
            content: TextField(
              controller: ctrl,
              decoration: const InputDecoration(labelText: 'Reason (optional)'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, ctrl.text),
                child: const Text('Reject'),
              ),
            ],
          );
        },
      );
      if (reason == null) return;
    } else {
      final ok = await AppNavigation.dialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text(
            'Approve request?',
            key: ValueKey('admin-approve-request-dialog-title'),
          ),
          content: Text('Issue “${r.bookTitle}” to ${r.studentName}?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Approve'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      await service.decide(
        r,
        adminId: widget.adminId,
        approve: approve,
        reason: reason,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _return(IssuedBookModel loan) async {
    final ok = await AppNavigation.dialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text(
          'Confirm return?',
          key: ValueKey('admin-confirm-return-dialog-title'),
        ),
        content: Text('Mark “${loan.bookTitle}” returned?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Confirm return'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await service.returnBook(loan, widget.adminId);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }
}
