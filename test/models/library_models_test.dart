import 'package:flutter_test/flutter_test.dart';
import 'package:smart_library/models/library_models.dart';

void main() {
  group('IssuedBookModel overdue calculation', () {
    final due = DateTime.utc(2026, 12, 23);
    IssuedBookModel loan(String status) => IssuedBookModel(
      id: 'loan',
      studentId: 'student',
      bookId: 'book',
      status: status,
      issuedAt: DateTime.utc(2026, 12, 9),
      dueAt: due,
    );

    test('active loan is overdue after due date', () {
      expect(loan('active').isOverdueAt(DateTime.utc(2026, 12, 24)), isTrue);
    });
    test('active loan is not overdue before due date', () {
      expect(loan('active').isOverdueAt(DateTime.utc(2026, 12, 22)), isFalse);
    });
    test('returned loan is not overdue', () {
      expect(loan('returned').isOverdueAt(DateTime.utc(2026, 12, 24)), isFalse);
    });
  });
}
