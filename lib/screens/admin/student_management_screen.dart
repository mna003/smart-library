import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/user_model.dart';
import '../../services/student_management_service.dart';
import '../../utils/app_navigation.dart';
import 'borrowing_management_screen.dart';
import 'reservation_extension_management_screen.dart';
import 'fine_management_screen.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/loading_indicator.dart';

class StudentManagementScreen extends StatefulWidget {
  const StudentManagementScreen({
    super.key,
    required this.adminId,
    this.service,
  });
  final String adminId;
  final StudentManagementApi? service;

  @override
  State<StudentManagementScreen> createState() =>
      _StudentManagementScreenState();
}

class _StudentManagementScreenState extends State<StudentManagementScreen> {
  late final StudentManagementApi _service =
      widget.service ?? StudentManagementService();
  final _search = TextEditingController();
  List<UserModel> _students = [];
  List<String> _departments = [];
  dynamic _cursor;
  bool _hasMore = false, _loading = true, _loadingMore = false;
  String? _error, _department;
  // Include historical profiles that predate the isActive field. Their
  // UserModel status remains fail-closed (inactive) until explicitly updated.
  bool? _active;
  String _sort = 'name';
  bool _descending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await _service.firstPage(
        department: _department,
        active: _active,
      );
      if (!mounted) return;
      setState(() {
        _students = page.students;
        _cursor = page.cursor;
        _hasMore = page.hasMore;
      });
      // A department-options failure must not hide otherwise usable student
      // records. Keep prior options until a successful refresh.
      try {
        final departments = await _service.departments();
        if (mounted) setState(() => _departments = departments);
      } catch (_) {
        // The production service emits a sanitized diagnostic. Listing itself
        // remains available and users can still search loaded records.
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = studentManagementErrorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _cursor == null) return;
    setState(() => _loadingMore = true);
    try {
      final page = await _service.nextPage(
        cursor: _cursor,
        department: _department,
        active: _active,
      );
      if (mounted) {
        setState(() {
          _students.addAll(page.students);
          _cursor = page.cursor;
          _hasMore = page.hasMore;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = studentManagementErrorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  List<UserModel> get _visible {
    final term = _search.text.trim().toLowerCase();
    final filtered = _students
        .where(
          (s) =>
              term.isEmpty ||
              [
                s.name,
                s.email,
                s.registrationNumber,
                s.department,
              ].any((value) => value.toLowerCase().contains(term)),
        )
        .toList();
    filtered.sort((a, b) {
      final comparison = switch (_sort) {
        'email' => a.email.toLowerCase().compareTo(b.email.toLowerCase()),
        'registrationNumber' => a.registrationNumber.toLowerCase().compareTo(
          b.registrationNumber.toLowerCase(),
        ),
        'createdAt' =>
          (a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0)).compareTo(
            b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0),
          ),
        _ => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      };
      return _descending ? -comparison : comparison;
    });
    return filtered;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Students'),
      actions: [
        IconButton(
          onPressed: _load,
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh',
        ),
      ],
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Search loaded students',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(
            spacing: 8,
            children: [
              SizedBox(
                width: 132,
                child: DropdownButton<bool?>(
                  isExpanded: true,
                  value: _active,
                  hint: const Text(
                    'All statuses',
                    overflow: TextOverflow.ellipsis,
                  ),
                  items: const [
                    DropdownMenuItem(value: null, child: Text('All statuses')),
                    DropdownMenuItem(value: true, child: Text('Active')),
                    DropdownMenuItem(value: false, child: Text('Inactive')),
                  ],
                  onChanged: (v) {
                    setState(() => _active = v);
                    _load();
                  },
                ),
              ),
              SizedBox(
                width: 172,
                child: DropdownButton<String?>(
                  isExpanded: true,
                  value: _department,
                  hint: const Text(
                    'All departments',
                    overflow: TextOverflow.ellipsis,
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('All departments'),
                    ),
                    ..._departments.map(
                      (d) => DropdownMenuItem(
                        value: d,
                        child: Text(d, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    setState(() => _department = v);
                    _load();
                  },
                ),
              ),
              SizedBox(
                width: 146,
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: _sort,
                  items: const [
                    DropdownMenuItem(value: 'name', child: Text('Name')),
                    DropdownMenuItem(value: 'email', child: Text('Email')),
                    DropdownMenuItem(
                      value: 'registrationNumber',
                      child: Text('Registration'),
                    ),
                    DropdownMenuItem(
                      value: 'createdAt',
                      child: Text('Registered date'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _sort = v);
                      _load();
                    }
                  },
                ),
              ),
              IconButton(
                onPressed: () {
                  setState(() => _descending = !_descending);
                  _load();
                },
                icon: Icon(_descending ? Icons.south : Icons.north),
                tooltip: 'Change sort direction',
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const LoadingIndicator(message: 'Loading students…')
              : _error != null
              ? EmptyStateWidget(
                  title: 'Students unavailable',
                  message: _error!,
                  icon: Icons.cloud_off_outlined,
                  action: TextButton(
                    onPressed: _load,
                    child: const Text('Retry'),
                  ),
                )
              : _visible.isEmpty
              ? const EmptyStateWidget(
                  title: 'No students found',
                  message: 'Try changing the filters or search term.',
                  icon: Icons.groups_outlined,
                )
              : ListView.builder(
                  itemCount: _visible.length + (_hasMore ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == _visible.length) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: OutlinedButton(
                            onPressed: _loadingMore ? null : _loadMore,
                            child: Text(
                              _loadingMore ? 'Loading…' : 'Load more students',
                            ),
                          ),
                        ),
                      );
                    }
                    final student = _visible[index];
                    return Card(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 4,
                      ),
                      child: ListTile(
                        leading: CircleAvatar(
                          child: Text(
                            student.name.isEmpty
                                ? '?'
                                : student.name[0].toUpperCase(),
                          ),
                        ),
                        title: Text(student.name),
                        subtitle: Text(
                          '${student.email}\n${student.registrationNumber} · ${student.department}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        isThreeLine: true,
                        trailing: Chip(
                          label: Text(student.isActive ? 'Active' : 'Inactive'),
                          visualDensity: VisualDensity.compact,
                        ),
                        onTap: () async {
                          await Navigator.push<void>(
                            context,
                            AppNavigation.route<void>(
                              context,
                              (_) => StudentDetailsScreen(
                                student: student,
                                adminId: widget.adminId,
                                service: _service,
                              ),
                            ),
                          );
                          await _load();
                        },
                      ),
                    );
                  },
                ),
        ),
        if (!_loading && _error == null)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              'Showing ${_visible.length} of ${_students.length} loaded student records · search and sort apply to loaded records${_hasMore ? ' · more available' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    ),
  );

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }
}

class StudentDetailsScreen extends StatefulWidget {
  const StudentDetailsScreen({
    super.key,
    required this.student,
    required this.adminId,
    required this.service,
  });
  final UserModel student;
  final String adminId;
  final StudentManagementApi service;

  @override
  State<StudentDetailsScreen> createState() => _StudentDetailsScreenState();
}

class _StudentDetailsScreenState extends State<StudentDetailsScreen> {
  late bool _active = widget.student.isActive;
  bool _busy = false;
  late Future<StudentDetailsBundle> _details = widget.service.details(
    widget.student.uid,
  );

  Future<void> _changeStatus() async {
    var reason = '';
    final next = !_active;
    final confirmed = await AppNavigation.dialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          '${next ? 'Activate' : 'Deactivate'} ${widget.student.name}?',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              next
                  ? 'This student will be able to use borrowing, reservation and extension features.'
                  : 'New requests will be blocked. Pending requests will be rejected and active reservations released; existing loans and fines remain available to staff.',
            ),
            const SizedBox(height: 12),
            TextField(
              maxLength: 300,
              onChanged: (value) => reason = value,
              decoration: const InputDecoration(labelText: 'Reason (optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(next ? 'Activate account' : 'Deactivate account'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.service.setStudentActive(
        studentId: widget.student.uid,
        active: next,
        adminId: widget.adminId,
        reason: reason,
      );
      if (mounted) setState(() => _active = next);
    } catch (error) {
      if (error is StudentStatusCleanupException && mounted) {
        setState(() => _active = next);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Status saved, but some pending activity may need manual resolution: $error',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resolveInactiveActivity() async {
    setState(() => _busy = true);
    try {
      await widget.service.resolveInactiveActivity(
        widget.student.uid,
        widget.adminId,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Pending requests and reservations resolved.'),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Pending activity still needs resolution: $error'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Student details'),
      actions: [
        IconButton(
          onPressed: () => setState(
            () => _details = widget.service.details(widget.student.uid),
          ),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder<StudentDetailsBundle>(
      future: _details,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingIndicator(message: 'Loading student history…');
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return EmptyStateWidget(
            title: 'Details unavailable',
            message: 'Could not load this student’s library history.',
            icon: Icons.cloud_off_outlined,
            action: TextButton(
              onPressed: () => setState(
                () => _details = widget.service.details(widget.student.uid),
              ),
              child: const Text('Retry'),
            ),
          );
        }
        final data = snapshot.data!;
        final activeLoans = data.loans
            .where((loan) => loan.status == 'active')
            .toList();
        final overdue = activeLoans.where((loan) => loan.isOverdue).length;
        final pendingRequests = data.requests
            .where((request) => request.status == 'pending')
            .length;
        final unpaid = <String, int>{};
        for (final fine in data.fines.where(
          (fine) => fine.status == 'unpaid',
        )) {
          unpaid[fine.currency] = (unpaid[fine.currency] ?? 0) + fine.amount;
        }
        final unpaidSummary = unpaid.entries
            .map((entry) => '${entry.value} ${entry.key}')
            .join(', ');
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.student.name,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    Text(widget.student.email),
                    Text(
                      '${widget.student.registrationNumber} · ${widget.student.department}',
                    ),
                    Text(
                      'Registered ${widget.student.createdAt == null ? 'date unavailable' : DateFormat.yMMMMd().format(widget.student.createdAt!)}',
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Chip(
                          label: Text(
                            _active ? 'Active account' : 'Inactive account',
                          ),
                        ),
                        FilledButton.tonal(
                          onPressed: _busy ? null : _changeStatus,
                          child: Text(
                            _busy
                                ? 'Saving…'
                                : _active
                                ? 'Deactivate'
                                : 'Activate',
                          ),
                        ),
                      ],
                    ),
                    if (widget.student.statusReason != null)
                      Text(
                        'Last status reason: ${widget.student.statusReason}',
                      ),
                    if (!_active)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _busy ? null : _resolveInactiveActivity,
                          icon: const Icon(Icons.sync),
                          label: const Text('Resolve pending activity'),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            _summary(
              'Current activity',
              'Active loans: ${activeLoans.length} · overdue: $overdue\nPending borrowing requests: $pendingRequests\nOutstanding finalized fines: ${unpaidSummary.isEmpty ? '0' : unpaidSummary}',
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    AppNavigation.route<void>(
                      context,
                      (_) => BorrowingManagementScreen(adminId: widget.adminId),
                    ),
                  ),
                  icon: const Icon(Icons.assignment_outlined),
                  label: const Text('Manage requests and loans'),
                ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    AppNavigation.route<void>(
                      context,
                      (_) => ReservationExtensionManagementScreen(
                        adminId: widget.adminId,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.bookmark_outline),
                  label: const Text('Reservations & extensions'),
                ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    AppNavigation.route<void>(
                      context,
                      (_) => FineManagementScreen(adminId: widget.adminId),
                    ),
                  ),
                  icon: const Icon(Icons.payments_outlined),
                  label: const Text('Manage fines'),
                ),
              ],
            ),
            _history(
              'Borrowing history · ${data.loans.length}',
              data.loans
                  .map(
                    (loan) =>
                        '${loan.bookTitle} · ${loan.status} · due ${loan.dueAt == null ? '—' : DateFormat.yMMMd().format(loan.dueAt!)}',
                  )
                  .toList(),
            ),
            _history(
              'Requests · ${data.requests.length}',
              data.requests
                  .map((request) => '${request.bookTitle} · ${request.status}')
                  .toList(),
            ),
            _history(
              'Reservations · ${data.reservations.length}',
              data.reservations
                  .map(
                    (reservation) =>
                        '${reservation.bookTitle} · ${reservation.status}',
                  )
                  .toList(),
            ),
            _history(
              'Extension requests · ${data.extensions.length}',
              data.extensions
                  .map(
                    (extension) =>
                        '${extension.bookTitle} · ${extension.status}',
                  )
                  .toList(),
            ),
            _history(
              'Fine history · ${data.fines.length}',
              data.fines
                  .map(
                    (fine) =>
                        '${fine.bookTitle} · ${fine.amount} ${fine.currency} · ${fine.status}',
                  )
                  .toList(),
            ),
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text(
                'History panels show up to the latest 100 records per activity type.',
              ),
            ),
          ],
        );
      },
    ),
  );

  Widget _summary(String title, String body) => Card(
    child: ListTile(title: Text(title), subtitle: Text(body)),
  );
  Widget _history(String title, List<String> entries) => Card(
    child: ExpansionTile(
      title: Text(title),
      children: entries.isEmpty
          ? const [ListTile(title: Text('No records'))]
          : entries
                .map((entry) => ListTile(dense: true, title: Text(entry)))
                .toList(),
    ),
  );
}
