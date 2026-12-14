import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

import '../../services/csv_export_service.dart';
import '../../services/library_report_service.dart';
import '../../utils/library_clock.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/loading_indicator.dart';

enum _ExportKind {
  inventory,
  students,
  borrowing,
  activeOverdue,
  reservations,
  extensions,
  fines,
}

class LibraryReportsScreen extends StatefulWidget {
  const LibraryReportsScreen({
    super.key,
    this.reports,
    this.exporter,
    this.clock,
  });
  final LibraryReportRepository? reports;
  final CsvExportApi? exporter;
  final LibraryClock? clock;
  @override
  State<LibraryReportsScreen> createState() => _LibraryReportsScreenState();
}

class _LibraryReportsScreenState extends State<LibraryReportsScreen> {
  late final LibraryReportRepository _service =
      widget.reports ?? LibraryReportService();
  late final CsvExportApi _exporter = widget.exporter ?? CsvExportService();
  late Future<LibraryReportSnapshot> _future = _service.load();
  ReportPeriod _period = ReportPeriod.last30Days;
  DateTime? _customStart, _customEnd;
  bool _sharing = false;

  ReportDateRange get _range => ReportDateRange.forPeriod(
    _period,
    (widget.clock ?? systemLibraryClock)(),
    customStart: _customStart,
    customEnd: _customEnd,
  );

  Future<void> _chooseCustomRange() async {
    final now = (widget.clock ?? systemLibraryClock)();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 2),
      initialDateRange: DateTimeRange(
        start: _customStart ?? now.subtract(const Duration(days: 29)),
        end: _customEnd ?? now,
      ),
    );
    if (range != null && mounted) {
      setState(() {
        _period = ReportPeriod.custom;
        _customStart = range.start;
        _customEnd = range.end;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Reports & analytics'),
      actions: [
        IconButton(
          onPressed: () => setState(() => _future = _service.load()),
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh reports',
        ),
      ],
    ),
    body: FutureBuilder<LibraryReportSnapshot>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingIndicator(message: 'Building report snapshot…');
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return EmptyStateWidget(
            title: 'Reports unavailable',
            message: 'Could not load report records. Check your connection and administrator access.',
            icon: Icons.cloud_off_outlined,
            action: TextButton(
              onPressed: () => setState(() => _future = _service.load()),
              child: const Text('Retry'),
            ),
          );
        }
        final report = snapshot.data!;
        final range = _range;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                DropdownButton<ReportPeriod>(
                  value: _period,
                  items: const [
                    DropdownMenuItem(
                      value: ReportPeriod.today,
                      child: Text('Today'),
                    ),
                    DropdownMenuItem(
                      value: ReportPeriod.last7Days,
                      child: Text('Last 7 days'),
                    ),
                    DropdownMenuItem(
                      value: ReportPeriod.last30Days,
                      child: Text('Last 30 days'),
                    ),
                    DropdownMenuItem(
                      value: ReportPeriod.allTime,
                      child: Text('All time'),
                    ),
                    DropdownMenuItem(
                      value: ReportPeriod.custom,
                      child: Text('Custom range'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value == ReportPeriod.custom) {
                      _chooseCustomRange();
                    } else if (value != null) {
                      setState(() => _period = value);
                    }
                  },
                ),
                if (_period == ReportPeriod.custom)
                  OutlinedButton.icon(
                    onPressed: _chooseCustomRange,
                    icon: const Icon(Icons.date_range),
                    label: Text(
                      _customStart == null
                          ? 'Choose dates'
                          : '${DateFormat.yMMMd().format(_customStart!)} – ${DateFormat.yMMMd().format(_customEnd!)}',
                    ),
                  ),
                PopupMenuButton<_ExportKind>(
                  enabled: !_sharing,
                  tooltip: 'Export CSV',
                  icon: _sharing
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.ios_share),
                  onSelected: (kind) => _export(report, kind, range),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: _ExportKind.inventory,
                      child: Text('Export inventory'),
                    ),
                    PopupMenuItem(
                      value: _ExportKind.students,
                      child: Text('Export students'),
                    ),
                    PopupMenuItem(
                      value: _ExportKind.borrowing,
                      child: Text('Export borrowing history'),
                    ),
                    PopupMenuItem(
                      value: _ExportKind.activeOverdue,
                      child: Text('Export active and overdue loans'),
                    ),
                    PopupMenuItem(
                      value: _ExportKind.reservations,
                      child: Text('Export reservations'),
                    ),
                    PopupMenuItem(
                      value: _ExportKind.extensions,
                      child: Text('Export extension requests'),
                    ),
                    PopupMenuItem(
                      value: _ExportKind.fines,
                      child: Text('Export fine records'),
                    ),
                  ],
                ),
              ],
            ),
            Text(
              'On-demand snapshot · generated ${DateFormat.yMMMd().add_jm().format(report.generatedAt)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (!report.complete)
              const Card(
                child: ListTile(
                  leading: Icon(Icons.info_outline),
                  title: Text(
                    'Some report collections reached the 2,000-record scan cap.',
                  ),
                  subtitle: Text(
                    'Counts and exports are labeled as sampled; refresh is on demand.',
                  ),
                ),
              ),
            _inventory(report),
            _circulation(report, range),
            _students(report, range),
            _reservations(report, range),
            _financial(report, range),
          ],
        );
      },
    ),
  );

  Widget _inventory(LibraryReportSnapshot r) {
    final activeBooks = r.books.rows
        .where((b) => b['isActive'] == true)
        .toList();
    final totalCopies = _sum(activeBooks, 'totalCopies');
    final available = _sum(activeBooks, 'availableCopies');
    final held = _sum(r.queues.rows, 'heldCount');
    final issued = r.loans.rows.where((l) => l['status'] == 'active').length;
    final categories = _group(activeBooks, 'category');
    return _section('Inventory · current state', [
      _metrics([
        ('Active titles', '${activeBooks.length}'),
        ('Physical copies', '$totalCopies'),
        ('Available in catalog', '$available'),
        ('Reserved holds', '$held'),
        ('Issued copies', '$issued'),
        (
          'Archived titles',
          '${r.books.rows.where((b) => b['isActive'] != true).length}',
        ),
      ]),
      Text(
        'Available copies include reservation holds; free to request now: ${(available - held).clamp(0, available)}. Books with zero available copies: ${activeBooks.where((b) => _int(b['availableCopies']) == 0).length}.',
      ),
      _bars('Titles by category', categories),
      _scope(r.books, 'book records'),
      _scope(r.queues, 'reservation queue records'),
      _scope(r.loans, 'active loan records'),
    ]);
  }

  Widget _circulation(LibraryReportSnapshot r, ReportDateRange range) {
    final issuedInPeriod = r.loans.rows
        .where((l) => range.contains(l['issuedAt']))
        .length;
    final returnedInPeriod = r.loans.rows
        .where(
          (l) => l['status'] == 'returned' && range.contains(l['returnedAt']),
        )
        .length;
    final active = r.loans.rows.where((l) => l['status'] == 'active').toList();
    final overdue = active
        .where((l) => _date(l['dueAt'])?.isBefore(r.generatedAt) ?? false)
        .length;
    final approved = r.requests.rows
        .where(
          (q) => q['status'] == 'approved' && range.contains(q['processedAt']),
        )
        .length;
    final rejected = r.requests.rows
        .where(
          (q) => q['status'] == 'rejected' && range.contains(q['processedAt']),
        )
        .length;
    final top = <String, int>{};
    for (final loan in r.loans.rows.where(
      (l) => range.contains(l['issuedAt']),
    )) {
      final key = loan['bookTitle'] as String? ?? 'Unknown title';
      top[key] = (top[key] ?? 0) + 1;
    }
    return _section('Circulation · selected period', [
      _metrics([
        ('Issued', '$issuedInPeriod'),
        ('Returned', '$returnedInPeriod'),
        ('Active now', '${active.length}'),
        ('Overdue now', '$overdue'),
        ('Approved requests', '$approved'),
        ('Rejected requests', '$rejected'),
      ]),
      _bars('Most borrowed titles', top),
      _scope(r.loans, 'loan records'),
      _scope(r.requests, 'request records'),
    ]);
  }

  Widget _students(LibraryReportSnapshot r, ReportDateRange range) {
    final students = r.students.rows;
    final loansByStudent = <String, List<Map<String, dynamic>>>{};
    for (final loan in r.loans.rows.where((l) => l['status'] == 'active')) {
      (loansByStudent[loan['studentId'] as String? ?? ''] ??= []).add(loan);
    }
    final withLoans = loansByStudent.length;
    final withOverdue = loansByStudent.values
        .where(
          (loans) => loans.any(
            (l) => _date(l['dueAt'])?.isBefore(r.generatedAt) ?? false,
          ),
        )
        .length;
    return _section('Students · current state', [
      _metrics([
        ('Registered', '${students.length}'),
        ('Active', '${students.where((s) => s['isActive'] == true).length}'),
        ('Inactive', '${students.where((s) => s['isActive'] != true).length}'),
        ('With active loans', '$withLoans'),
        ('With overdue loans', '$withOverdue'),
      ]),
      _bars('Students by department', _group(students, 'department')),
      _scope(r.students, 'student profiles'),
      _scope(r.loans, 'active loan records'),
    ]);
  }

  Widget _reservations(LibraryReportSnapshot r, ReportDateRange range) {
    final current = r.reservations.rows;
    final extensionsInPeriod = r.extensions.rows
        .where((e) => range.contains(e['processedAt']))
        .toList();
    return _section('Reservations & extensions', [
      _metrics([
        (
          'Reservation activity',
          '${current.where((x) => range.contains(x['reservedAt'])).length}',
        ),
        ('Waiting', '${current.where((x) => x['status'] == 'waiting').length}'),
        ('Ready', '${current.where((x) => x['status'] == 'ready').length}'),
        (
          'Fulfilled',
          '${current.where((x) => x['status'] == 'fulfilled').length}',
        ),
        (
          'Cancelled',
          '${current.where((x) => x['status'] == 'cancelled').length}',
        ),
        ('Extension outcomes in period', '${extensionsInPeriod.length}'),
      ]),
      _metrics([
        (
          'Extensions approved',
          '${extensionsInPeriod.where((x) => x['status'] == 'approved').length}',
        ),
        (
          'Rejected',
          '${extensionsInPeriod.where((x) => x['status'] == 'rejected').length}',
        ),
      ]),
      _scope(r.reservations, 'reservation records'),
      _scope(r.extensions, 'extension records'),
    ]);
  }

  Widget _financial(LibraryReportSnapshot r, ReportDateRange range) {
    final fines = r.fines.rows;
    final unpaid = fines.where((f) => f['status'] == 'unpaid').toList();
    final paid = fines.where((f) => f['status'] == 'paid').toList();
    final paidInPeriod = paid
        .where((f) => range.contains(f['paidAt']))
        .toList();
    final assessed = <String>{
      for (final fine in fines)
        fine['loanId'] as String? ?? fine['_documentId'] as String,
    };
    final pending = r.loans.rows
        .where(
          (l) =>
              l['status'] == 'returned' &&
              l['finePolicyEvaluatedAt'] != null &&
              !assessed.contains(l['_documentId']),
        )
        .length;
    final byStatus = {'Outstanding': unpaid.length, 'Paid': paid.length};
    final unpaidAmounts = _amountsByCurrency(unpaid);
    final paidAmounts = _amountsByCurrency(paid);
    final periodPaidAmounts = _amountsByCurrency(paidInPeriod);
    return _section('Financial · finalized records', [
      _metrics([
        ('Outstanding', unpaidAmounts),
        ('Paid', paidAmounts),
        ('Payments in period', '${paidInPeriod.length} · $periodPaidAmounts'),
        ('Pending assessment sync', '$pending'),
      ]),
      _bars('Fine records by payment status', byStatus),
      const Text(
        'Active-loan estimates are not payable and are excluded. Fine balances reflect only the scanned records shown by the scope label.',
      ),
      _scope(r.fines, 'fine records'),
      _scope(r.loans, 'returned loan records used for pending assessments'),
    ]);
  }

  Widget _section(String title, List<Widget> children) => Card(
    margin: const EdgeInsets.symmetric(vertical: 8),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          ...children.map(
            (w) => Padding(padding: const EdgeInsets.only(bottom: 8), child: w),
          ),
        ],
      ),
    ),
  );
  Widget _metrics(List<(String, String)> values) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth < 360
          ? 2
          : constraints.maxWidth < 680
          ? 2
          : 3;
      final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: values
            .map(
              (value) => SizedBox(
                width: width,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.all(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        value.$2,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        value.$1,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            )
            .toList(),
      );
    },
  );
  Widget _bars(String title, Map<String, int> values) {
    if (values.isEmpty) return Text('$title · no records');
    final sorted = values.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final max = sorted.first.value;
    return LayoutBuilder(
      builder: (context, constraints) {
        final labelWidth = (constraints.maxWidth * .42).clamp(72.0, 130.0);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 6),
            ...sorted
                .take(8)
                .map(
                  (entry) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        SizedBox(
                          width: labelWidth,
                          child: Text(
                            entry.key,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Expanded(
                          child: LinearProgressIndicator(
                            value: max == 0 ? 0 : entry.value / max,
                            minHeight: 8,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text('${entry.value}'),
                      ],
                    ),
                  ),
                ),
          ],
        );
      },
    );
  }

  Widget _scope(ReportCollection collection, String label) => Text(
    collection.complete
        ? 'Scope: all $label scanned (${collection.rows.length}).'
        : 'Scope: first ${collection.rows.length} $label; more exist beyond the ${collection.cap}-record report cap.',
    style: Theme.of(context).textTheme.bodySmall,
  );

  Map<String, int> _group(List<Map<String, dynamic>> rows, String field) {
    final result = <String, int>{};
    for (final row in rows) {
      final key = row[field] as String? ?? 'Unspecified';
      result[key] = (result[key] ?? 0) + 1;
    }
    return result;
  }

  int _sum(List<Map<String, dynamic>> rows, String field) =>
      rows.fold(0, (total, row) => total + _int(row[field]));
  int _int(Object? value) => value is num ? value.toInt() : 0;
  String _amountsByCurrency(List<Map<String, dynamic>> rows) {
    final amounts = <String, int>{};
    for (final row in rows) {
      final currency = row['currency'] as String? ?? 'PKR';
      amounts[currency] = (amounts[currency] ?? 0) + _int(row['amount']);
    }
    return amounts.isEmpty
        ? '0'
        : amounts.entries
              .map((entry) => '${entry.value} ${entry.key}')
              .join(', ');
  }

  DateTime? _date(Object? value) => switch (value) {
    DateTime date => date,
    Timestamp timestamp => timestamp.toDate(),
    _ => null,
  };

  Future<void> _export(
    LibraryReportSnapshot report,
    _ExportKind kind,
    ReportDateRange range,
  ) async {
    final collection = switch (kind) {
      _ExportKind.inventory => report.books,
      _ExportKind.students => report.students,
      _ExportKind.borrowing || _ExportKind.activeOverdue => report.loans,
      _ExportKind.reservations => report.reservations,
      _ExportKind.extensions => report.extensions,
      _ExportKind.fines => report.fines,
    };
    final rows = collection.rows;
    final selected = switch (kind) {
      _ExportKind.inventory => rows,
      _ExportKind.students => rows,
      _ExportKind.borrowing => rows.where((r) => range.contains(r['issuedAt'])),
      _ExportKind.activeOverdue => rows.where((r) => r['status'] == 'active'),
      _ExportKind.reservations => rows.where(
        (r) => range.contains(r['reservedAt']),
      ),
      _ExportKind.extensions => rows.where(
        (r) => range.contains(r['requestedAt']),
      ),
      _ExportKind.fines => rows.where((r) => range.contains(r['assessedAt'])),
    };
    final (headers, mapper, name) = switch (kind) {
      _ExportKind.inventory => (
        [
          'Book ID',
          'Title',
          'Author',
          'Category',
          'Total copies',
          'Available copies',
          'Active',
        ],
        (Map<String, dynamic> r) => [
          r['_documentId'],
          r['title'],
          r['author'],
          r['category'],
          r['totalCopies'],
          r['availableCopies'],
          r['isActive'],
        ],
        'inventory',
      ),
      _ExportKind.students => (
        [
          'Student ID',
          'Name',
          'Email',
          'Registration number',
          'Department',
          'Active',
          'Registered',
        ],
        (Map<String, dynamic> r) => [
          r['_documentId'],
          r['name'],
          r['email'],
          r['registrationNumber'],
          r['department'],
          r['isActive'],
          _date(r['createdAt'])?.toIso8601String(),
        ],
        'students',
      ),
      _ExportKind.borrowing || _ExportKind.activeOverdue => (
        [
          'Loan ID',
          'Student ID',
          'Student name',
          'Book ID',
          'Book title',
          'Status',
          'Issued at',
          'Due at',
          'Returned at',
        ],
        (Map<String, dynamic> r) => [
          r['_documentId'],
          r['studentId'],
          r['studentName'],
          r['bookId'],
          r['bookTitle'],
          r['status'],
          _date(r['issuedAt'])?.toIso8601String(),
          _date(r['dueAt'])?.toIso8601String(),
          _date(r['returnedAt'])?.toIso8601String(),
        ],
        kind == _ExportKind.borrowing
            ? 'borrowing_history'
            : 'active_overdue_loans',
      ),
      _ExportKind.reservations => (
        [
          'Reservation ID',
          'Student ID',
          'Student name',
          'Book ID',
          'Book title',
          'Status',
          'Queue order',
          'Reserved at',
        ],
        (Map<String, dynamic> r) => [
          r['_documentId'],
          r['studentId'],
          r['studentName'],
          r['bookId'],
          r['bookTitle'],
          r['status'],
          r['queueOrder'],
          _date(r['reservedAt'])?.toIso8601String(),
        ],
        'reservations',
      ),
      _ExportKind.extensions => (
        [
          'Request ID',
          'Loan ID',
          'Student ID',
          'Book ID',
          'Book title',
          'Status',
          'Requested at',
          'Processed at',
        ],
        (Map<String, dynamic> r) => [
          r['_documentId'],
          r['loanId'],
          r['studentId'],
          r['bookId'],
          r['bookTitle'],
          r['status'],
          _date(r['requestedAt'])?.toIso8601String(),
          _date(r['processedAt'])?.toIso8601String(),
        ],
        'extensions',
      ),
      _ExportKind.fines => (
        [
          'Fine ID',
          'Loan ID',
          'Student ID',
          'Student name',
          'Book ID',
          'Book title',
          'Overdue days',
          'Daily rate',
          'Amount',
          'Currency',
          'Status',
          'Assessed at',
          'Paid at',
        ],
        (Map<String, dynamic> r) => [
          r['_documentId'],
          r['loanId'],
          r['studentId'],
          r['studentName'],
          r['bookId'],
          r['bookTitle'],
          r['chargeableOverdueDays'],
          r['dailyFineRate'],
          r['amount'],
          r['currency'],
          r['status'],
          _date(r['assessedAt'])?.toIso8601String(),
          _date(r['paidAt'])?.toIso8601String(),
        ],
        'fines',
      ),
    };
    final currentState =
        kind == _ExportKind.inventory ||
        kind == _ExportKind.students ||
        kind == _ExportKind.activeOverdue;
    final dates = _period == ReportPeriod.custom && _customStart != null
        ? '${DateFormat.yMd().format(_customStart!)} through ${DateFormat.yMd().format(_customEnd!)}'
        : _period.name;
    final scope = collection.complete
        ? 'complete collection scan; ${selected.length} exported rows'
        : 'scanned first ${collection.rows.length} of at least ${collection.cap + 1}; ${selected.length} exported rows';
    final filterLabel = '${currentState ? 'Current state' : dates} · $scope';
    final csv = recordsToCsv(
      headers,
      selected.map(mapper),
      generatedAt: report.generatedAt,
      filterLabel: filterLabel,
    );
    setState(() => _sharing = true);
    try {
      await _exporter.shareCsv(
        filename:
            'smart_library_report_${name}_${DateFormat('yyyyMMdd_HHmm').format(report.generatedAt)}.csv',
        contents: csv,
      );
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('CSV ready to share.')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not share CSV: $error')));
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }
}
