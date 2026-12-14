abstract final class IsbnUtils {
  static String normalize(String value) =>
      value.replaceAll(RegExp(r'[-\s]'), '').toUpperCase();

  static bool isValid(String input) {
    final isbn = normalize(input);
    if (RegExp(r'^\d{13}$').hasMatch(isbn)) {
      final sum = List.generate(
        12,
        (i) => int.parse(isbn[i]) * (i.isEven ? 1 : 3),
      ).reduce((a, b) => a + b);
      return (10 - sum % 10) % 10 == int.parse(isbn[12]);
    }
    if (RegExp(r'^\d{9}[\dX]$').hasMatch(isbn)) {
      final sum = List.generate(
        10,
        (i) => (10 - i) * (isbn[i] == 'X' ? 10 : int.parse(isbn[i])),
      ).reduce((a, b) => a + b);
      return sum % 11 == 0;
    }
    return false;
  }
}
