import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/book_model.dart';
import '../../models/library_models.dart';
import '../../models/user_model.dart';
import '../../providers/borrowing_provider.dart';
import '../../utils/app_theme.dart';
import '../../utils/library_clock.dart';
import '../../utils/app_navigation.dart';
import '../../utils/book_categories.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/book_widgets.dart';
import 'book_catalog_screen.dart';

class MyBooksScreen extends StatefulWidget {
  const MyBooksScreen({super.key, required this.profile, this.clock});
  final UserModel profile;
  final LibraryClock? clock;

  @override
  State<MyBooksScreen> createState() => _MyBooksScreenState();
}

class _MyBooksScreenState extends State<MyBooksScreen> {
  BorrowingProvider? _borrowing;
  Stream<List<IssuedBookModel>>? _loans;
  Stream<List<IssueRequestModel>>? _requests;
  Stream<List<ReservationModel>>? _reservations;
  Stream<List<ExtensionRequestModel>>? _extensions;
  Stream<LibrarySettingsModel>? _settings;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_borrowing == null) {
      _borrowing = context.read<BorrowingProvider>();
      _loans = _borrowing!.loansFor(widget.profile.uid);
      _requests = _borrowing!.requestsFor(widget.profile.uid);
      _reservations = _borrowing!.reservationsFor(widget.profile.uid);
      _extensions = _borrowing!.extensionsFor(widget.profile.uid);
      _settings = _borrowing!.settingsStream();
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<IssuedBookModel>>(
    stream: _loans,
    builder: (context, loans) => StreamBuilder<List<IssueRequestModel>>(
      stream: _requests,
      builder: (context, requests) => StreamBuilder<List<ReservationModel>>(
        stream: _reservations,
        builder: (context, reservations) => StreamBuilder<List<ExtensionRequestModel>>(
          stream: _extensions,
          builder: (context, extensions) => StreamBuilder<LibrarySettingsModel>(
            stream: _settings,
            builder: (context, settingsSnapshot) {
              if ([
                    loans,
                    requests,
                    reservations,
                    extensions,
                  ].any((s) => s.hasError) ||
                  settingsSnapshot.hasError) {
                return const Center(
                  child: Text('Borrowing activity could not be loaded.'),
                );
              }
              if (!loans.hasData ||
                  !requests.hasData ||
                  !reservations.hasData ||
                  !extensions.hasData ||
                  !settingsSnapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final active = loans.data!
                  .where((l) => l.status == 'active')
                  .toList();
              final history = loans.data!
                  .where((l) => l.status == 'returned')
                  .toList();
              final pending = requests.data!
                  .where((r) => r.status == 'pending')
                  .toList();
              final reservationsForUser = reservations.data!;
              final extensionRequests = extensions.data!;
              final pendingExtensionLoans = extensionRequests
                  .where((e) => e.status == 'pending')
                  .map((e) => e.loanId)
                  .toSet();
              final pendingReservations = <String, IssueRequestModel>{};
              final fulfilledReservations = <String>{};
              for (final request in requests.data!) {
                final id = request.reservationId;
                if (id == null) continue;
                if (request.status == 'pending') {
                  pendingReservations[id] = request;
                }
                if (request.status == 'approved') fulfilledReservations.add(id);
              }
              final settings = settingsSnapshot.data!;
              final now = (widget.clock ?? systemLibraryClock)();
              if (active.isEmpty &&
                  pending.isEmpty &&
                  history.isEmpty &&
                  reservationsForUser.isEmpty &&
                  extensionRequests.isEmpty) {
                return Center(
                  child: EmptyStateWidget(
                    title: 'Your reading starts here',
                    message: 'Borrowing requests, reservations and returned books will appear here.',
                    icon: Icons.auto_stories_outlined,
                    action: FilledButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        AppNavigation.route<void>(
                          context,
                          (_) => const BookCatalogScreen(),
                        ),
                      ),
                      icon: const Icon(Icons.explore_rounded),
                      label: const Text('Browse catalog'),
                    ),
                  ),
                );
              }
              final rows = <Widget Function(BuildContext)>[];
              void section(String label) => rows.add((_) => _Heading(label));
              if (active.isNotEmpty) {
                section('Currently borrowed');
                for (final loan in active) {
                  rows.add(
                    (context) => _LoanTile(
                      loan: loan,
                      now: now,
                      pendingExtension: pendingExtensionLoans.contains(loan.id),
                      canRequestExtension: _canRequestExtension(
                        loan,
                        extensionRequests,
                        reservationsForUser,
                        settings,
                        now,
                      ),
                      onRequestExtension: () =>
                          _requestExtension(context, loan),
                    ),
                  );
                }
              }
              if (pending.isNotEmpty) {
                section('Pending requests');
                for (final request in pending) {
                  rows.add(
                    (context) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        title: Text(request.bookTitle),
                        subtitle: Text(
                          request.reservationId == null
                              ? 'Waiting for librarian approval'
                              : 'Reservation claim · waiting for librarian approval',
                        ),
                        trailing: TextButton(
                          onPressed: () => _cancelRequest(context, request),
                          child: const Text('Cancel'),
                        ),
                      ),
                    ),
                  );
                }
              }
              if (reservationsForUser.isNotEmpty) {
                section('Reservations');
                for (final reservation in reservationsForUser) {
                  rows.add(
                    (context) => _ReservationTile(
                      reservation: reservation,
                      linkedRequest: pendingReservations[reservation.id],
                      isFulfilled: fulfilledReservations.contains(
                        reservation.id,
                      ),
                      onClaim: () => _claim(context, reservation),
                      onCancel: () => _cancelReservation(context, reservation),
                    ),
                  );
                }
              }
              if (extensionRequests.isNotEmpty) {
                section('Extension requests');
                for (final request in extensionRequests) {
                  rows.add(
                    (context) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: Icon(
                          request.status == 'approved'
                              ? Icons.check_circle_outline
                              : request.status == 'rejected'
                              ? Icons.cancel_outlined
                              : Icons.schedule,
                          color: request.status == 'approved'
                              ? Theme.of(context).colorScheme.primary
                              : null,
                        ),
                        title: Text(request.bookTitle),
                        subtitle: Text(
                          '${request.status.toUpperCase()} · ${request.approvedDueAt == null ? 'Current due date ${_date(context, request.currentDueAt)}' : 'New due date ${_date(context, request.approvedDueAt)}'}${request.rejectionReason == null ? '' : '\n${request.rejectionReason}'}',
                        ),
                        trailing: request.status == 'pending'
                            ? TextButton(
                                onPressed: () =>
                                    _cancelExtension(context, request),
                                child: const Text('Cancel'),
                              )
                            : null,
                        isThreeLine: request.rejectionReason != null,
                      ),
                    ),
                  );
                }
              }
              if (history.isNotEmpty) {
                section('Returned history');
                for (final loan in history) {
                  rows.add((context) => _ReturnedLoanTile(loan: loan));
                }
              }
              return ListView.builder(
                key: const PageStorageKey('my-books-sections'),
                padding: const EdgeInsets.all(16),
                itemCount: rows.length,
                itemBuilder: (context, index) => rows[index](context),
              );
            },
          ),
        ),
      ),
    ),
  );

  bool _canRequestExtension(
    IssuedBookModel loan,
    List<ExtensionRequestModel> extensions,
    List<ReservationModel> reservations,
    LibrarySettingsModel settings,
    DateTime now,
  ) {
    final pending = extensions.any(
      (request) => request.loanId == loan.id && request.status == 'pending',
    );
    final waiting = reservations.any(
      (reservation) =>
          reservation.bookId == loan.bookId && reservation.status == 'waiting',
    );
    final overdue = loan.isOverdueAt(now);
    return loan.status == 'active' &&
        loan.dueAt != null &&
        !pending &&
        (settings.allowOverdueExtensions || !overdue) &&
        loan.approvedExtensions < settings.maxExtensionsPerLoan &&
        (!settings.blockExtensionWhenReserved || !waiting);
  }

  Future<void> _requestExtension(
    BuildContext context,
    IssuedBookModel loan,
  ) async {
    final reason = TextEditingController();
    final confirmed = await AppNavigation.dialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Request a loan extension?'),
        content: TextField(
          controller: reason,
          maxLength: 500,
          decoration: const InputDecoration(labelText: 'Reason (optional)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Send request'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await context.read<BorrowingProvider>().requestExtension(
        loan: loan,
        student: widget.profile,
        reason: reason.text,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Extension request sent.')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_message(e))));
      }
    }
  }

  Future<void> _claim(
    BuildContext context,
    ReservationModel reservation,
  ) async {
    try {
      await context.read<BorrowingProvider>().claimReservation(
        reservation,
        widget.profile,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Claim sent for librarian approval.')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_message(e))));
      }
    }
  }

  Future<void> _cancelReservation(
    BuildContext context,
    ReservationModel reservation,
  ) async {
    try {
      await context.read<BorrowingProvider>().cancelReservation(
        reservation,
        widget.profile.uid,
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_message(e))));
      }
    }
  }

  Future<void> _cancelRequest(
    BuildContext context,
    IssueRequestModel request,
  ) async {
    try {
      await context.read<BorrowingProvider>().cancelRequest(
        request,
        widget.profile.uid,
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_message(e))));
      }
    }
  }

  Future<void> _cancelExtension(
    BuildContext context,
    ExtensionRequestModel request,
  ) async {
    try {
      await context.read<BorrowingProvider>().cancelExtension(
        request,
        widget.profile.uid,
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_message(e))));
      }
    }
  }

  static String _date(BuildContext context, DateTime? date) => date == null
      ? '—'
      : MaterialLocalizations.of(context).formatMediumDate(date.toLocal());
  static String _message(Object error) =>
      error.toString().replaceFirst('Bad state: ', '');
}

class _ReservationTile extends StatefulWidget {
  const _ReservationTile({
    required this.reservation,
    required this.onClaim,
    required this.onCancel,
    this.isFulfilled = false,
    this.linkedRequest,
  });
  final ReservationModel reservation;
  final Future<void> Function() onClaim;
  final VoidCallback onCancel;
  final bool isFulfilled;
  final IssueRequestModel? linkedRequest;
  @override
  State<_ReservationTile> createState() => _ReservationTileState();
}

class _ReservationTileState extends State<_ReservationTile> {
  bool _claiming = false;

  Future<void> _claim() async {
    if (_claiming) return;
    setState(() => _claiming = true);
    try {
      await widget.onClaim();
    } finally {
      if (mounted) setState(() => _claiming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reservation = widget.reservation;
    final status = reservation.status;
    final displayStatus = widget.isFulfilled
        ? 'FULFILLED'
        : status.toUpperCase();
    final narrow =
        MediaQuery.sizeOf(context).width < 390 ||
        MediaQuery.textScalerOf(context).scale(1) > 1.2;
    if (narrow) {
      return Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _cover(context),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          reservation.bookTitle,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _summary(context, displayStatus),
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (widget.isFulfilled)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Fulfilled',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                )
              else if (status == 'ready')
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: Wrap(
                    spacing: 4,
                    children: [
                      TextButton.icon(
                        onPressed: _claiming ? null : _claim,
                        icon: _claiming
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.check_circle_outline_rounded),
                        label: const Text('Claim Reservation'),
                      ),
                      IconButton(
                        tooltip: 'Cancel reservation',
                        onPressed: _claiming ? null : widget.onCancel,
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                )
              else if (status == 'waiting')
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    tooltip: 'Cancel reservation',
                    onPressed: widget.onCancel,
                    icon: const Icon(Icons.close_rounded),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: _cover(context),
        title: Text(reservation.bookTitle),
        subtitle: Text(_summary(context, displayStatus)),
        isThreeLine:
            widget.linkedRequest != null ||
            (!widget.isFulfilled && reservation.claimDeadline != null),
        trailing: widget.isFulfilled
            ? const Icon(Icons.check_circle_outline)
            : status == 'ready'
            ? Wrap(
                spacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton(
                    onPressed: _claiming ? null : _claim,
                    child: _claiming
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Claim Reservation'),
                  ),
                  IconButton(
                    tooltip: 'Cancel reservation',
                    onPressed: _claiming ? null : widget.onCancel,
                    icon: const Icon(Icons.close),
                  ),
                ],
              )
            : ['waiting', 'ready'].contains(status)
            ? IconButton(
                tooltip: 'Cancel reservation',
                onPressed: widget.onCancel,
                icon: const Icon(Icons.close),
              )
            : null,
      ),
    );
  }

  Widget _cover(BuildContext context) {
    final category = BookCategories.forName('Other');
    return BookCoverImage(
      coverUrl: widget.reservation.coverUrl,
      allowRemote: BookModel.isSupportedCoverUrl(widget.reservation.coverUrl),
      category: category.name,
      title: '',
      fallbackIcon: Icons.bookmark_outline_rounded,
      fallbackColor: BookCategories.colorFor(context, category.name),
      height: 60,
      width: 40,
    );
  }

  String _summary(BuildContext context, String displayStatus) =>
      'Queue #${widget.reservation.queueOrder} · $displayStatus${widget.linkedRequest == null ? '' : '\nRequest ${widget.linkedRequest!.id} · awaiting approval'}${widget.isFulfilled || widget.reservation.claimDeadline == null ? '' : '\nClaim by ${MaterialLocalizations.of(context).formatMediumDate(widget.reservation.claimDeadline!.toLocal())} ${TimeOfDay.fromDateTime(widget.reservation.claimDeadline!.toLocal()).format(context)}'}';
}

class _Heading extends StatelessWidget {
  const _Heading(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 12, 2, 8),
    child: Text(
      label,
      key: ValueKey(
        'my-books-section-${label.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}',
      ),
      style: Theme.of(context).textTheme.titleMedium,
    ),
  );
}

class _LoanTile extends StatelessWidget {
  const _LoanTile({
    required this.loan,
    required this.now,
    this.pendingExtension = false,
    this.canRequestExtension = true,
    this.onRequestExtension,
  });
  final IssuedBookModel loan;
  final DateTime now;
  final bool pendingExtension;
  final bool canRequestExtension;
  final VoidCallback? onRequestExtension;
  @override
  Widget build(BuildContext context) {
    final due = loan.dueAt;
    final warn =
        loan.isOverdueAt(now) ||
        (due != null && due.difference(now).inHours <= 72 && due.isAfter(now));
    final category = BookCategories.forName('Other');
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: BookCoverImage(
          coverUrl: loan.coverUrl,
          allowRemote: BookModel.isSupportedCoverUrl(loan.coverUrl),
          category: category.name,
          title: '',
          author: '',
          fallbackIcon: Icons.menu_book_rounded,
          fallbackColor: BookCategories.colorFor(context, category.name),
          height: 60,
          width: 40,
        ),
        title: Text(loan.bookTitle),
        subtitle: Text(
          'Issued: ${loan.issuedAt == null ? '—' : MaterialLocalizations.of(context).formatMediumDate(loan.issuedAt!.toLocal())}\nDue: ${due == null ? '—' : MaterialLocalizations.of(context).formatMediumDate(due.toLocal())}\n${loan.isOverdueAt(now) ? 'Overdue' : '${loan.daysRemainingAt(now)} days remaining'}${loan.approvedExtensions > 0 ? '\nExtensions: ${loan.approvedExtensions}' : ''}${pendingExtension ? '\nExtension request pending' : ''}',
        ),
        isThreeLine: true,
        trailing: canRequestExtension
            ? IconButton(
                tooltip: 'Request extension',
                onPressed: onRequestExtension,
                icon: const Icon(Icons.more_time_rounded),
              )
            : Icon(
                warn ? Icons.warning_amber_rounded : Icons.check_circle_outline,
                color: warn ? Colors.orange : null,
              ),
      ),
    );
  }
}

class _ReturnedLoanTile extends StatelessWidget {
  const _ReturnedLoanTile({required this.loan});
  final IssuedBookModel loan;

  @override
  Widget build(BuildContext context) {
    final category = BookCategories.forName('Other');
    final returnedDate = loan.returnedAt == null
        ? 'Date unavailable'
        : MaterialLocalizations.of(context)
              .formatMediumDate(loan.returnedAt!.toLocal());
    final issuedDate = loan.issuedAt == null
        ? null
        : MaterialLocalizations.of(context)
              .formatMediumDate(loan.issuedAt!.toLocal());
    final success = AppTheme.successFor(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            BookCoverImage(
              coverUrl: loan.coverUrl,
              allowRemote: BookModel.isSupportedCoverUrl(loan.coverUrl),
              category: category.name,
              title: '',
              author: '',
              fallbackIcon: Icons.menu_book_rounded,
              fallbackColor: BookCategories.colorFor(context, category.name),
              height: 63,
              width: 42,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    loan.bookTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: success.withValues(alpha: .12),
                          borderRadius: BorderRadius.circular(AppRadii.pill),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          child: Text(
                            'RETURNED',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: success,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                      ),
                      Text(
                        'Returned $returnedDate',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                  if (issuedDate != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Issued $issuedDate',
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: AppTheme.secondaryTextFor(context)),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
