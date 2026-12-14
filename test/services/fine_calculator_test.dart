import 'package:flutter_test/flutter_test.dart';
import 'package:smart_library/models/library_models.dart';
import 'package:smart_library/services/fine_calculator.dart';

void main() {
  const calculator = FineCalculator();
  final due = DateTime.utc(2026, 1, 1);
  FineAssessment calc(
    DateTime at, {
    int grace = 0,
    int rate = 10,
    bool enabled = true,
  }) => calculator.assess(
    dueAt: due,
    at: at,
    dailyRate: rate,
    graceDays: grace,
    enabled: enabled,
    currency: 'PKR',
  );

  test(
    'uses started 24-hour periods and never charges on or before deadline',
    () {
      expect(calc(due.subtract(const Duration(seconds: 1))).amount, 0);
      expect(calc(due).amount, 0);
      expect(calc(due.add(const Duration(seconds: 1))).amount, 10);
      expect(calc(due.add(const Duration(hours: 24))).amount, 10);
      expect(calc(due.add(const Duration(hours: 24, seconds: 1))).amount, 20);
      expect(calc(due.add(const Duration(days: 4, seconds: 1))).amount, 50);
    },
  );

  test('grace, disabled and configured rates are honored', () {
    expect(calc(due.add(const Duration(days: 2)), grace: 2).amount, 0);
    expect(
      calc(due.add(const Duration(days: 2, seconds: 1)), grace: 2).amount,
      10,
    );
    expect(calc(due.add(const Duration(days: 3)), enabled: false).amount, 0);
    expect(calc(due.add(const Duration(seconds: 1)), rate: 25).amount, 25);
  });

  test('returned loans stop accumulating at return time and legacy loans use defaults', () {
    final loan = IssuedBookModel(
      id: 'l',
      studentId: 's',
      bookId: 'b',
      status: 'returned',
      issuedAt: due.subtract(const Duration(days: 10)),
      dueAt: due,
      returnedAt: due.add(const Duration(seconds: 1)),
    );
    final assessment = calculator.assessLoan(
      loan,
      at: due.add(const Duration(days: 30)),
    );
    expect(assessment.amount, 10);
    expect(
      IssuedBookModel.fromMap('legacy', {
        'studentId': 's',
        'bookId': 'b',
        'dueAt': due,
      }).finePerDay,
      10,
    );
  });

  test('invalid policy and monetary overflow are rejected', () {
    expect(() => calc(due, rate: -1), throwsArgumentError);
    expect(
      () => calculator.assess(
        dueAt: due,
        at: due,
        dailyRate: 10,
        graceDays: 0,
        enabled: true,
        currency: 'US',
      ),
      throwsArgumentError,
    );
    final large = calculator.assess(
      dueAt: due,
      at: DateTime.utc(9000),
      dailyRate: 1000000,
      graceDays: 0,
      enabled: true,
      currency: 'PKR',
    );
    expect(large.amount, large.chargeableDays * 1000000);
  });
}
