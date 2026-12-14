import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:smart_library/models/library_models.dart';
import 'package:smart_library/models/user_model.dart';
import 'package:smart_library/providers/borrowing_provider.dart';
import 'package:smart_library/screens/admin/fine_management_screen.dart';
import 'package:smart_library/screens/student/my_fines_screen.dart';

import '../support/fake_borrowing_services.dart';

void main() {
  late FakeBorrowingService borrowing;
  late FakeReservationService reservations;
  late FakeExtensionService extensions;
  late FakeFineService fines;
  late BorrowingProvider provider;
  const student = UserModel(
    uid: 's1',
    name: 'Student One',
    email: 's1@example.edu',
    registrationNumber: 'R1',
    department: 'CS',
    role: 'student',
    isActive: true,
  );
  final now = DateTime.utc(2026, 1, 10);
  FineModel fine(String id, String status) => FineModel(
    id: id,
    loanId: 'loan-$id',
    studentId: 's1',
    bookId: 'b1',
    bookTitle: 'Test Book',
    studentName: student.name,
    effectiveDueAt: now.subtract(const Duration(days: 3)),
    returnedAt: now.subtract(const Duration(days: 1)),
    chargeableOverdueDays: 2,
    dailyFineRate: 10,
    amount: 20,
    currency: 'PKR',
    status: status,
    assessedAt: now,
  );

  setUp(() {
    borrowing = FakeBorrowingService();
    reservations = FakeReservationService();
    extensions = FakeExtensionService();
    fines = FakeFineService();
    provider = BorrowingProvider(
      service: borrowing,
      reservations: reservations,
      extensions: extensions,
      fineService: fines,
    );
  });
  tearDown(() async {
    provider.dispose();
    await borrowing.dispose();
    await reservations.dispose();
    await extensions.dispose();
    await fines.values.dispose();
    for (final value in fines.balances.values) {
      await value.dispose();
    }
  });

  testWidgets(
    'My Fines separates estimated, finalized unpaid and paid records',
    (tester) async {
      fines.values.emit([fine('unpaid', 'unpaid'), fine('paid', 'paid')]);
      fines.balanceFor('s1').emit({'PKR': 20});
      borrowing.loans.emit([
        IssuedBookModel(
          id: 'active',
          studentId: 's1',
          bookId: 'b1',
          status: 'active',
          issuedAt: now.subtract(const Duration(days: 15)),
          dueAt: now.subtract(const Duration(seconds: 1)),
          bookTitle: 'Active Book',
        ),
      ]);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: const MaterialApp(home: MyFinesScreen(profile: student)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Estimated on active loans'), findsOneWidget);
      expect(find.text('Outstanding finalized fines'), findsOneWidget);
      expect(find.text('Paid history'), findsOneWidget);
      expect(find.text('Finalized unpaid balance'), findsOneWidget);
      expect(find.text('20 PKR'), findsWidgets);
      expect(find.text('Active Book'), findsOneWidget);
    },
  );

  testWidgets('admin payment requires confirmation before recording', (
    tester,
  ) async {
    fines.values.emit([fine('unpaid', 'unpaid')]);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(home: FineManagementScreen(adminId: 'admin')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark paid'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Confirm receipt of 20 PKR'), findsOneWidget);
    expect(fines.payments, 0);
    await tester.tap(find.text('Confirm received'));
    await tester.pumpAndSettle();
    expect(fines.payments, 1);
    expect(find.text('Payment recorded.'), findsOneWidget);
  });
}
