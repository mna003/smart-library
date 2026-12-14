import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/open_library_book.dart';
import '../../providers/book_provider.dart';
import '../../services/open_library_service.dart';
import '../../utils/app_navigation.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/loading_indicator.dart';
import '../../widgets/open_library_result_card.dart';
import 'book_form_screen.dart';

class BookLookupScreen extends StatefulWidget {
  const BookLookupScreen({super.key, this.service});
  final OpenLibraryService? service;

  @override
  State<BookLookupScreen> createState() => _BookLookupScreenState();
}

class _BookLookupScreenState extends State<BookLookupScreen> {
  late final OpenLibraryService _service;
  final _isbn = TextEditingController();
  final _title = TextEditingController();
  final _author = TextEditingController();
  _LookupMode? _mode;
  List<OpenLibraryBook> _results = [];
  bool _loading = false;
  bool _searched = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? OpenLibraryService();
  }

  @override
  void dispose() {
    _isbn.dispose();
    _title.dispose();
    _author.dispose();
    if (widget.service == null) _service.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (_loading || _mode == null) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
      _searched = true;
      _results = [];
    });
    try {
      if (_mode == _LookupMode.isbn) {
        final result = await _service.findByIsbn(_isbn.text);
        if (mounted) setState(() => _results = result == null ? [] : [result]);
      } else {
        final results = await _service.searchBooks(
          title: _title.text,
          author: _author.text,
        );
        if (mounted) setState(() => _results = results);
      }
    } on OpenLibraryException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not search Open Library. Try again.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _selectResult(OpenLibraryBook result) {
    final normalizedIsbn = OpenLibraryService.normalizeIsbn(result.primaryIsbn);
    final duplicates = context
        .read<BookProvider>()
        .books
        .where(
          (book) =>
              normalizedIsbn.isNotEmpty &&
              OpenLibraryService.normalizeIsbn(book.isbn) == normalizedIsbn,
        )
        .toList();
    if (duplicates.isEmpty) {
      _openForm(result);
      return;
    }
    AppNavigation.dialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ISBN already in inventory'),
        content: Text(
          '“${duplicates.first.title}” already uses ISBN ${result.primaryIsbn}. Review that record or continue only if this is a different edition.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              Navigator.push<void>(
                context,
                AppNavigation.route<void>(
                  context,
                  (_) => BookFormScreen(book: duplicates.first),
                ),
              );
            },
            child: const Text('Review existing'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              _openForm(result);
            },
            child: const Text('Review new edition'),
          ),
        ],
      ),
    );
  }

  Future<void> _openForm(OpenLibraryBook? result) async {
    await Navigator.push<bool>(
      context,
      AppNavigation.route<bool>(
        context,
        (_) => BookFormScreen(importedBook: result?.toBookModel()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Add a book')),
    body: SafeArea(
      child: _mode == null ? _choiceView(context) : _searchView(context),
    ),
  );

  Widget _choiceView(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Text(
        'Add book to inventory',
        style: Theme.of(context).textTheme.headlineSmall
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      Text(
        'Find bibliographic details online and review them before saving, or enter the book manually.',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
      const SizedBox(height: 24),
      _choice(
        context,
        icon: Icons.qr_code_scanner_rounded,
        title: 'Find by ISBN',
        subtitle: 'Look up a specific edition',
        onTap: () => setState(() => _mode = _LookupMode.isbn),
      ),
      _choice(
        context,
        icon: Icons.travel_explore_rounded,
        title: 'Search online catalog',
        subtitle: 'Search by title and author',
        onTap: () => setState(() => _mode = _LookupMode.search),
      ),
      _choice(
        context,
        icon: Icons.edit_note_rounded,
        title: 'Add manually',
        subtitle: 'Enter all book details yourself',
        onTap: () => _openForm(null),
      ),
      const SizedBox(height: 18),
      const Text(
        'External records are suggestions. Category, shelf location and physical copy count are always reviewed and entered by the librarian.',
      ),
    ],
  );

  Widget _searchView(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _loading
                    ? null
                    : () => setState(() {
                        _mode = null;
                        _results = [];
                        _searched = false;
                        _error = null;
                      }),
                icon: const Icon(Icons.arrow_back_rounded),
                label: const Text('Lookup options'),
              ),
            ),
            if (_mode == _LookupMode.isbn)
              TextField(
                controller: _isbn,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _search(),
                decoration: const InputDecoration(
                  labelText: 'ISBN-10 or ISBN-13',
                  hintText: 'Enter ISBN',
                  prefixIcon: Icon(Icons.numbers_rounded),
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _title,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Title',
                        prefixIcon: Icon(Icons.menu_book_outlined),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _author,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _search(),
                      decoration: const InputDecoration(
                        labelText: 'Author',
                        prefixIcon: Icon(Icons.person_outline_rounded),
                      ),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _loading ? null : _search,
                icon: const Icon(Icons.search_rounded),
                label: Text(_loading ? 'Searching…' : 'Search Open Library'),
              ),
            ),
          ],
        ),
      ),
      Expanded(
        child: _loading
            ? const LoadingIndicator(message: 'Searching Open Library…')
            : _error != null
            ? EmptyStateWidget(
                title: 'Search unavailable',
                message: _error!,
                icon: Icons.cloud_off_outlined,
                action: TextButton(
                  onPressed: _search,
                  child: const Text('Try again'),
                ),
              )
            : _results.isNotEmpty
            ? ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                itemCount: _results.length,
                itemBuilder: (context, index) => OpenLibraryResultCard(
                  book: _results[index],
                  onTap: () => _selectResult(_results[index]),
                ),
              )
            : EmptyStateWidget(
                title: _searched
                    ? 'No matching records'
                    : 'Search Open Library',
                message: _searched
                    ? 'Try a different title, author or ISBN. Manual entry is always available.'
                    : 'Search results are limited and retrieved only when requested.',
                icon: Icons.travel_explore_rounded,
              ),
      ),
    ],
  );

  Widget _choice(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) => Card(
    child: ListTile(
      leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    ),
  );
}

enum _LookupMode { isbn, search }
