import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/borrowing_provider.dart';

import '../../models/book_model.dart';
import '../../utils/app_navigation.dart';
import '../../utils/app_theme.dart';
import '../../widgets/book_widgets.dart';
import '../../widgets/borrow_request_confirmation_sheet.dart';

class BookDetailsScreen extends StatelessWidget {
  const BookDetailsScreen({super.key, required this.book, this.heroTag});
  final BookModel book;
  final String? heroTag;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Book details', key: ValueKey('book-details-heading')),
    ),
    bottomNavigationBar: LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth >= 700
          ? const SizedBox.shrink()
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: _RequestBookButton(book: book),
              ),
            ),
    ),
    body: LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 700;
        final content = wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 8, right: 28),
                    child: BookCoverPlaceholder(
                      book: book,
                      height: 330,
                      width: 235,
                      heroTag: heroTag,
                    ),
                  ),
                  Expanded(
                    child: _BookInformation(book: book, showAction: true),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: BookCoverPlaceholder(
                      book: book,
                      height: 250,
                      width: 180,
                      heroTag: heroTag,
                    ),
                  ),
                  const SizedBox(height: 22),
                  _BookInformation(book: book, showAction: false),
                ],
              );
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(wide ? 32 : 18, 18, wide ? 32 : 18, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 940),
              child: content,
            ),
          ),
        );
      },
    ),
  );
}

class _BookInformation extends StatelessWidget {
  const _BookInformation({required this.book, required this.showAction});
  final BookModel book;
  final bool showAction;

  @override
  Widget build(BuildContext context) {
    final details = <(String, String, IconData)>[
      if (book.isbn.isNotEmpty) ('ISBN', book.isbn, Icons.numbers_rounded),
      if (book.publisher.isNotEmpty)
        ('Publisher', book.publisher, Icons.business_outlined),
      if (book.publicationYear != null)
        ('Published', '${book.publicationYear}', Icons.calendar_today_outlined),
      if (book.shelfLocation.trim().isNotEmpty)
        ('Shelf location', book.shelfLocation, Icons.location_on_outlined),
      ('Total copies', '${book.totalCopies}', Icons.inventory_2_outlined),
      ('Available copies', '${book.availableCopies}', Icons.menu_book_outlined),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(book.title, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 5),
        Text(
          'by ${book.author}',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: AppTheme.secondaryTextFor(context),
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Chip(
              avatar: const Icon(Icons.auto_stories_outlined, size: 16),
              label: Text(book.category),
            ),
            AvailabilityBadge(availableCopies: book.availableCopies),
          ],
        ),
        const SizedBox(height: 19),
        if (book.description.trim().isNotEmpty) ...[
          Text(
            'About this book',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          _ExpandableDescription(description: book.description),
          const SizedBox(height: 20),
        ],
        Text(
          'Book information',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 9),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                for (var index = 0; index < details.length; index++) ...[
                  _DetailRow(
                    label: details[index].$1,
                    value: details[index].$2,
                    icon: details[index].$3,
                  ),
                  if (index != details.length - 1) const Divider(height: 1),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 19),
        if (showAction) _RequestBookButton(book: book),
      ],
    );
  }
}

class _ExpandableDescription extends StatefulWidget {
  const _ExpandableDescription({required this.description});
  final String description;

  @override
  State<_ExpandableDescription> createState() => _ExpandableDescriptionState();
}

class _ExpandableDescriptionState extends State<_ExpandableDescription> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedSize(
          duration: reduced ? Duration.zero : AppMotion.selection,
          curve: Curves.easeInOut,
          alignment: Alignment.topLeft,
          child: Text(
            widget.description,
            maxLines: _expanded ? null : 4,
            overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppTheme.secondaryTextFor(context),
              height: 1.55,
            ),
          ),
        ),
        if (widget.description.length > 220)
          TextButton(
            onPressed: () => setState(() => _expanded = !_expanded),
            child: Text(_expanded ? 'Show less' : 'Read full description'),
          ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    required this.icon,
  });
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        Icon(icon, color: Theme.of(context).colorScheme.primary, size: 19),
        const SizedBox(width: 11),
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppTheme.secondaryTextFor(context)),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppTheme.primaryTextFor(context),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

class _RequestBookButton extends StatefulWidget {
  const _RequestBookButton({required this.book});
  final BookModel book;
  @override
  State<_RequestBookButton> createState() => _RequestBookButtonState();
}

class _RequestBookButtonState extends State<_RequestBookButton> {
  bool busy = false;
  bool openingConfirmation = false;
  @override
  Widget build(BuildContext context) {
    final profile = context.watch<AuthProvider?>()?.profile;
    final eligible =
        profile?.isActive == true &&
        profile?.isAdmin == false &&
        widget.book.isActive;
    final available = widget.book.isAvailable && eligible;
    final reserve = widget.book.availableCopies == 0 && eligible;
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: busy || openingConfirmation
            ? null
            : available
            ? _request
            : reserve
            ? _reserve
            : null,
        icon: busy || openingConfirmation
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.bookmark_add_outlined),
        label: Text(
          busy
              ? 'Submitting…'
              : openingConfirmation
              ? 'Preparing…'
              : widget.book.availableCopies == 0
              ? reserve
                    ? 'Reserve book'
                    : 'Currently unavailable'
              : 'Request book',
        ),
      ),
    );
  }

  Future<void> _reserve() async {
    final profile = context.read<AuthProvider?>()?.profile;
    if (profile == null) return;
    final confirm = await AppNavigation.dialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Reserve this book?'),
        content: Text(
          'Join the first-come-first-served queue for “${widget.book.title}”. You will get a limited claim window when a copy is ready.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Reserve'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final elapsed = Stopwatch()..start();
    setState(() => busy = true);
    try {
      await context.read<BorrowingProvider>().reserve(
        book: widget.book,
        student: profile,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Reservation added to the queue.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Bad state: ', ''))),
        );
      }
    } finally {
      if (kDebugMode) {
        debugPrint(
          '[borrowing-ui] reserve elapsedMs=${elapsed.elapsedMilliseconds}',
        );
      }
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _request() async {
    final profile = context.read<AuthProvider?>()?.profile;
    if (profile == null || openingConfirmation || busy) return;
    setState(() => openingConfirmation = true);
    try {
      final sent = await showBorrowRequestConfirmation(
        context: context,
        book: widget.book,
        student: profile,
      );
      if (sent == true && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Request sent. It will not reserve a copy until approved.',
              key: ValueKey('borrow-request-success-message'),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Bad state: ', ''))),
        );
      }
    }
    if (mounted) setState(() => openingConfirmation = false);
  }
}
