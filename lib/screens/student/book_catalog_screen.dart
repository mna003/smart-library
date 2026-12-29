import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/book_model.dart';
import '../../providers/book_provider.dart';
import '../../utils/app_theme.dart';
import '../../utils/app_navigation.dart';
import '../../utils/book_categories.dart';
import '../../widgets/book_widgets.dart';
import '../../widgets/empty_state_widget.dart';
import 'book_details_screen.dart';

class BookCatalogScreen extends StatefulWidget {
  const BookCatalogScreen({super.key});

  @override
  State<BookCatalogScreen> createState() => _BookCatalogScreenState();
}

class _BookCatalogScreenState extends State<BookCatalogScreen> {
  bool _gridView = true;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<BookProvider>();
    final visible = provider.filteredBooks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Explore catalog',
                key: const ValueKey('student-catalog-heading'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: AppSearchField(
                      hintText: 'Search books, authors, ISBN',
                      onChanged: provider.setSearch,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Badge(
                    isLabelVisible:
                        provider.availableOnly || provider.category != null,
                    smallSize: 8,
                    child: IconButton.filledTonal(
                      tooltip: 'Filter books',
                      onPressed: () => _showFilters(context, provider),
                      icon: const Icon(Icons.tune_rounded),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        SizedBox(
          height: 42,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 5, 14, 3),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: CategoryChip(
                  label: 'All books',
                  selected: provider.category == null,
                  onSelected: () => provider.setCategory(null),
                ),
              ),
              for (final category in BookCategories.all)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: CategoryChip(
                    label: category.name,
                    icon: category.icon,
                    selected: provider.category == category.name,
                    onSelected: () => provider.setCategory(category.name),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 14, 7),
          child: Row(
            children: [
              Expanded(
                child: AnimatedSwitcher(
                  key: const ValueKey('catalog-result-count'),
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : AppMotion.filter,
                  reverseDuration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : AppMotion.filter,
                  switchInCurve: AppMotion.emphasisCurve,
                  switchOutCurve: Curves.easeInCubic,
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.centerLeft,
                    children: [...previous, ?current],
                  ),
                  child: Text(
                    provider.hasMore
                        ? '${visible.length} matches · ${provider.loadedCount} loaded'
                        : '${visible.length} books',
                    key: ValueKey(
                      '${provider.hasMore}:${visible.length}:${provider.loadedCount}',
                    ),
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: AppTheme.secondaryTextFor(context),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              _ViewToggle(
                isGrid: _gridView,
                onChanged: (value) => setState(() => _gridView = value),
              ),
            ],
          ),
        ),
        Expanded(child: _buildResults(context, provider, visible)),
      ],
    );
  }

  Widget _buildResults(
    BuildContext context,
    BookProvider provider,
    List<BookModel> books,
  ) {
    if (provider.isLoading && books.isEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final count = _columnCount(constraints.maxWidth);
          return GridView.builder(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            itemCount: count * 2,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: count,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              mainAxisExtent: 280,
            ),
            itemBuilder: (_, _) => const BookCoverSkeleton(),
          );
        },
      );
    }
    if (provider.error != null && books.isEmpty) {
      return EmptyStateWidget(
        title: 'Catalog unavailable',
        message: provider.error!,
        icon: Icons.cloud_off_outlined,
        action: TextButton.icon(
          onPressed: provider.retry,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Try again'),
        ),
      );
    }
    if (books.isEmpty) {
      return EmptyStateWidget(
        title: provider.books.isEmpty
            ? 'No books available'
            : 'No matching books',
        message: provider.hasMore
            ? 'No matches among the ${provider.loadedCount} books loaded so far. Load another page to continue searching.'
            : provider.books.isEmpty
            ? 'The library has not added any active books yet.'
            : 'Try another search or clear your filters.',
        icon: Icons.menu_book_outlined,
        action: provider.hasMore
            ? TextButton.icon(
                onPressed: provider.isLoadingMore ? null : provider.loadMore,
                icon: const Icon(Icons.expand_more),
                label: Text(
                  provider.isLoadingMore ? 'Loading…' : 'Load more books',
                ),
              )
            : provider.books.isEmpty
            ? null
            : TextButton(
                onPressed: provider.clearFilters,
                child: const Text('Clear filters'),
              ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!_gridView) {
          return ListView.builder(
            key: const ValueKey('catalog-list-view'),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            itemCount: books.length + (provider.hasMore ? 1 : 0),
            itemBuilder: (context, index) {
              if (index == books.length) return _loadMoreButton(provider);
              final book = books[index];
              final heroTag = 'catalog-cover-${book.id}';
              return BookCard(
                book: book,
                heroTag: heroTag,
                onTap: () => _openBook(context, book, heroTag),
              );
            },
          );
        }
        final count = _columnCount(constraints.maxWidth);
        final scale = MediaQuery.textScalerOf(context).scale(1);
        return GridView.builder(
          key: const ValueKey('catalog-grid-view'),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          itemCount: books.length + (provider.hasMore ? 1 : 0),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: count,
            mainAxisSpacing: 11,
            crossAxisSpacing: 11,
            mainAxisExtent: 276 + ((scale - 1).clamp(0, 1) * 44),
          ),
          itemBuilder: (context, index) {
            if (index == books.length) return _loadMoreButton(provider);
            final book = books[index];
            final heroTag = 'catalog-cover-${book.id}';
            return BookGridCard(
              book: book,
              heroTag: heroTag,
              onTap: () => _openBook(context, book, heroTag),
            );
          },
        );
      },
    );
  }

  int _columnCount(double width) {
    if (width < 370) return 1;
    if (width < 560) return 2;
    if (width < 760) return 3;
    return 4;
  }

  Widget _loadMoreButton(BookProvider provider) => Center(
    child: TextButton.icon(
      onPressed: provider.isLoadingMore ? null : provider.loadMore,
      icon: provider.isLoadingMore
          ? const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.expand_more_rounded),
      label: Text(provider.isLoadingMore ? 'Loading…' : 'Load more books'),
    ),
  );

  void _openBook(BuildContext context, BookModel book, String heroTag) =>
      Navigator.push(
        context,
        AppNavigation.route<void>(
          context,
          (_) => BookDetailsScreen(book: book, heroTag: heroTag),
        ),
      );

  Future<void> _showFilters(BuildContext context, BookProvider provider) async {
    var category = provider.category;
    var availableOnly = provider.availableOnly;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: AppMotion.sheet,
              reverseDuration: AppMotion.sheet,
            ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          return SafeArea(
            child: FractionallySizedBox(
              heightFactor: .82,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Filter catalog',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close filters',
                          onPressed: () => Navigator.pop(sheetContext),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Category',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              CategoryChip(
                                label: 'All books',
                                selected: category == null,
                                onSelected: () =>
                                    setSheetState(() => category = null),
                              ),
                              for (final item in BookCategories.all)
                                CategoryChip(
                                  label: item.name,
                                  icon: item.icon,
                                  selected: category == item.name,
                                  onSelected: () =>
                                      setSheetState(() => category = item.name),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Available now'),
                            subtitle: const Text(
                              'Only show books with copies available',
                            ),
                            value: availableOnly,
                            onChanged: (value) =>
                                setSheetState(() => availableOnly = value),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: Row(
                      children: [
                        TextButton(
                          onPressed: () => setSheetState(() {
                            category = null;
                            availableOnly = false;
                          }),
                          child: const Text('Reset'),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: () {
                              provider.setCategory(category);
                              provider.setAvailableOnly(availableOnly);
                              Navigator.pop(sheetContext);
                            },
                            child: const Text('Apply filters'),
                          ),
                        ),
                      ],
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
}

class _ViewToggle extends StatelessWidget {
  const _ViewToggle({required this.isGrid, required this.onChanged});
  final bool isGrid;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedButton<bool>(
    showSelectedIcon: false,
    segments: const [
      ButtonSegment(
        value: true,
        icon: Icon(Icons.grid_view_rounded, size: 18),
        tooltip: 'Grid view',
      ),
      ButtonSegment(
        value: false,
        icon: Icon(Icons.view_agenda_outlined, size: 18),
        tooltip: 'List view',
      ),
    ],
    selected: {isGrid},
    onSelectionChanged: (value) {
      HapticFeedback.selectionClick();
      onChanged(value.first);
    },
    style: SegmentedButton.styleFrom(
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
    ),
  );
}
