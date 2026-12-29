import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/book_model.dart';
import '../models/library_models.dart';
import '../models/user_model.dart';
import '../providers/borrowing_provider.dart';
import '../utils/app_theme.dart';
import 'book_widgets.dart';
import 'glass_surface.dart';

Future<bool?> showBorrowRequestConfirmation({
  required BuildContext context,
  required BookModel book,
  required UserModel student,
}) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  isDismissible: false,
  enableDrag: false,
  backgroundColor: Colors.transparent,
  sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : const AnimationStyle(
          duration: AppMotion.sheet,
          reverseDuration: AppMotion.sheet,
        ),
  builder: (_) => _BorrowRequestConfirmationSheet(book: book, student: student),
);

enum _ConfirmationState { ready, submitting, success, error }

class _BorrowRequestConfirmationSheet extends StatefulWidget {
  const _BorrowRequestConfirmationSheet({
    required this.book,
    required this.student,
  });
  final BookModel book;
  final UserModel student;

  @override
  State<_BorrowRequestConfirmationSheet> createState() =>
      _BorrowRequestConfirmationSheetState();
}

class _BorrowRequestConfirmationSheetState
    extends State<_BorrowRequestConfirmationSheet> {
  late Future<LibrarySettingsModel> _settings;
  _ConfirmationState _state = _ConfirmationState.ready;
  String? _error;

  @override
  void initState() {
    super.initState();
    _settings = context.read<BorrowingProvider>().settings();
  }

  void _reloadSettings() => setState(() {
    _error = null;
    _state = _ConfirmationState.ready;
    _settings = context.read<BorrowingProvider>().settings();
  });

  Future<void> _confirm() async {
    if (_state == _ConfirmationState.submitting ||
        _state == _ConfirmationState.success) {
      return;
    }
    setState(() {
      _state = _ConfirmationState.submitting;
      _error = null;
    });
    try {
      await context.read<BorrowingProvider>().createRequest(
        book: widget.book,
        student: widget.student,
      );
      if (!mounted) return;
      setState(() => _state = _ConfirmationState.success);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _state = _ConfirmationState.error;
        _error = _message(error);
      });
    }
  }

  String _message(Object error) {
    final message = error
        .toString()
        .replaceFirst('Bad state: ', '')
        .replaceFirst('StateError: ', '');
    return message.isEmpty
        ? 'The request could not be submitted. Please try again.'
        : message;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final maxHeight = MediaQuery.sizeOf(context).height * .9;
    return PopScope(
      canPop: _state != _ConfirmationState.submitting,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: GlassSurface(
          padding: EdgeInsets.zero,
          radius: 24,
          blur: 14,
          tint: dark ? AppTheme.darkSurface : AppTheme.surface,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 12, 22, 8),
                child: Column(
                  children: [
                    Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.outline,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Confirm borrowing request',
                            key: const ValueKey('borrow-confirmation-heading'),
                            style: theme.textTheme.titleLarge,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          onPressed: _state == _ConfirmationState.submitting
                              ? null
                              : () => Navigator.pop(context),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Flexible(
                child: FutureBuilder<LibrarySettingsModel>(
                  future: _settings,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return _PolicyLoadError(onRetry: _reloadSettings);
                    }
                    if (!snapshot.hasData) {
                      return const Padding(
                        padding: EdgeInsets.all(36),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    return _preview(context, snapshot.data!, reduceMotion);
                  },
                ),
              ),
              _splitActions(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _preview(
    BuildContext context,
    LibrarySettingsModel settings,
    bool reduceMotion,
  ) {
    final theme = Theme.of(context);
    final policy = <Widget>[
      _PolicyRow(
        icon: Icons.inventory_2_outlined,
        label: 'Catalog availability',
        value:
            '${widget.book.availableCopies} of ${widget.book.totalCopies} copies',
      ),
      _PolicyRow(
        icon: Icons.schedule_rounded,
        label: 'Loan duration',
        value: '${settings.loanDurationDays} days after approval',
      ),
      _PolicyRow(
        icon: Icons.library_books_outlined,
        label: 'Active-loan limit',
        value: 'Up to ${settings.maxActiveLoans} books',
      ),
      _PolicyRow(
        icon: Icons.verified_user_outlined,
        label: 'Approval',
        value: settings.adminApprovalRequired
            ? 'Librarian approval required'
            : 'Request reviewed by library staff',
      ),
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 4, 22, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BookCoverPlaceholder(book: widget.book, height: 138, width: 92),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.book.title,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'by ${widget.book.author}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppTheme.secondaryTextFor(context),
                      ),
                    ),
                    const SizedBox(height: 12),
                    AvailabilityBadge(
                      availableCopies: widget.book.availableCopies,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          ...policy,
          const SizedBox(height: 12),
          AnimatedSwitcher(
            duration: reduceMotion ? Duration.zero : AppMotion.selection,
            child: switch (_state) {
              _ConfirmationState.submitting => const _StatusMessage(
                key: ValueKey('submitting'),
                icon: Icons.sync_rounded,
                text: 'Sending your request securely…',
              ),
              _ConfirmationState.success => const _StatusMessage(
                key: ValueKey('success'),
                icon: Icons.check_circle_outline_rounded,
                text: 'Request sent. A librarian will review it.',
              ),
              _ConfirmationState.error => _ErrorMessage(
                key: const ValueKey('error'),
                message: _error ?? 'Please try again.',
              ),
              _ => const SizedBox.shrink(),
            },
          ),
          const SizedBox(height: 8),
          Text(
            'Availability, reservation holds and borrowing eligibility are checked again when you confirm. A loan period begins only after approval.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppTheme.secondaryTextFor(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _splitActions(BuildContext context) {
    final theme = Theme.of(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final running = _state == _ConfirmationState.submitting;
    final success = _state == _ConfirmationState.success;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
      child: FutureBuilder<LibrarySettingsModel>(
        future: _settings,
        builder: (context, snapshot) {
          final canConfirm = snapshot.hasData && !running && !success;
          return Semantics(
            container: true,
            label: 'Borrowing request actions',
            child: Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: .72,
                ),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              clipBehavior: Clip.antiAlias,
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 54,
                      child: TextButton.icon(
                        onPressed: running
                            ? null
                            : success
                            ? () => Navigator.pop(context, true)
                            : () => Navigator.pop(context, false),
                        icon: Icon(
                          success ? Icons.done_rounded : Icons.close_rounded,
                        ),
                        label: Text(success ? 'Done' : 'Cancel'),
                        style: TextButton.styleFrom(
                          shape: const RoundedRectangleBorder(),
                          foregroundColor: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                  AnimatedContainer(
                    duration: reduced ? Duration.zero : AppMotion.selection,
                    width: 1,
                    height: 32,
                    color: theme.colorScheme.outlineVariant,
                  ),
                  Expanded(
                    child: SizedBox(
                      height: 54,
                      child: FilledButton.icon(
                        onPressed: canConfirm ? _confirm : null,
                        icon: AnimatedSwitcher(
                          duration: reduced ? Duration.zero : AppMotion.button,
                          child: running
                              ? SizedBox(
                                  key: const ValueKey('progress'),
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: theme.colorScheme.onPrimary,
                                  ),
                                )
                              : Icon(
                                  success
                                      ? Icons.check_rounded
                                      : Icons.send_rounded,
                                  key: ValueKey(success ? 'done' : 'confirm'),
                                ),
                        ),
                        label: AnimatedSwitcher(
                          duration: reduced
                              ? Duration.zero
                              : AppMotion.selection,
                          child: Text(
                            running
                                ? 'Sending…'
                                : success
                                ? 'Confirmed'
                                : 'Confirm request',
                            key: ValueKey(_state),
                          ),
                        ),
                        style: FilledButton.styleFrom(
                          shape: const RoundedRectangleBorder(),
                          minimumSize: const Size(0, 54),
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
}

class _PolicyRow extends StatelessWidget {
  const _PolicyRow({
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Icon(icon, size: 19, color: AppTheme.goldFor(context)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppTheme.secondaryTextFor(context)),
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

class _StatusMessage extends StatelessWidget {
  const _StatusMessage({super.key, required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Row(
      children: [
        Icon(icon, color: AppTheme.successFor(context)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
    ),
  );
}

class _ErrorMessage extends StatelessWidget {
  const _ErrorMessage({super.key, required this.message});
  final String message;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.error_outline_rounded, color: AppTheme.errorFor(context)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            message,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppTheme.errorFor(context)),
          ),
        ),
      ],
    ),
  );
}

class _PolicyLoadError extends StatelessWidget {
  const _PolicyLoadError({required this.onRetry});
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.cloud_off_outlined, size: 32),
        const SizedBox(height: 8),
        const Text('Library policy could not be loaded.'),
        TextButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Try again'),
        ),
      ],
    ),
  );
}
