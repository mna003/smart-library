import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/library_models.dart';
import '../../models/user_model.dart';
import '../../providers/borrowing_provider.dart';
import '../../utils/app_navigation.dart';
import '../../widgets/empty_state_widget.dart';
import 'my_fines_screen.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, required this.profile});
  final UserModel profile;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  Stream<List<LibraryNotificationModel>>? _notifications;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _notifications ??= context.read<BorrowingProvider>().notificationsFor(
      widget.profile.uid,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Notifications')),
    body: StreamBuilder<List<LibraryNotificationModel>>(
      key: ValueKey('notifications-${widget.profile.uid}'),
      stream: _notifications,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Notifications could not be loaded.'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final items = snapshot.data!;
        if (items.isEmpty) {
          return const EmptyStateWidget(
            title: 'You’re all caught up',
            message: 'Updates about requests, reservations and fines will appear here.',
            icon: Icons.notifications_none_rounded,
          );
        }
        final hasUnread = items.any((item) => !item.isRead);
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 9, 10, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${items.length} updates',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (hasUnread)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () => _markAllRead(context),
                        icon: const Icon(Icons.done_all_rounded, size: 18),
                        label: const Text('Mark all as read'),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 20),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final item = items[index];
                  return Card(
                    color: item.isRead
                        ? null
                        : Theme.of(context).colorScheme.primaryContainer
                              .withValues(alpha: .38),
                    margin: const EdgeInsets.only(bottom: 9),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 5,
                      ),
                      leading: CircleAvatar(
                        backgroundColor: item.isRead
                            ? Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest
                            : Theme.of(context).colorScheme.primary
                                  .withValues(alpha: .13),
                        child: Icon(
                          item.isRead
                              ? Icons.notifications_none_rounded
                              : Icons.notifications_active_outlined,
                          color: item.isRead
                              ? Theme.of(context).colorScheme.onSurfaceVariant
                              : Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      title: Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: item.isRead
                              ? FontWeight.w500
                              : FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        '${item.body}\n${item.createdAt == null ? '' : MaterialLocalizations.of(context).formatMediumDate(item.createdAt!.toLocal())}',
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                      ),
                      isThreeLine: true,
                      trailing: item.isRead
                          ? null
                          : Icon(
                              Icons.circle,
                              size: 9,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                      onTap: () => _open(context, item),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    ),
  );

  Future<void> _markAllRead(BuildContext context) async {
    try {
      await context.read<BorrowingProvider>().markAllNotificationsRead(
        widget.profile.uid,
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Notifications could not be updated.')),
        );
      }
    }
  }

  Future<void> _open(
    BuildContext context,
    LibraryNotificationModel item,
  ) async {
    if (item.studentId != widget.profile.uid) return;
    if (!item.isRead) {
      try {
        await context.read<BorrowingProvider>().markNotificationRead(
          item,
          widget.profile.uid,
        );
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Notification could not be marked read.'),
            ),
          );
        }
      }
    }
    if (!context.mounted) return;
    final eventId = item.eventId;
    if (eventId == null || eventId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This notification has no linked record.'),
        ),
      );
      return;
    }
    Widget? destination;
    if (item.type.startsWith('reservation_')) {
      destination = ReservationNotificationDetailScreen(
        profile: widget.profile,
        reservationId: eventId,
      );
    } else if (item.type.startsWith('extension_')) {
      destination = ExtensionNotificationDetailScreen(
        profile: widget.profile,
        extensionId: eventId,
      );
    } else if (item.type == 'fine_assessed' || item.type == 'fine_paid') {
      destination = FineDetailsScreen(profile: widget.profile, fineId: eventId);
    } else if (item.type == 'borrowing_rejected') {
      destination = BorrowingRequestNotificationDetailScreen(
        profile: widget.profile,
        requestId: eventId,
      );
    } else if (item.type == 'borrowing_approved' ||
        item.type.startsWith('due_') ||
        item.type == 'overdue') {
      destination = LoanNotificationDetailScreen(
        profile: widget.profile,
        loanId: eventId,
      );
    }
    if (destination == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This notification type has no details.')),
      );
      return;
    }
    await Navigator.of(context)
        .push(AppNavigation.route<void>(context, (_) => destination!));
  }
}

class LoanNotificationDetailScreen extends StatelessWidget {
  const LoanNotificationDetailScreen({
    super.key,
    required this.profile,
    required this.loanId,
  });
  final UserModel profile;
  final String loanId;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Loan details')),
    body: StreamBuilder<IssuedBookModel?>(
      stream: context.read<BorrowingProvider>().loanById(profile.uid, loanId),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('Loan is unavailable.'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final loan = snapshot.data;
        if (loan == null) {
          return const Center(child: Text('This loan is unavailable.'));
        }
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              loan.bookTitle,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Text('Status: ${loan.status}'),
            Text('Issued: ${loan.issuedAt?.toLocal() ?? '—'}'),
            Text('Due: ${loan.dueAt?.toLocal() ?? '—'}'),
            if (loan.returnedAt != null)
              Text('Returned: ${loan.returnedAt!.toLocal()}'),
          ],
        );
      },
    ),
  );
}

class BorrowingRequestNotificationDetailScreen extends StatelessWidget {
  const BorrowingRequestNotificationDetailScreen({
    super.key,
    required this.profile,
    required this.requestId,
  });
  final UserModel profile;
  final String requestId;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Borrowing request')),
    body: StreamBuilder<List<IssueRequestModel>>(
      stream: context.read<BorrowingProvider>().requestsFor(profile.uid),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('Request details are unavailable.'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final matches = snapshot.data!.where(
          (request) => request.id == requestId,
        );
        if (matches.isEmpty) {
          return const Center(child: Text('This request is unavailable.'));
        }
        final request = matches.first;
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              request.bookTitle,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Text('Status: ${request.status}'),
            if (request.rejectionReason != null)
              Text('Reason: ${request.rejectionReason}'),
          ],
        );
      },
    ),
  );
}

class ReservationNotificationDetailScreen extends StatelessWidget {
  const ReservationNotificationDetailScreen({
    super.key,
    required this.profile,
    required this.reservationId,
  });
  final UserModel profile;
  final String reservationId;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Reservation details')),
    body: StreamBuilder<ReservationModel?>(
      key: ValueKey('reservation-$reservationId-${profile.uid}'),
      stream: context.read<BorrowingProvider>().reservationById(
        profile.uid,
        reservationId,
      ),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Reservation details are unavailable.'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final reservation = snapshot.data;
        if (reservation == null) {
          return const Center(
            child: Text('This reservation is no longer available.'),
          );
        }
        return StreamBuilder<List<IssueRequestModel>>(
          stream: context.read<BorrowingProvider>().requestsFor(profile.uid),
          builder: (context, requests) {
            if (requests.hasError) {
              return const Center(
                child: Text('Reservation status is unavailable.'),
              );
            }
            if (!requests.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final linked = requests.data!.where(
              (request) => request.reservationId == reservation.id,
            );
            final request = linked.isEmpty ? null : linked.first;
            final fulfilled = request?.status == 'approved';
            final status = fulfilled ? 'fulfilled' : reservation.status;
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  reservation.bookTitle,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text('Reservation status: ${status.toUpperCase()}'),
                Text('Queue position: ${reservation.queueOrder}'),
                if (reservation.claimDeadline != null && !fulfilled)
                  Text(
                    'Claim deadline: ${_dateTime(context, reservation.claimDeadline!)}',
                  ),
                if (request != null)
                  Text(
                    'Borrowing request: ${request.id} · ${request.status.toUpperCase()}',
                  ),
                if (!fulfilled && reservation.status == 'ready') ...[
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => _claim(context, reservation),
                    icon: const Icon(Icons.bookmark_added_outlined),
                    label: const Text('Claim Reservation'),
                  ),
                ],
                if (reservation.status == 'expired')
                  const Text(
                    'The claim window has ended. This reservation cannot be claimed.',
                  ),
                if (reservation.status == 'cancelled')
                  const Text('This reservation was cancelled.'),
              ],
            );
          },
        );
      },
    ),
  );

  Future<void> _claim(
    BuildContext context,
    ReservationModel reservation,
  ) async {
    try {
      final requestId = await context
          .read<BorrowingProvider>()
          .claimReservation(reservation, profile);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Claim submitted as request $requestId.')),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_message(error))));
      }
    }
  }
}

class ExtensionNotificationDetailScreen extends StatelessWidget {
  const ExtensionNotificationDetailScreen({
    super.key,
    required this.profile,
    required this.extensionId,
  });
  final UserModel profile;
  final String extensionId;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Extension details')),
    body: StreamBuilder<ExtensionRequestModel?>(
      key: ValueKey('extension-$extensionId-${profile.uid}'),
      stream: context.read<BorrowingProvider>().extensionById(
        profile.uid,
        extensionId,
      ),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Extension details are unavailable.'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final extension = snapshot.data;
        if (extension == null) {
          return const Center(
            child: Text('This extension request is no longer available.'),
          );
        }
        return StreamBuilder<IssuedBookModel?>(
          stream: context.read<BorrowingProvider>().loanById(
            profile.uid,
            extension.loanId,
          ),
          builder: (context, loanSnapshot) {
            if (loanSnapshot.hasError) {
              return const Center(child: Text('Loan details are unavailable.'));
            }
            if (!loanSnapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final loan = loanSnapshot.data;
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  extension.bookTitle,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text('Extension request: ${extension.status.toUpperCase()}'),
                Text(
                  'Loan status: ${loan?.status.toUpperCase() ?? 'UNAVAILABLE'}',
                ),
                Text('Current due date: ${_date(context, loan?.dueAt)}'),
                if (extension.rejectionReason != null)
                  Text('Decision: ${extension.rejectionReason}'),
              ],
            );
          },
        );
      },
    ),
  );
}

String _date(BuildContext context, DateTime? date) => date == null
    ? '—'
    : MaterialLocalizations.of(context).formatMediumDate(date.toLocal());

String _dateTime(BuildContext context, DateTime date) =>
    '${_date(context, date)} ${TimeOfDay.fromDateTime(date.toLocal()).format(context)}';

String _message(Object error) =>
    error.toString().replaceFirst('Bad state: ', '');
