import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/user_model.dart';
import '../../models/book_model.dart';
import '../../models/library_models.dart';
import '../../providers/auth_provider.dart';
import '../../providers/book_provider.dart';
import '../../utils/app_theme.dart';
import '../../utils/app_navigation.dart';
import '../../utils/book_categories.dart';
import 'theme_preference_screen.dart';
import '../../widgets/book_widgets.dart';
import '../../widgets/glass_surface.dart';
import '../../widgets/liquid_navigation_bar.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/student_notification_bell.dart';
import 'book_catalog_screen.dart';
import 'my_books_screen.dart';
import 'notifications_screen.dart';
import 'book_details_screen.dart';
import 'my_fines_screen.dart';
import 'reminder_settings_screen.dart';
import '../../providers/borrowing_provider.dart';
import '../../services/local_reminder_service.dart';

class StudentDashboardScreen extends StatefulWidget {
  const StudentDashboardScreen({super.key, required this.profile});
  final UserModel profile;

  @override
  State<StudentDashboardScreen> createState() => _StudentDashboardScreenState();
}

class _StudentDashboardScreenState extends State<StudentDashboardScreen> {
  int _selectedIndex = 0;
  bool _watching = false;
  BookProvider? _bookProvider;
  Object? _watchHandle;
  final LocalReminderService _reminders = LocalReminderService();
  StreamSubscription<List<IssuedBookModel>>? _loanSubscription;
  Stream<List<IssuedBookModel>>? _loansStream;
  Stream<Map<String, int>>? _fineBalanceStream;
  static const _titles = ['HOME', 'EXPLORE', 'MY BOOKS', 'PROFILE'];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bookProvider = context.read<BookProvider>();
    if (!_watching) {
      _watching = true;
      _watchHandle = _bookProvider!.watchBooks(administrator: false);
      final borrowing = Provider.of<BorrowingProvider?>(context, listen: false);
      if (borrowing != null) {
        _fineBalanceStream = borrowing.fineBalanceFor(widget.profile.uid);
        _loansStream = borrowing
            .loansFor(widget.profile.uid)
            .asBroadcastStream(
              onCancel: (subscription) => subscription.cancel(),
            );
        _loanSubscription = _loansStream!.listen((loans) async {
          final preferences = await _reminders.preferencesFor(
            widget.profile.uid,
          );
          await _reminders.sync(
            widget.profile.uid,
            loans,
            preferences: preferences,
          );
          await borrowing.syncDueNotifications(widget.profile.uid);
        });
      }
    }
  }

  @override
  void dispose() {
    _bookProvider?.stopWatching(_watchHandle);
    _loanSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: AppHeader(eyebrow: _titles[_selectedIndex]),
      actions: [
        StudentNotificationBell(
          profile: widget.profile,
          onPressed: () => Navigator.of(context).push(
            AppNavigation.route<void>(
              context,
              (_) => NotificationsScreen(profile: widget.profile),
            ),
          ),
        ),
        const SizedBox(width: 5),
      ],
    ),
    body: PersistentTabStack(
      index: _selectedIndex,
      children: [
        _StudentHome(
          profile: widget.profile,
          loanStream: _loansStream,
          fineBalanceStream: _fineBalanceStream,
          onExplore: _openExplore,
          onCategory: _selectCategory,
        ),
        const BookCatalogScreen(),
        MyBooksScreen(profile: widget.profile),
        _ProfileTab(profile: widget.profile),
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
          icon: Icons.home_outlined,
          selectedIcon: Icons.home_rounded,
          label: 'Home',
        ),
        LiquidNavigationDestination(
          icon: Icons.explore_outlined,
          selectedIcon: Icons.explore_rounded,
          label: 'Explore',
        ),
        LiquidNavigationDestination(
          icon: Icons.book_outlined,
          selectedIcon: Icons.book_rounded,
          label: 'My Books',
        ),
        LiquidNavigationDestination(
          icon: Icons.person_outline_rounded,
          selectedIcon: Icons.person_rounded,
          label: 'Profile',
        ),
      ],
    ),
  );

  void _openExplore() {
    context.read<BookProvider>().clearFilters();
    setState(() => _selectedIndex = 1);
  }

  void _selectCategory(String category) {
    context.read<BookProvider>().setCategory(category);
    setState(() => _selectedIndex = 1);
  }
}

class _StudentHome extends StatelessWidget {
  const _StudentHome({
    required this.profile,
    required this.loanStream,
    required this.fineBalanceStream,
    required this.onExplore,
    required this.onCategory,
  });
  final UserModel profile;
  final Stream<List<IssuedBookModel>>? loanStream;
  final Stream<Map<String, int>>? fineBalanceStream;
  final VoidCallback onExplore;
  final ValueChanged<String> onCategory;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<BookProvider>();
    final firstName = profile.name.trim().split(RegExp(r'\s+')).first;
    final categories = BookCategories.all.take(7).toList();
    final featured = provider.availablePreview.isEmpty
        ? null
        : provider.availablePreview.first;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 26),
      children: [
        Text(
          'Welcome, $firstName',
          key: const ValueKey('student-home-greeting'),
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 3),
        Text(
          'Find your next good read.',
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: AppTheme.secondaryTextFor(context)),
        ),
        const SizedBox(height: 17),
        AppSearchField(
          hintText: 'Search books, authors, ISBN',
          readOnly: true,
          onTap: onExplore,
          onChanged: null,
        ),
        const SizedBox(height: 20),
        if (featured != null)
          _FeaturedBookBanner(book: featured)
        else
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.featuredSurfaceFor(context),
              borderRadius: BorderRadius.circular(AppRadii.hero),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.auto_stories_rounded,
                  color: AppTheme.goldFor(context),
                  size: 34,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Explore the university collection by subject or title.',
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: AppTheme.primaryTextFor(context)),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 21),
        SectionHeading(
          title: 'Browse by subject',
          actionLabel: 'All books',
          onAction: onExplore,
        ),
        const SizedBox(height: 9),
        SizedBox(
          height: 86,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: categories.length,
            separatorBuilder: (_, _) => const SizedBox(width: 9),
            itemBuilder: (context, index) {
              final category = categories[index];
              return SizedBox(
                width: 78,
                child: InkWell(
                  onTap: () => onCategory(category.name),
                  borderRadius: BorderRadius.circular(14),
                  child: Column(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: BookCategories.colorFor(
                            context,
                            category.name,
                          ).withValues(alpha: .14),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Icon(
                          category.icon,
                          color: BookCategories.colorFor(
                            context,
                            category.name,
                          ),
                          size: 23,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        category.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(height: 1.1),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 15),
        SectionHeading(
          title: 'Available to explore',
          actionLabel: 'View catalog',
          onAction: onExplore,
        ),
        const SizedBox(height: 9),
        if (provider.isLoading && provider.books.isEmpty)
          SizedBox(
            height: 218,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: 3,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, _) =>
                  const SizedBox(width: 150, child: BookCoverSkeleton()),
            ),
          )
        else if (provider.error != null && provider.books.isEmpty)
          EmptyStateWidget(
            title: 'Catalog unavailable',
            message: provider.error!,
            icon: Icons.cloud_off_outlined,
            action: TextButton(
              onPressed: provider.retry,
              child: const Text('Try again'),
            ),
          )
        else if (provider.availablePreview.isEmpty)
          const EmptyStateWidget(
            title: 'No available books yet',
            message: 'Books with copies available will appear here.',
            icon: Icons.auto_stories_outlined,
          )
        else
          SizedBox(
            height: 228,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: provider.availablePreview.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final book = provider.availablePreview[index];
                return SizedBox(
                  width: 152,
                  child: Card(
                    child: InkWell(
                      onTap: () {
                        final heroTag = 'home-cover-${book.id}';
                        Navigator.push(
                          context,
                          AppNavigation.route<void>(
                            context,
                            (_) =>
                                BookDetailsScreen(book: book, heroTag: heroTag),
                          ),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(9),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Center(
                                child: BookCoverPlaceholder(
                                  book: book,
                                  height: 145,
                                  width: 100,
                                  heroTag: 'home-cover-${book.id}',
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              book.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              book.author,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: AppTheme.secondaryTextFor(context),
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: 14),
        _StudentFineSummary(
          profile: profile,
          loanStream: loanStream,
          fineBalanceStream: fineBalanceStream,
        ),
      ],
    );
  }
}

class _FeaturedBookBanner extends StatelessWidget {
  const _FeaturedBookBanner({required this.book});
  final BookModel book;

  @override
  Widget build(BuildContext context) {
    final heroTag = 'home-feature-${book.id}';
    final dark = Theme.of(context).brightness == Brightness.dark;
    return GlassSurface(
      padding: const EdgeInsets.all(14),
      radius: AppRadii.hero,
      blur: 8,
      tint: AppTheme.featuredSurfaceFor(context),
      child: Row(
        children: [
          BookCoverPlaceholder(
            book: book,
            height: 134,
            width: 92,
            heroTag: heroTag,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'FEATURED FROM THE CATALOG',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppTheme.goldFor(context),
                    letterSpacing: .8,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  book.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppTheme.primaryTextFor(context),
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  book.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: AppTheme.secondaryTextFor(context)),
                ),
                const SizedBox(height: 9),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      AppNavigation.route<void>(
                        context,
                        (_) => BookDetailsScreen(book: book, heroTag: heroTag),
                      ),
                    ),
                    icon: Icon(
                      Icons.arrow_forward_rounded,
                      size: 17,
                      color: dark ? AppTheme.deepTeal : Colors.white,
                    ),
                    label: Text(
                      'View book',
                      style: TextStyle(
                        color: dark ? AppTheme.deepTeal : Colors.white,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: dark
                          ? AppTheme.darkGold
                          : AppTheme.primary,
                      foregroundColor: dark ? AppTheme.deepTeal : Colors.white,
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileTab extends StatelessWidget {
  const _ProfileTab({required this.profile});
  final UserModel profile;

  @override
  Widget build(BuildContext context) => ListView(
    key: const ValueKey('student-profile-list'),
    padding: const EdgeInsets.all(18),
    children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              CircleAvatar(
                radius: 29,
                backgroundColor: AppTheme.secondarySurfaceFor(context),
                child: Text(
                  profile.name.isEmpty ? '?' : profile.name[0].toUpperCase(),
                  style: Theme.of(context).textTheme.headlineMedium
                      ?.copyWith(color: Theme.of(context).colorScheme.primary),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                profile.name,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 3),
              Text(
                profile.email,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: AppTheme.secondaryTextFor(context)),
              ),
              const SizedBox(height: 10),
              const Divider(height: 1),
              _ProfileDetail(
                icon: Icons.badge_outlined,
                label: 'Registration number',
                value: profile.registrationNumber,
                compact: true,
              ),
              _ProfileDetail(
                icon: Icons.account_balance_outlined,
                label: 'Department',
                value: profile.department,
                compact: true,
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
        child: Text(
          'Preferences',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      Card(
        child: Column(
          children: [
            ListTile(
              dense: true,
              minVerticalPadding: 8,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              leading: Icon(
                Icons.palette_outlined,
                color: AppTheme.goldFor(context),
              ),
              title: const Text('Appearance'),
              subtitle: const Text('System, light or dark theme'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.push(
                context,
                AppNavigation.route<void>(
                  context,
                  (_) => const ThemePreferenceScreen(),
                ),
              ),
            ),
            const Divider(height: 1, indent: 56, endIndent: 16),
            ListTile(
              dense: true,
              minVerticalPadding: 8,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              leading: Icon(
                Icons.notifications_active_outlined,
                color: AppTheme.goldFor(context),
              ),
              title: const Text('Loan reminders'),
              subtitle: const Text(
                'Choose local due date and overdue reminders',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.push(
                context,
                AppNavigation.route<void>(
                  context,
                  (_) => ReminderSettingsScreen(uid: profile.uid),
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      Card(
        child: ListTile(
          leading: const GoldenBookmarkMark(width: 40),
          title: const Text('Smart Library'),
          subtitle: const Text('Discover. Learn. Grow.'),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Text('Account', style: Theme.of(context).textTheme.titleMedium),
      ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.receipt_long_outlined),
          title: const Text('My fines'),
          subtitle: const Text('Estimates, outstanding fines and paid history'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.push(
            context,
            AppNavigation.route<void>(
              context,
              (_) => MyFinesScreen(profile: profile),
            ),
          ),
        ),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: () => _signOut(context),
        icon: const Icon(Icons.logout_rounded),
        label: const Text('Sign out'),
      ),
    ],
  );

  Future<void> _signOut(BuildContext context) async {
    await LocalReminderService().signOut();
    if (!context.mounted) return;
    final auth = context.read<AuthProvider>();
    await auth.signOut();
    if (context.mounted && auth.errorMessage != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(auth.errorMessage!)));
    }
  }
}

class _StudentFineSummary extends StatelessWidget {
  const _StudentFineSummary({
    required this.profile,
    required this.loanStream,
    required this.fineBalanceStream,
  });
  final UserModel profile;
  final Stream<List<IssuedBookModel>>? loanStream;
  final Stream<Map<String, int>>? fineBalanceStream;
  @override
  Widget build(BuildContext context) => StreamBuilder<Map<String, int>>(
    stream: fineBalanceStream,
    builder: (context, snapshot) => StreamBuilder<List<IssuedBookModel>>(
      stream: loanStream,
      builder: (context, loans) {
        final active =
            loans.data?.where((loan) => loan.status == 'active').toList() ??
            const <IssuedBookModel>[];
        final overdue = active
            .where((loan) => loan.isOverdueAt(DateTime.now()))
            .length;
        final balance = snapshot.hasError
            ? 'Balance unavailable'
            : !snapshot.hasData
            ? 'Loading balance…'
            : snapshot.data!.isEmpty
            ? 'No balance due'
            : snapshot.data!.entries
                  .map((e) => '${e.value} ${e.key}')
                  .join(' · ');
        return Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(
              children: [
                Expanded(
                  child: _SummaryAction(
                    icon: Icons.menu_book_outlined,
                    title: 'Circulation',
                    value: loans.hasError
                        ? 'Unavailable'
                        : loans.hasData
                        ? '${active.length} active · $overdue overdue'
                        : 'Loading loans…',
                    onTap: () => Navigator.push(
                      context,
                      AppNavigation.route<void>(
                        context,
                        (_) => MyBooksScreen(profile: profile),
                      ),
                    ),
                  ),
                ),
                const SizedBox(
                  height: 38,
                  child: VerticalDivider(width: 18, thickness: 1),
                ),
                Expanded(
                  child: _SummaryAction(
                    icon: Icons.account_balance_wallet_outlined,
                    title: 'Finalized fines',
                    value: balance,
                    onTap: () => Navigator.push(
                      context,
                      AppNavigation.route<void>(
                        context,
                        (_) => MyFinesScreen(profile: profile),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _SummaryAction extends StatelessWidget {
  const _SummaryAction({
    required this.icon,
    required this.title,
    required this.value,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 19, color: AppTheme.goldFor(context)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(
                  value,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: AppTheme.secondaryTextFor(context)),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _ProfileDetail extends StatelessWidget {
  const _ProfileDetail({
    required this.icon,
    required this.label,
    required this.value,
    this.compact = false,
  });
  final IconData icon;
  final String label;
  final String value;
  final bool compact;

  @override
  Widget build(BuildContext context) => ListTile(
    dense: compact,
    minVerticalPadding: compact ? 0 : null,
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
    title: Text(
      label,
      style: Theme.of(context).textTheme.labelMedium
          ?.copyWith(color: AppTheme.secondaryTextFor(context)),
    ),
    subtitle: Text(
      value,
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(fontWeight: FontWeight.w600),
    ),
  );
}
