import '../models/library_models.dart';

const int _microsecondsPerDay = Duration.microsecondsPerDay;
const int maxFinePerDay = 1000000;

class FineAssessment {
  const FineAssessment({
    required this.chargeableDays,
    required this.dailyRate,
    required this.amount,
    required this.currency,
  });

  final int chargeableDays;
  final int dailyRate;
  final int amount;
  final String currency;
  bool get isChargeable => amount > 0;
}

class FineCalculator {
  const FineCalculator();

  FineAssessment assessLoan(IssuedBookModel loan, {required DateTime at}) =>
      assess(
        dueAt: loan.dueAt,
        returnedAt: loan.status == 'returned' ? loan.returnedAt : null,
        at: at,
        dailyRate: loan.finePerDay,
        graceDays: loan.fineGraceDays,
        enabled: loan.finesEnabled,
        currency: loan.fineCurrency,
      );

  FineAssessment assess({
    required DateTime? dueAt,
    DateTime? returnedAt,
    required DateTime at,
    required int dailyRate,
    required int graceDays,
    required bool enabled,
    required String currency,
  }) {
    if (dailyRate < 0 ||
        dailyRate > maxFinePerDay ||
        graceDays < 0 ||
        graceDays > 365) {
      throw ArgumentError('Fine policy is outside its supported bounds.');
    }
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
      throw ArgumentError.value(
        currency,
        'currency',
        'Expected an ISO currency code.',
      );
    }
    final endAt = returnedAt ?? at;
    if (dueAt == null || !enabled || dailyRate == 0 || !endAt.isAfter(dueAt)) {
      return FineAssessment(
        chargeableDays: 0,
        dailyRate: dailyRate,
        amount: 0,
        currency: currency,
      );
    }
    final graceEndsAt = dueAt.add(Duration(days: graceDays));
    final overdueMicros = endAt.difference(graceEndsAt).inMicroseconds;
    if (overdueMicros <= 0) {
      return FineAssessment(
        chargeableDays: 0,
        dailyRate: dailyRate,
        amount: 0,
        currency: currency,
      );
    }
    final days =
        (overdueMicros + _microsecondsPerDay - 1) ~/ _microsecondsPerDay;
    final amount = days * dailyRate;
    if (amount > 9000000000000000) {
      throw StateError('Calculated fine exceeds the supported monetary range.');
    }
    return FineAssessment(
      chargeableDays: days,
      dailyRate: dailyRate,
      amount: amount,
      currency: currency,
    );
  }
}
