import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/book_model.dart';
import '../../providers/book_provider.dart';
import '../../utils/app_theme.dart';
import '../../utils/app_navigation.dart';
import '../../utils/book_categories.dart';
import '../../widgets/book_widgets.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/loading_indicator.dart';
import '../student/book_details_screen.dart';
import 'book_form_screen.dart';
import 'book_lookup_screen.dart';

class BookManagementScreen extends StatelessWidget {
  const BookManagementScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final provider = context.watch<BookProvider>();
    final books = provider.filteredBooks;
    final allBooks = provider.books;
    final active = allBooks.where((book) => book.isActive).toList();
    final totalCopies = active.fold<int>(
      0,
      (sum, book) => sum + book.totalCopies,
    );
    final available = active.fold<int>(
      0,
      (sum, book) => sum + book.availableCopies,
    );
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Book inventory',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 3),
                Text(
                  'Search and maintain the active library catalog.',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: AppTheme.secondaryTextFor(context)),
                ),
                const SizedBox(height: 12),
                AppSearchField(
                  hintText: 'Search title, author or ISBN',
                  onChanged: provider.setSearch,
                ),
              ],
            ),
          ),
          if (provider.isLoading)
            const LinearProgressIndicator(minHeight: 2)
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              child: Row(
                children: [
                  Expanded(
                    child: _metric(
                      context,
                      provider.hasMore
                          ? 'Active titles · loaded'
                          : 'Active titles',
                      '${active.length}',
                      Icons.menu_book_outlined,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _metric(
                      context,
                      'Loaded copies',
                      '$totalCopies total · $available available',
                      Icons.inventory_2_outlined,
                    ),
                  ),
                ],
              ),
            ),
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                _filter(provider, 'Active', true),
                _filter(provider, 'Archived', false),
                _filter(provider, 'All', null),
                for (final category in BookCategories.all)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: CategoryChip(
                      label: category.name,
                      selected: provider.category == category.name,
                      icon: category.icon,
                      onSelected: () => provider.setCategory(
                        provider.category == category.name
                            ? null
                            : category.name,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (provider.isLoading)
            const Expanded(
              child: LoadingIndicator(message: 'Loading inventory…'),
            )
          else if (provider.error != null)
            Expanded(
              child: EmptyStateWidget(
                title: 'Inventory unavailable',
                message: provider.error!,
                icon: Icons.cloud_off_outlined,
                action: TextButton(
                  onPressed: provider.retry,
                  child: const Text('Try again'),
                ),
              ),
            )
          else if (books.isEmpty)
            Expanded(
              child: EmptyStateWidget(
                title: provider.activeFilter == false
                    ? 'No archived books'
                    : 'No books found',
                message: provider.hasMore
                    ? 'No match in the ${provider.loadedCount} loaded records. Load another page to continue browsing or searching.'
                    : provider.search.isEmpty
                    ? 'Add a book to start managing the library catalog.'
                    : 'Try another search or clear your filters.',
                icon: Icons.menu_book_outlined,
                action: provider.hasMore
                    ? TextButton.icon(
                        onPressed: provider.isLoadingMore
                            ? null
                            : provider.loadMore,
                        icon: const Icon(Icons.download_rounded),
                        label: Text(
                          provider.isLoadingMore
                              ? 'Loading…'
                              : 'Load more books',
                        ),
                      )
                    : TextButton(
                        onPressed: provider.clearFilters,
                        child: const Text('Clear filters'),
                      ),
              ),
            )
          else
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
                itemCount: books.length + (provider.hasMore ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index >= books.length) {
                    return Center(
                      child: TextButton.icon(
                        onPressed: provider.isLoadingMore
                            ? null
                            : provider.loadMore,
                        icon: const Icon(Icons.expand_more),
                        label: Text(
                          provider.isLoadingMore
                              ? 'Loading…'
                              : 'Load more books',
                        ),
                      ),
                    );
                  }
                  final book = books[index];
                  final heroTag = 'inventory-cover-${book.id}';
                  return BookCard(
                    book: book,
                    heroTag: heroTag,
                    admin: true,
                    onTap: () => Navigator.push(
                      context,
                      AppNavigation.route<void>(
                        context,
                        (_) => BookDetailsScreen(book: book, heroTag: heroTag),
                      ),
                    ),
                    onEdit: () => _openForm(context, book),
                    onArchive: () => _confirmArchive(context, book),
                  );
                },
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(context, null),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add book'),
      ),
    );
  }

  Widget _filter(BookProvider provider, String label, bool? value) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 3),
    child: ChoiceChip(
      label: Text(label),
      selected: provider.activeFilter == value,
      onSelected: (_) => provider.setActiveFilter(value),
    ),
  );
  Widget _metric(
    BuildContext context,
    String label,
    String value,
    IconData icon,
  ) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.labelSmall),
                Text(
                  value,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Future<void> _openForm(BuildContext context, BookModel? book) async {
    await Navigator.push<bool>(
      context,
      AppNavigation.route<bool>(
        context,
        (_) => book == null
            ? const BookLookupScreen()
            : BookFormScreen(book: book),
      ),
    );
  }

  Future<void> _confirmArchive(
    BuildContext context,
    BookModel selectedBook,
  ) async {
    final restore = !selectedBook.isActive;
    final confirmed = await AppNavigation.dialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(restore ? 'Restore book?' : 'Archive book?'),
        content: Text(
          restore
              ? 'This book will become visible in the student catalog again.'
              : 'This book will be hidden from students. Its record and inventory history will be retained.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(restore ? 'Restore' : 'Archive'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final error = await context.read<BookProvider>().setArchived(
      selectedBook,
      archived: !restore,
    );
    if (error != null && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
    }
  }
}
