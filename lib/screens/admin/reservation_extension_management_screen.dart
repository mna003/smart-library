import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../utils/app_navigation.dart';

import '../../models/library_models.dart';
import '../../providers/borrowing_provider.dart';

class ReservationExtensionManagementScreen extends StatefulWidget {
  const ReservationExtensionManagementScreen({
    super.key,
    required this.adminId,
  });
  final String adminId;
  @override
  State<ReservationExtensionManagementScreen> createState() =>
      _ReservationExtensionManagementScreenState();
}

class _ReservationExtensionManagementScreenState
    extends State<ReservationExtensionManagementScreen> {
  int tab = 0;
  String status = 'all';
  String search = '';
  final Map<String, Stream<List<ReservationModel>>> _reservationStreams = {};
  final Map<String, Stream<List<ExtensionRequestModel>>> _extensionStreams = {};

  Stream<List<ReservationModel>> _reservationsForFilter() =>
      _reservationStreams.putIfAbsent(
        status,
        () => context.read<BorrowingProvider>().allReservations(
          status: status == 'all' ? null : status,
        ),
      );

  Stream<List<ExtensionRequestModel>> _extensionsForFilter() =>
      _extensionStreams.putIfAbsent(
        status,
        () => context.read<BorrowingProvider>().allExtensions(
          status:
              status == 'all' ||
                  ![
                    'pending',
                    'approved',
                    'rejected',
                    'cancelled',
                  ].contains(status)
              ? null
              : status,
        ),
      );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Reservations & extensions')),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Reservations')),
              ButtonSegment(value: 1, label: Text('Extensions')),
            ],
            selected: {tab},
            onSelectionChanged: (v) => setState(() => tab = v.first),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Search student or book',
                  ),
                  onChanged: (v) => setState(() => search = v),
                ),
              ),
              const SizedBox(width: 10),
              DropdownButton<String>(
                value: status,
                items:
                    [
                          'all',
                          'waiting',
                          'ready',
                          'claimed',
                          'cancelled',
                          'expired',
                          'pending',
                          'approved',
                          'rejected',
                        ]
                        .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                        .toList(),
                onChanged: (v) => setState(() => status = v ?? 'all'),
              ),
            ],
          ),
        ),
        Expanded(child: tab == 0 ? _reservations() : _extensions()),
      ],
    ),
  );

  Widget _reservations() => StreamBuilder<List<ReservationModel>>(
    stream: _reservationsForFilter(),
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Center(child: Text('Reservations could not be loaded.'));
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final items = snapshot.data!
          .where(
            (r) =>
                _matches('${r.studentName} ${r.studentEmail} ${r.bookTitle}'),
          )
          .toList();
      final waiting = snapshot.data!.where((r) => r.status == 'waiting').length;
      final ready = snapshot.data!.where((r) => r.status == 'ready').length;
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Wrap(
              children: [
                Text('Waiting $waiting · Ready $ready'),
                OutlinedButton.icon(
                  onPressed: _processExpired,
                  icon: const Icon(Icons.timer_off_outlined),
                  label: const Text('Process expired'),
                ),
              ],
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? const Center(
                    child: Text('No reservations match this filter.'),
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
                            '#${r.queueOrder} · ${r.status.toUpperCase()} · ${r.studentName} (${r.studentEmail})${r.claimDeadline == null ? '' : '\nClaim deadline: ${r.claimDeadline!.toLocal()}'}',
                          ),
                          isThreeLine: true,
                          trailing:
                              ['waiting', 'ready', 'claimed'].contains(r.status)
                              ? IconButton(
                                  tooltip: 'Cancel reservation',
                                  onPressed: () => _cancelReservation(r),
                                  icon: const Icon(Icons.cancel_outlined),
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

  Widget _extensions() => StreamBuilder<List<ExtensionRequestModel>>(
    stream: _extensionsForFilter(),
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Center(
          child: Text('Extension requests could not be loaded.'),
        );
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final items = snapshot.data!
          .where((r) => _matches('${r.studentName} ${r.bookTitle}'))
          .toList();
      return items.isEmpty
          ? const Center(
              child: Text('No extension requests match this filter.'),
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
                      '${r.studentName} · ${r.status.toUpperCase()}\nDue ${r.currentDueAt?.toLocal()}${r.reason == null ? '' : '\nReason: ${r.reason}'}',
                    ),
                    isThreeLine: true,
                    trailing: r.status == 'pending'
                        ? Wrap(
                            children: [
                              IconButton(
                                tooltip: 'Approve extension',
                                onPressed: () => _decideExtension(r, true),
                                icon: const Icon(Icons.check_circle_outline),
                              ),
                              IconButton(
                                tooltip: 'Reject extension',
                                onPressed: () => _decideExtension(r, false),
                                icon: const Icon(Icons.cancel_outlined),
                              ),
                            ],
                          )
                        : null,
                  ),
                );
              },
            );
    },
  );

  bool _matches(String value) =>
      search.trim().isEmpty ||
      value.toLowerCase().contains(search.trim().toLowerCase());

  Future<void> _processExpired() async {
    try {
      await context.read<BorrowingProvider>().processExpiredReservations(
        widget.adminId,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Expired reservations processed.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _cancelReservation(ReservationModel reservation) async {
    final ok = await AppNavigation.dialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Cancel reservation?'),
        content: Text(
          'Cancel ${reservation.studentName}’s reservation for “${reservation.bookTitle}”? Queue order will remain intact for other students.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Cancel reservation'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<BorrowingProvider>().adminCancelReservation(
        reservation,
        widget.adminId,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _decideExtension(
    ExtensionRequestModel request,
    bool approve,
  ) async {
    final controller = TextEditingController();
    final answer = await AppNavigation.dialog<String?>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(approve ? 'Approve extension?' : 'Reject extension?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${request.studentName} · ${request.bookTitle}'),
            if (!approve)
              TextField(
                controller: controller,
                maxLength: 500,
                decoration: const InputDecoration(
                  labelText: 'Reason (optional)',
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, controller.text),
            child: Text(approve ? 'Approve' : 'Reject'),
          ),
        ],
      ),
    );
    if (answer == null || !mounted) return;
    try {
      await context.read<BorrowingProvider>().decideExtension(
        request,
        adminId: widget.adminId,
        approve: approve,
        reason: approve ? null : answer,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }
}
