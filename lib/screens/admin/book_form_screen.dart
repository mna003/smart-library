import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../utils/app_navigation.dart';

import '../../models/book_model.dart';
import '../../providers/book_provider.dart';
import '../../utils/book_categories.dart';
import '../../utils/book_form_validators.dart';
import '../../widgets/book_widgets.dart';

class BookFormScreen extends StatefulWidget {
  const BookFormScreen({super.key, this.book, this.importedBook});
  final BookModel? book;
  final BookModel? importedBook;
  @override
  State<BookFormScreen> createState() => _BookFormScreenState();
}

class _BookFormScreenState extends State<BookFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _author;
  late final TextEditingController _isbn;
  late final TextEditingController _description;
  late final TextEditingController _publisher;
  late final TextEditingController _year;
  late final TextEditingController _shelf;
  late final TextEditingController _copies;
  late String _category;
  bool _saving = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    final book = widget.book ?? widget.importedBook;
    _title = TextEditingController(text: book?.title ?? '');
    _author = TextEditingController(text: book?.author ?? '');
    _isbn = TextEditingController(text: book?.isbn ?? '');
    _description = TextEditingController(text: book?.description ?? '');
    _publisher = TextEditingController(text: book?.publisher ?? '');
    _year = TextEditingController(
      text: book?.publicationYear?.toString() ?? '',
    );
    _shelf = TextEditingController(text: book?.shelfLocation ?? '');
    _copies = TextEditingController(text: book?.totalCopies.toString() ?? '1');
    _category = BookCategories.forName(book?.category ?? 'Other').name;
    for (final controller in [
      _title,
      _author,
      _isbn,
      _description,
      _publisher,
      _year,
      _shelf,
      _copies,
    ]) {
      controller.addListener(_markDirty);
    }
  }

  void _markDirty() {
    if (!_dirty && mounted) setState(() => _dirty = true);
  }

  @override
  void dispose() {
    _title.dispose();
    _author.dispose();
    _isbn.dispose();
    _description.dispose();
    _publisher.dispose();
    _year.dispose();
    _shelf.dispose();
    _copies.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    final total = int.parse(_copies.text.trim());
    final existing = widget.book;
    final allocated = existing?.allocatedCopies ?? 0;
    if (total < allocated) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Total copies cannot be lower than $allocated allocated copies.',
          ),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    final provider = context.read<BookProvider>();
    if (existing == null && _isbn.text.trim().isNotEmpty) {
      try {
        final matches = await provider.findByIsbn(_isbn.text);
        if (!mounted) return;
        if (matches.isNotEmpty) {
          setState(() => _saving = false);
          final proceed = await _confirmDuplicate(matches.first);
          if (!proceed || !mounted) return;
          setState(() => _saving = true);
        }
      } catch (_) {
        if (!mounted) return;
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not check duplicate ISBNs. Try again when online.',
            ),
          ),
        );
        return;
      }
    }
    final metadata = existing ?? widget.importedBook;
    final book = BookModel(
      id: existing?.id ?? '',
      title: _title.text.trim(),
      author: _author.text.trim(),
      isbn: BookModel.normalizeIsbn(_isbn.text),
      category: _category,
      description: _description.text.trim(),
      publisher: _publisher.text.trim(),
      publicationYear: int.tryParse(_year.text.trim()),
      coverUrl: metadata?.coverUrl,
      openLibraryWorkId: metadata?.openLibraryWorkId,
      openLibraryEditionId: metadata?.openLibraryEditionId,
      metadataSource: metadata?.metadataSource ?? 'manual',
      shelfLocation: _shelf.text.trim(),
      totalCopies: total,
      availableCopies: existing == null ? total : total - allocated,
      isActive: existing?.isActive ?? true,
    );
    final error = await provider.save(book, isNew: existing == null);
    if (!mounted) return;
    if (error != null) {
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    setState(() {
      _saving = false;
      _dirty = false;
    });
    Navigator.pop(context, true);
  }

  Future<bool> _confirmDuplicate(BookModel match) async =>
      await AppNavigation.dialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('ISBN already in inventory'),
          content: Text(
            '“${match.title}” already uses ISBN ${match.isbn}. Review it before adding another copy or edition.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Continue anyway'),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final existing = widget.book;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || _saving || !_dirty) return;
        final discard = await AppNavigation.dialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Discard unsaved changes?'),
            content: const Text('Your book changes have not been saved.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Keep editing'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Discard'),
              ),
            ],
          ),
        );
        if (discard == true && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            existing == null
                ? widget.importedBook == null
                      ? 'Add book'
                      : 'Review imported book'
                : 'Edit book',
          ),
        ),
        body: SafeArea(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (widget.importedBook?.coverUrl != null) ...[
                  Center(
                    child: BookCoverPlaceholder(
                      book: widget.importedBook!,
                      height: 210,
                      width: 150,
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
                Text(
                  'Book information',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 16),
                _field(
                  _title,
                  'Book title',
                  validator: (v) => BookFormValidators.required(
                    v,
                    label: 'Title',
                    maxLength: 160,
                  ),
                ),
                _field(
                  _author,
                  'Author',
                  validator: (v) => BookFormValidators.required(
                    v,
                    label: 'Author',
                    maxLength: 120,
                  ),
                ),
                TextFormField(
                  controller: _isbn,
                  decoration: const InputDecoration(
                    labelText: 'ISBN (optional)',
                  ),
                  validator: (v) =>
                      BookFormValidators.optional(
                        v,
                        label: 'ISBN',
                        maxLength: 20,
                      ) ??
                      BookFormValidators.isbn(v),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: _category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: BookCategories.all
                      .map(
                        (c) => DropdownMenuItem(
                          value: c.name,
                          child: Text(c.name, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: _saving
                      ? null
                      : (value) {
                          if (value != null) {
                            setState(() {
                              _category = value;
                              _dirty = true;
                            });
                          }
                        },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _description,
                  minLines: 3,
                  maxLines: 5,
                  maxLength: 2000,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                _field(
                  _publisher,
                  'Publisher (optional)',
                  validator: (v) => BookFormValidators.optional(
                    v,
                    label: 'Publisher',
                    maxLength: 120,
                  ),
                ),
                _field(
                  _year,
                  'Publication year (optional)',
                  keyboardType: TextInputType.number,
                  validator: BookFormValidators.year,
                ),
                _field(
                  _shelf,
                  'Shelf location',
                  validator: (v) => BookFormValidators.required(
                    v,
                    label: 'Shelf location',
                    maxLength: 80,
                  ),
                ),
                _field(
                  _copies,
                  'Total copies',
                  keyboardType: TextInputType.number,
                  validator: BookFormValidators.copies,
                ),
                if (existing != null)
                  Card(
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        '${existing.allocatedCopies} copies are allocated. Available copies after this change: ${((int.tryParse(_copies.text) ?? 0) - existing.allocatedCopies).clamp(0, 100000)}.',
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(
                    _saving
                        ? 'Saving…'
                        : existing == null
                        ? 'Save book'
                        : 'Save changes',
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? Function(String?)? validator,
    TextInputType? keyboardType,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      validator: validator,
      decoration: InputDecoration(labelText: label),
    ),
  );
}
