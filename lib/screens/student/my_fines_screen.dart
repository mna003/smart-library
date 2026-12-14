import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/library_models.dart';
import '../../models/user_model.dart';
import '../../providers/borrowing_provider.dart';
import '../../services/fine_calculator.dart';
import '../../utils/library_clock.dart';

class MyFinesScreen extends StatefulWidget {
  const MyFinesScreen({super.key, required this.profile});
  final UserModel profile;

  @override
  State<MyFinesScreen> createState() => _MyFinesScreenState();
}

class _MyFinesScreenState extends State<MyFinesScreen> {
  Stream<List<FineModel>>? _fines;
  Stream<Map<String, int>>? _balances;
  Stream<List<IssuedBookModel>>? _loans;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_fines == null) {
      final borrowing = context.read<BorrowingProvider>();
      _fines = borrowing.finesFor(widget.profile.uid);
      _balances = borrowing.fineBalanceFor(widget.profile.uid);
      _loans = borrowing.loansFor(widget.profile.uid);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('My fines')),
    body: StreamBuilder<List<FineModel>>(
      stream: _fines,
      builder: (context, fines) {
        if (fines.hasError) {
          return const Center(child: Text('Fine history could not be loaded.'));
        }
        if (!fines.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        return StreamBuilder<Map<String, int>>(
          stream: _balances,
          builder: (context, balances) {
            if (balances.hasError) {
              return const Center(
                child: Text('Outstanding balance could not be loaded.'),
              );
            }
            if (!balances.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            return StreamBuilder<List<IssuedBookModel>>(
              stream: _loans,
              builder: (context, loans) {
                if (loans.hasError) {
                  return const Center(
                    child: Text('Loan estimates could not be loaded.'),
                  );
                }
                if (!loans.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final estimates = loans.data!
                    .where((loan) => loan.status == 'active')
                    .map(
                      (loan) => (
                        loan,
                        const FineCalculator().assessLoan(
                          loan,
                          at: systemLibraryClock(),
                        ),
                      ),
                    )
                    .where((entry) => entry.$2.amount > 0)
                    .toList();
                final values = fines.data!;
                final outstanding = values
                    .where((fine) => fine.status == 'unpaid')
                    .toList();
                final paid = values
                    .where((fine) => fine.status == 'paid')
                    .toList();
                final recordedLoanIds = values
                    .map((fine) => fine.loanId)
                    .toSet();
                final pendingRecords = loans.data!
                    .where(
                      (loan) =>
                          loan.status == 'returned' &&
                          loan.finePolicyEvaluatedAt != null &&
                          !recordedLoanIds.contains(loan.id),
                    )
                    .map(
                      (loan) => (
                        loan,
                        const FineCalculator().assessLoan(
                          loan,
                          at: loan.returnedAt ?? loan.finePolicyEvaluatedAt!,
                        ),
                      ),
                    )
                    .where((item) => item.$2.amount > 0)
                    .toList();
                final displayedBalances = Map<String, int>.from(balances.data!);
                for (final (_, assessment) in pendingRecords) {
                  displayedBalances[assessment.currency] =
                      (displayedBalances[assessment.currency] ?? 0) +
                      assessment.amount;
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.account_balance_wallet_outlined,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Text(
                                    'Finalized unpaid balance',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Only returned loans are payable fines.',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              displayedBalances.entries.isEmpty
                                  ? '0 PKR'
                                  : displayedBalances.entries
                                        .map((e) => '${e.value} ${e.key}')
                                        .join(' · '),
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Estimated on active loans',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    if (estimates.isEmpty)
                      const ListTile(
                        leading: Icon(Icons.check_circle_outline_rounded),
                        title: Text('No active loan fines are accumulating.'),
                      ),
                    for (final (loan, assessment) in estimates)
                      ListTile(
                        leading: const Icon(Icons.hourglass_bottom),
                        title: Text(loan.bookTitle),
                        subtitle: Text(
                          '${assessment.chargeableDays} started overdue day(s) · ${assessment.dailyRate} ${assessment.currency}/day · estimate only',
                        ),
                        trailing: Text(
                          '${assessment.amount} ${assessment.currency}',
                        ),
                      ),
                    const Divider(height: 28),
                    Text(
                      'Outstanding finalized fines',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    if (outstanding.isEmpty)
                      const ListTile(
                        leading: Icon(Icons.account_balance_wallet_outlined),
                        title: Text('No finalized fines are outstanding.'),
                        subtitle: Text('Any amount due will appear here.'),
                      ),
                    for (final fine in outstanding) _FineTile(fine: fine),
                    for (final (loan, assessment) in pendingRecords)
                      ListTile(
                        leading: const Icon(Icons.sync_outlined),
                        title: Text(loan.bookTitle),
                        subtitle: const Text(
                          'Final amount is secured on the returned loan. The fine record is waiting for administrator synchronization.',
                        ),
                        trailing: Text(
                          '${assessment.amount} ${assessment.currency}',
                        ),
                      ),
                    const Divider(height: 28),
                    Text(
                      'Paid history',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    if (paid.isEmpty)
                      const ListTile(
                        leading: Icon(Icons.receipt_long_outlined),
                        title: Text('No payments recorded yet.'),
                        subtitle: Text('Recorded payments will remain here.'),
                      ),
                    for (final fine in paid) _FineTile(fine: fine),
                  ],
                );
              },
            );
          },
        );
      },
    ),
  );
}

class _FineTile extends StatelessWidget {
  const _FineTile({required this.fine});
  final FineModel fine;
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: ListTile(
      leading: Icon(
        fine.status == 'paid'
            ? Icons.check_circle_outline
            : Icons.receipt_long_outlined,
      ),
      title: Text(fine.bookTitle),
      subtitle: Text(
        'Due ${DateFormat.yMMMd().format(fine.effectiveDueAt.toLocal())} · returned ${DateFormat.yMMMd().format(fine.returnedAt.toLocal())}\n${fine.chargeableOverdueDays} day(s) · ${fine.dailyFineRate} ${fine.currency}/day · ${fine.status.toUpperCase()}',
      ),
      isThreeLine: true,
      trailing: Text(
        '${fine.amount} ${fine.currency}',
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: fine.status == 'paid'
              ? Theme.of(context).colorScheme.onSurfaceVariant
              : Theme.of(context).colorScheme.primary,
        ),
      ),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => FineDetailsScreen(
            profile: UserModel(
              uid: fine.studentId,
              name: fine.studentName,
              email: '',
              registrationNumber: '',
              department: '',
              role: 'student',
              isActive: true,
            ),
            fineId: fine.id,
          ),
        ),
      ),
    ),
  );
}

class FineDetailsScreen extends StatelessWidget {
  const FineDetailsScreen({
    super.key,
    required this.profile,
    required this.fineId,
  });
  final UserModel profile;
  final String fineId;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Fine details')),
    body: StreamBuilder<FineModel?>(
      stream: context.read<BorrowingProvider>().fineById(profile.uid, fineId),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('Fine details are unavailable.'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final fine = snapshot.data;
        if (fine == null) {
          return const Center(child: Text('This fine is unavailable.'));
        }
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              fine.bookTitle,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Text('Student: ${fine.studentName}'),
            Text('Loan: ${fine.loanId}'),
            Text(
              'Due: ${DateFormat.yMMMMd().add_jm().format(fine.effectiveDueAt.toLocal())}',
            ),
            Text(
              'Returned: ${DateFormat.yMMMMd().add_jm().format(fine.returnedAt.toLocal())}',
            ),
            Text('Chargeable started days: ${fine.chargeableOverdueDays}'),
            Text('Daily rate: ${fine.dailyFineRate} ${fine.currency}'),
            Text('Final amount: ${fine.amount} ${fine.currency}'),
            Text('Payment status: ${fine.status.toUpperCase()}'),
            if (fine.paidAt != null)
              Text(
                'Recorded paid: ${DateFormat.yMMMMd().add_jm().format(fine.paidAt!.toLocal())}',
              ),
            if (fine.paymentReference?.isNotEmpty == true)
              Text('Reference: ${fine.paymentReference}'),
          ],
        );
      },
    ),
  );
}
