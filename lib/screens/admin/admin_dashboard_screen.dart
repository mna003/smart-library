import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';

import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/book_provider.dart';
import '../../utils/app_theme.dart';
import '../../utils/app_navigation.dart';
import '../../widgets/dashboard_stat_card.dart';
import '../../widgets/book_widgets.dart';
import 'book_lookup_screen.dart';
import 'borrowing_management_screen.dart';
import 'library_settings_screen.dart';
import 'reservation_extension_management_screen.dart';
import 'fine_management_screen.dart';
import '../../providers/borrowing_provider.dart';
import 'book_management_screen.dart';
import '../student/theme_preference_screen.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/loading_indicator.dart';
import '../../widgets/liquid_navigation_bar.dart';
import 'student_management_screen.dart';
import 'library_reports_screen.dart';
import '../../services/library_report_service.dart';

import 'package:intl/intl.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({
    super.key,
    required this.profile,
    this.reportRepository,
  });

  final UserModel profile;
  final LibraryReportRepository? reportRepository;

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  int _selectedIndex = 0;

  static const _tabs = ['Dashboard', 'Books', 'Requests', 'More'];
  BookProvider? _bookProvider;
  Object? _watchHandle;
  bool _watching = false;
  bool _fineSyncStarted = false;
  late Future<LibraryReportSnapshot> _overviewFuture = _loadOverview();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bookProvider = context.read<BookProvider>();
    if (!_watching) {
      _watching = true;
      _watchHandle = _bookProvider!.watchBooks(administrator: true);
    }
    if (!_fineSyncStarted) {
      _fineSyncStarted = true;
      final borrowingProvider = Provider.of<BorrowingProvider?>(
        context,
        listen: false,
      );
      if (borrowingProvider != null) {
        unawaited(
          borrowingProvider.syncPendingFineRecords().catchError((Object _) {}),
        );
      }
    }
  }

  @override
  void dispose() {
    _bookProvider?.stopWatching(_watchHandle);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: _selectedIndex == 0
            ? const AppHeader(eyebrow: 'LIBRARIAN WORKSPACE')
            : Text(_tabs[_selectedIndex]),
      ),
      body: PersistentTabStack(
        index: _selectedIndex,
        children: [
          _dashboard(),
          const BookManagementScreen(),
          BorrowingManagementScreen(adminId: widget.profile.uid),
          _moreActions(),
        ],
      ),
      bottomNavigationBar: LiquidNavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          if (index != _selectedIndex) HapticFeedback.selectionClick();
          setState(() => _selectedIndex = index);
        },
        destinations: const [
          LiquidNavigationDestination(
            icon: Icons.dashboard_outlined,
            selectedIcon: Icons.dashboard_rounded,
            label: 'Dashboard',
          ),
          LiquidNavigationDestination(
            icon: Icons.menu_book_outlined,
            selectedIcon: Icons.menu_book_rounded,
            label: 'Books',
          ),
          LiquidNavigationDestination(
            icon: Icons.assignment_outlined,
            selectedIcon: Icons.assignment_rounded,
            label: 'Requests',
          ),
          LiquidNavigationDestination(
            icon: Icons.more_horiz_rounded,
            selectedIcon: Icons.more_horiz_rounded,
            label: 'More',
          ),
        ],
      ),
    );
  }

  Widget _dashboard() {
    final firstName = widget.profile.name.trim().split(RegExp(r'\s+')).first;
    final inventoryProvider = context.watch<BookProvider>();
    final books = inventoryProvider.books
        .where((book) => book.isActive)
        .toList();
    final available = books.fold<int>(
      0,
      (total, book) => total + book.availableCopies,
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
      children: [
        Text(
          'Good morning, $firstName',
          key: const ValueKey('admin-dashboard-greeting'),
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.5),
        ),
        const SizedBox(height: 4),
        Text(
          'A live snapshot of the catalog and inventory.',
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: AppTheme.secondaryTextFor(context)),
        ),
        const SizedBox(height: 18),
        if (inventoryProvider.isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: LoadingIndicator(message: 'Loading catalog overview…'),
          )
        else if (inventoryProvider.error != null)
          EmptyStateWidget(
            title: 'Overview unavailable',
            message: inventoryProvider.error!,
            icon: Icons.cloud_off_outlined,
            action: TextButton(
              onPressed: inventoryProvider.retry,
              child: const Text('Try again'),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, _) {
              const columns = 2;
              return GridView.count(
                crossAxisCount: columns,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.65,
                children: [
                  DashboardStatCard(
                    label: inventoryProvider.hasMore
                        ? 'Active titles · loaded'
                        : 'Active titles',
                    value: '${books.length}',
                    icon: Icons.menu_book_rounded,
                  ),
                  DashboardStatCard(
                    label: inventoryProvider.hasMore
                        ? 'Available copies · loaded'
                        : 'Available copies',
                    value: '$available',
                    icon: Icons.library_books_outlined,
                    color: AppTheme.primary,
                  ),
                ],
              );
            },
          ),
        if (inventoryProvider.hasMore) ...[
          const SizedBox(height: 8),
          Text(
            'Counts reflect ${inventoryProvider.loadedCount} loaded inventory records. Open Books and load more for a broader catalog view.',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppTheme.secondaryTextFor(context)),
          ),
        ],
        const SizedBox(height: 18),
        _overviewCard(),
        const SizedBox(height: 24),
        SectionHeading(title: 'Quick actions'),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            SizedBox(
              width: 180,
              child: _ActionButton(
                icon: Icons.add_rounded,
                label: 'Add a book',
                onTap: _openBookForm,
              ),
            ),
            SizedBox(
              width: 180,
              child: _ActionButton(
                icon: Icons.inventory_2_outlined,
                label: 'Manage inventory',
                onTap: () => setState(() => _selectedIndex = 1),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _overviewCard() => FutureBuilder<LibraryReportSnapshot>(
    future: _overviewFuture,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Card(
          child: Padding(
            padding: EdgeInsets.all(18),
            child: LoadingIndicator(message: 'Loading circulation overview…'),
          ),
        );
      }
      if (snapshot.hasError || !snapshot.hasData) {
        return Card(
          child: ListTile(
            leading: const Icon(Icons.cloud_off_outlined),
            title: const Text('Circulation overview unavailable'),
            trailing: IconButton(
              onPressed: _refreshOverview,
              icon: const Icon(Icons.refresh),
            ),
          ),
        );
      }
      final report = snapshot.data!;
      final activeBooks = report.books.rows
          .where((book) => book['isActive'] == true)
          .toList();
      final physicalCopies = activeBooks.fold<int>(
        0,
        (total, book) => total + _reportInt(book['totalCopies']),
      );
      final snapshotAvailable = activeBooks.fold<int>(
        0,
        (total, book) => total + _reportInt(book['availableCopies']),
      );
      final activeLoans = report.loans.rows
          .where((loan) => loan['status'] == 'active')
          .toList();
      final overdue = activeLoans.where((loan) {
        final due = _reportDate(loan['dueAt']);
        return due != null && due.isBefore(report.generatedAt);
      }).length;
      final unpaidFines = report.fines.rows
          .where((fine) => fine['status'] == 'unpaid')
          .toList();
      final paidFines = report.fines.rows
          .where((fine) => fine['status'] == 'paid')
          .toList();
      final heldCopies = report.queues.rows.fold<int>(
        0,
        (total, queue) => total + _reportInt(queue['heldCount']),
      );
      final activeStudents = report.students.rows
          .where((student) => student['isActive'] == true)
          .length;
      final pendingRequests = report.requests.rows
          .where((request) => request['status'] == 'pending')
          .length;
      final waitingReservations = report.reservations.rows
          .where((item) => item['status'] == 'waiting')
          .length;
      final readyReservations = report.reservations.rows
          .where((item) => item['status'] == 'ready')
          .length;
      final pendingExtensions = report.extensions.rows
          .where((item) => item['status'] == 'pending')
          .length;
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Library overview',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    onPressed: _refreshOverview,
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Refresh statistics',
                  ),
                ],
              ),
              Text(
                'Updated ${DateFormat.yMMMd().add_jm().format(report.generatedAt)} · bounded report snapshot',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              _snapshotSection('Circulation', [
                ('Physical copies · snapshot', '$physicalCopies'),
                (
                  'Free to request · snapshot',
                  '${(snapshotAvailable - heldCopies).clamp(0, snapshotAvailable)}',
                ),
                ('Issued loans', '${activeLoans.length}'),
                ('Reserved holds', '$heldCopies'),
                ('Overdue loans', '$overdue'),
                ('Pending requests', '$pendingRequests'),
                (
                  'Waiting / ready',
                  '$waitingReservations / $readyReservations',
                ),
                ('Pending extensions', '$pendingExtensions'),
              ]),
              const SizedBox(height: 12),
              _snapshotSection('Students', [
                ('Students in snapshot', '${report.students.rows.length}'),
                ('Active students', '$activeStudents'),
                (
                  'Inactive students',
                  '${report.students.rows.length - activeStudents}',
                ),
              ]),
              const SizedBox(height: 12),
              _snapshotSection('Fines', [
                ('Unpaid fines', _dashboardMoney(unpaidFines)),
                ('Paid fines', _dashboardMoney(paidFines)),
              ]),
              const SizedBox(height: 8),
              Text(
                'Live inventory cards show loaded catalog values. This on-demand snapshot scans up to 2,000 records per collection; reserved holds are shown separately from available inventory.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (!report.complete)
                Text(
                  'At least one collection reached the report cap; see Reports for per-collection scope.',
                  style: TextStyle(color: AppTheme.errorFor(context)),
                ),
            ],
          ),
        ),
      );
    },
  );

  Future<LibraryReportSnapshot> _loadOverview() => Future.microtask(
    () => (widget.reportRepository ?? LibraryReportService()).load(),
  );

  Widget _snapshotSection(String title, List<(String, String)> items) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 6),
      LayoutBuilder(
        builder: (context, constraints) {
          const spacing = 8.0;
          final width = (constraints.maxWidth - spacing) / 2;
          return Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [
              for (var index = 0; index < items.length; index++)
                SizedBox(
                  width: items.length.isOdd && index == items.length - 1
                      ? constraints.maxWidth
                      : width,
                  child: InputDecorator(
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: AppTheme.secondarySurfaceFor(context),
                      border: OutlineInputBorder(
                        borderSide: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          items[index].$2,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          items[index].$1,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );

  void _refreshOverview() => setState(() => _overviewFuture = _loadOverview());

  int _reportInt(Object? value) => value is num ? value.toInt() : 0;
  DateTime? _reportDate(Object? value) => switch (value) {
    DateTime date => date,
    Timestamp timestamp => timestamp.toDate(),
    _ => null,
  };
  String _dashboardMoney(List<Map<String, dynamic>> fines) {
    final totals = <String, int>{};
    for (final fine in fines) {
      final currency = fine['currency'] as String? ?? 'PKR';
      totals[currency] = (totals[currency] ?? 0) + _reportInt(fine['amount']);
    }
    return totals.isEmpty
        ? '0'
        : totals.entries
              .map((entry) => '${entry.value} ${entry.key}')
              .join(', ');
  }

  Widget _moreActions() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
      children: [
        Card(
          child: ListTile(
            dense: true,
            minVerticalPadding: 8,
            leading: const Icon(Icons.person_outline_rounded),
            title: Text(widget.profile.name),
            subtitle: Text(widget.profile.email),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              _MoreActionTile(
                icon: Icons.bookmark_added_outlined,
                title: 'Reservations & extensions',
                subtitle: 'Manage queues, claims and loan extension requests',
                onTap: () => Navigator.push(
                  context,
                  AppNavigation.route<void>(
                    context,
                    (_) => ReservationExtensionManagementScreen(
                      adminId: widget.profile.uid,
                    ),
                  ),
                ),
              ),
              const Divider(height: 1, indent: 56, endIndent: 16),
              _MoreActionTile(
                icon: Icons.receipt_long_outlined,
                title: 'Fines',
                subtitle: 'Review outstanding and paid fines; record in-person payments',
                onTap: () => Navigator.push(
                  context,
                  AppNavigation.route<void>(
                    context,
                    (_) => FineManagementScreen(adminId: widget.profile.uid),
                  ),
                ),
              ),
              const Divider(height: 1, indent: 56, endIndent: 16),
              _MoreActionTile(
                icon: Icons.palette_outlined,
                title: 'Appearance',
                subtitle: 'System, light or dark theme',
                onTap: () => Navigator.push(
                  context,
                  AppNavigation.route<void>(
                    context,
                    (_) => const ThemePreferenceScreen(),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              _MoreActionTile(
                icon: Icons.tune_rounded,
                title: 'Library settings',
                subtitle: 'Loan limits, duration and approval',
                onTap: () => Navigator.push(
                  context,
                  AppNavigation.route<void>(
                    context,
                    (_) => const LibrarySettingsScreen(),
                  ),
                ),
              ),
              const Divider(height: 1, indent: 56, endIndent: 16),
              _MoreActionTile(
                icon: Icons.groups_outlined,
                title: 'Manage students',
                onTap: () => Navigator.push(
                  context,
                  AppNavigation.route<void>(
                    context,
                    (_) => StudentManagementScreen(adminId: widget.profile.uid),
                  ),
                ),
              ),
              const Divider(height: 1, indent: 56, endIndent: 16),
              _MoreActionTile(
                icon: Icons.analytics_outlined,
                title: 'Reports & analytics',
                onTap: () => Navigator.push(
                  context,
                  AppNavigation.route<void>(
                    context,
                    (_) => const LibraryReportsScreen(),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: () => context.read<AuthProvider>().signOut(),
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Sign out'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
          ),
        ),
      ],
    );
  }

  Future<void> _openBookForm() async {
    await Navigator.push<bool>(
      context,
      AppNavigation.route<bool>(context, (_) => const BookLookupScreen()),
    );
  }
}

class _MoreActionTile extends StatelessWidget {
  const _MoreActionTile({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    minVerticalPadding: 8,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
    leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle!),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: onTap,
  );
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onTap,
    icon: Icon(icon, size: 19),
    label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    style: OutlinedButton.styleFrom(
      alignment: Alignment.centerLeft,
      foregroundColor: Theme.of(context).colorScheme.primary,
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
