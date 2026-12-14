import 'dart:io';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_library/models/library_models.dart';
import 'package:smart_library/models/user_model.dart';
import 'package:smart_library/screens/admin/library_reports_screen.dart';
import 'package:smart_library/screens/admin/student_management_screen.dart';
import 'package:smart_library/services/csv_export_service.dart';
import 'package:smart_library/services/library_report_service.dart';
import 'package:smart_library/services/student_management_service.dart';

void main() {
  testWidgets(
    'student list searches loaded identity fields and opens details',
    (tester) async {
      final service = _Students();
      await tester.pumpWidget(
        MaterialApp(
          home: StudentManagementScreen(adminId: 'admin', service: service),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Amina Student'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'REG-42');
      expect(find.text('Amina Student'), findsOneWidget);
      await tester.tap(find.text('Amina Student'));
      await tester.pumpAndSettle();
      expect(find.text('Student details'), findsOneWidget);
      expect(find.textContaining('Active loans: 1'), findsOneWidget);
    },
  );

  testWidgets('student list stays within a narrow viewport at larger text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: StudentManagementScreen(adminId: 'admin', service: _Students()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Amina Student'), findsOneWidget);
    expect(find.text('Name'), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('department options failure does not hide loaded students', (
    tester,
  ) async {
    final service = _Students()..failDepartments = true;
    await tester.pumpWidget(
      MaterialApp(
        home: StudentManagementScreen(adminId: 'admin', service: service),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Amina Student'), findsOneWidget);
    expect(find.text('Students unavailable'), findsNothing);
    expect(service.lastActiveFilter, isNull);
    expect(service.lastSort, 'name');
  });

  testWidgets(
    'student status change requires confirmation and records reason',
    (tester) async {
      final service = _Students();
      await tester.pumpWidget(
        MaterialApp(
          home: StudentDetailsScreen(
            student: _student(),
            adminId: 'admin',
            service: service,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Deactivate'));
      await tester.pumpAndSettle();
      expect(service.statusChanges, 0);
      expect(find.text('Deactivate account'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Graduated');
      await tester.tap(find.text('Deactivate account'));
      await tester.pumpAndSettle();
      expect(service.statusChanges, 1);
      expect(service.lastActive, false);
      expect(service.lastReason, 'Graduated');
      expect(find.text('Inactive account'), findsOneWidget);
      await tester.tap(find.text('Activate'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Activate account'));
      await tester.pumpAndSettle();
      expect(service.lastActive, true);
      expect(find.text('Active account'), findsOneWidget);
    },
  );

  testWidgets('student detail status actions wrap on a narrow phone', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: StudentDetailsScreen(
          student: _student(),
          adminId: 'admin',
          service: _Students(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Deactivate'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'reports render real current totals, empty charts and query scopes',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: LibraryReportsScreen(reports: _Reports())),
      );
      await tester.pumpAndSettle();
      expect(find.text('Physical copies'), findsOneWidget);
      expect(find.text('7'), findsWidgets);
      await tester.scrollUntilVisible(
        find.textContaining('first 2 book records'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('first 2 book records'), findsOneWidget);
      await tester.drag(find.byType(ListView).first, const Offset(0, -1100));
      await tester.pumpAndSettle();
      expect(find.textContaining('no records'), findsWidgets);
    },
  );

  testWidgets('reports fit a narrow landscape layout at larger text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 400);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: LibraryReportsScreen(reports: _Reports()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Physical copies'), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  test(
    'CSV escapes quotes, commas, multiline Unicode and spreadsheet formulas',
    () {
      final csv = recordsToCsv(
        ['Student', 'Reference'],
        [
          ['Amina, "AJ"\nعلی', '=HYPERLINK("https://bad")'],
          ['Normal', -7],
        ],
        generatedAt: DateTime.utc(2026, 1, 2),
        filterLabel: 'All time',
      );
      expect(csv, startsWith('\uFEFF'));
      expect(csv, contains('"Amina, ""AJ""\nعلی"'));
      expect(csv, contains("'=HYPERLINK("));
      expect(csv, contains('"-7"'));
    },
  );

  test(
    'report ranges use local-day starts and exclusive next-day boundaries',
    () {
      final now = DateTime(2026, 6, 10, 18, 30);
      final today = ReportDateRange.forPeriod(ReportPeriod.today, now);
      expect(today.start, DateTime(2026, 6, 10));
      expect(today.endExclusive, DateTime(2026, 6, 11));
      expect(today.contains(DateTime(2026, 6, 10, 23, 59)), isTrue);
      expect(today.contains(DateTime(2026, 6, 11)), isFalse);
      final sevenDays = ReportDateRange.forPeriod(ReportPeriod.last7Days, now);
      expect(sevenDays.start, DateTime(2026, 6, 4));
    },
  );

  test('CSV export writes UTF-8 to a temporary file before sharing', () async {
    final adapter = _Share();
    await CsvExportService(
      shareAdapter: adapter,
      tempDirectory: () async => Directory.systemTemp,
    ).shareCsv(
      filename: 'smart_library_report.csv',
      contents: '\uFEFFنام,Value\nعلی,1',
    );
    expect(adapter.filename, 'smart_library_report.csv');
    expect(
      await File(adapter.path!).readAsBytes(),
      utf8.encode('\uFEFFنام,Value\nعلی,1'),
    );
    await File(adapter.path!).delete();
  });
}

UserModel _student({bool active = true}) => UserModel(
  uid: 's1',
  name: 'Amina Student',
  email: 'amina@example.edu',
  registrationNumber: 'REG-42',
  department: 'Computing',
  role: 'student',
  isActive: active,
  createdAt: DateTime(2022, 2, 3),
);

class _Students implements StudentManagementApi {
  int statusChanges = 0;
  bool? lastActive;
  String? lastReason;
  bool failDepartments = false;
  bool? lastActiveFilter;
  String? lastDepartmentFilter;
  String? lastSort;
  @override
  Future<StudentPage> firstPage({
    String? department,
    bool? active,
    String sortBy = 'name',
    bool descending = false,
    int pageSize = 40,
  }) async {
    lastActiveFilter = active;
    lastDepartmentFilter = department;
    lastSort = sortBy;
    return StudentPage(students: [_student()], cursor: null, hasMore: false);
  }

  @override
  Future<StudentPage> nextPage({
    required dynamic cursor,
    String? department,
    bool? active,
    String sortBy = 'name',
    bool descending = false,
    int pageSize = 40,
  }) async => const StudentPage(students: [], cursor: null, hasMore: false);
  @override
  Future<List<String>> departments() async {
    if (failDepartments) throw StateError('department query failed');
    return ['Computing'];
  }

  @override
  Future<StudentDetailsBundle> details(String uid) async =>
      StudentDetailsBundle(
        loans: [
          IssuedBookModel(
            id: 'l1',
            studentId: uid,
            bookId: 'b1',
            status: 'active',
            issuedAt: DateTime(2026),
            dueAt: DateTime(2026).add(const Duration(days: 4)),
            bookTitle: 'Algebra',
          ),
        ],
        requests: const [],
        reservations: const [],
        extensions: const [],
        fines: const [],
      );
  @override
  Future<void> setStudentActive({
    required String studentId,
    required bool active,
    required String adminId,
    String? reason,
  }) async {
    statusChanges++;
    lastActive = active;
    lastReason = reason;
  }

  @override
  Future<void> resolveInactiveActivity(
    String studentId,
    String adminId,
  ) async {}
}

class _Reports implements LibraryReportRepository {
  @override
  Future<LibraryReportSnapshot> load() async => LibraryReportSnapshot(
    books: const ReportCollection(
      rows: [
        {
          'title': 'Algebra',
          'category': 'Mathematics',
          'isActive': true,
          'totalCopies': 5,
          'availableCopies': 3,
          '_documentId': 'b1',
        },
        {
          'title': 'Calculus',
          'category': 'Mathematics',
          'isActive': true,
          'totalCopies': 2,
          'availableCopies': 1,
          '_documentId': 'b2',
        },
      ],
      complete: false,
      cap: 2,
    ),
    students: const ReportCollection(rows: [], complete: true, cap: 2),
    loans: const ReportCollection(rows: [], complete: true, cap: 2),
    requests: const ReportCollection(rows: [], complete: true, cap: 2),
    reservations: const ReportCollection(rows: [], complete: true, cap: 2),
    extensions: const ReportCollection(rows: [], complete: true, cap: 2),
    fines: const ReportCollection(rows: [], complete: true, cap: 2),
    queues: const ReportCollection(rows: [], complete: true, cap: 2),
    generatedAt: DateTime(2026, 1, 2),
  );
}

class _Share implements CsvShareAdapter {
  String? path, filename;
  @override
  Future<void> share(String path, String filename) async {
    this.path = path;
    this.filename = filename;
  }
}
