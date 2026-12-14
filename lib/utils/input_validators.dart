abstract final class InputValidators {
  static String? requiredText(
    String? value, {
    String label = 'This field',
    int minLength = 1,
    int? maxLength,
  }) {
    if (value == null || value.trim().isEmpty) return '$label is required.';
    if (value.trim().length < minLength) {
      return '$label must be at least $minLength characters.';
    }
    if (maxLength != null && value.trim().length > maxLength) {
      return '$label must be no longer than $maxLength characters.';
    }
    return null;
  }

  static String? email(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Email is required.';
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  static String? password(String? value) {
    if (value == null || value.isEmpty) return 'Password is required.';
    if (value.length < 8) return 'Use at least 8 characters.';
    return null;
  }
}
