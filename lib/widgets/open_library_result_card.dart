import 'package:flutter/material.dart';

import '../models/open_library_book.dart';
import '../utils/book_categories.dart';
import 'book_widgets.dart';

class OpenLibraryResultCard extends StatelessWidget {
  const OpenLibraryResultCard({
    super.key,
    required this.book,
    required this.onTap,
  });
  final OpenLibraryBook book;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final category = BookCategories.forName('Other');
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BookCoverImage(
                coverUrl: book.coverUrl,
                category: 'Other',
                title: book.title,
                author: book.authorLabel,
                fallbackIcon: category.icon,
                fallbackColor: BookCategories.colorFor(context, category.name),
                height: 116,
                width: 82,
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      book.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      book.authorLabel,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (book.publicationYear != null) ...[
                      const SizedBox(height: 7),
                      Text(
                        'Published ${book.publicationYear}',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                    if (book.primaryIsbn.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'ISBN ${book.primaryIsbn}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                    const SizedBox(height: 8),
                    Text(
                      'Open Library · select to review',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}
