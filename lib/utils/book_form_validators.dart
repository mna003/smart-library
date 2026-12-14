import 'isbn_utils.dart';

abstract final class BookFormValidators {
  static String? required(
    String? value, {
    required String label,
    int maxLength = 120,
  }) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) {
      return '$label is required.';
    }
    if (text.length > maxLength) {
      return '$label must be $maxLength characters or fewer.';
    }
    return null;
  }

  static String? optional(
    String? value, {
    required String label,
    int maxLength = 500,
  }) => (value?.trim().length ?? 0) > maxLength
      ? '$label must be $maxLength characters or fewer.'
      : null;

  static String? isbn(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    return IsbnUtils.isValid(value)
        ? null
        : 'Enter a valid ISBN-10 or ISBN-13.';
  }

  static String? year(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final year = int.tryParse(value.trim());
    if (year == null || year < 1000 || year > DateTime.now().year + 1) {
      return 'Enter a valid publication year.';
    }
    return null;
  }

  static String? copies(String? value) {
    final count = int.tryParse(value?.trim() ?? '');
    if (count == null || count < 0 || count > 100000) {
      return 'Enter a whole number from 0 to 100000.';
    }
    return null;
  }
}
