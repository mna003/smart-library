import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:smart_library/providers/borrowing_provider.dart';
import 'package:smart_library/models/book_model.dart';
import 'package:smart_library/models/user_model.dart';
import 'package:smart_library/providers/auth_provider.dart';
import 'package:smart_library/providers/book_provider.dart';
import 'package:smart_library/screens/auth/auth_gate.dart';
import 'package:smart_library/services/book_service.dart';
import 'package:smart_library/services/auth_service.dart';

import '../support/fake_borrowing_services.dart';

void main() {
  testWidgets('routes existing administrator to admin dashboard', (
    tester,
  ) async {
    final repo = _GateRepository(_user(role: 'admin'));
    final provider = AuthProvider(service: repo);
    await tester.pumpWidget(_app(provider));
    repo.authenticate();
    await tester.pumpAndSettle();

    expect(find.text('Requests'), findsOneWidget);
    expect(find.text('Good morning, Librarian'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    provider.dispose();
    await repo.dispose();
  });

  testWidgets('blocks an inactive existing account', (tester) async {
    final repo = _GateRepository(_user(isActive: false));
    final provider = AuthProvider(service: repo);
    await tester.pumpWidget(_app(provider));
    repo.authenticate();
    await tester.pumpAndSettle();

    expect(find.text('Account access paused'), findsOneWidget);
    expect(find.text('Good day, Librarian'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    provider.dispose();
    await repo.dispose();
  });

  testWidgets(
    'moves an authenticated session to disabled screen when profile deactivates',
    (tester) async {
      final repo = _GateRepository(_user());
      final provider = AuthProvider(service: repo);
      await tester.pumpWidget(_app(provider));
      repo.authenticate();
      await tester.pumpAndSettle();
      expect(find.text('Welcome, Test'), findsOneWidget);
      repo.deactivate();
      await tester.pumpAndSettle();
      expect(find.text('Account access paused'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      provider.dispose();
      await repo.dispose();
    },
  );

  testWidgets(
    'resumes profile completion for a signed-in user without a profile',
    (tester) async {
      final repo = _GateRepository(null);
      final provider = AuthProvider(service: repo);
      await tester.pumpWidget(_app(provider));
      repo.authenticate();
      await tester.pumpAndSettle();

      expect(find.text('Complete your profile'), findsOneWidget);
      expect(find.text('student@example.edu'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      provider.dispose();
      await repo.dispose();
    },
  );
}

Widget _app(AuthProvider provider) => MultiProvider(
  providers: [
    ChangeNotifierProvider<AuthProvider>.value(value: provider),
    ChangeNotifierProvider(
      create: (_) => BookProvider(service: _FakeBookRepository()),
    ),
    ChangeNotifierProvider(
      create: (_) => BorrowingProvider(
        service: FakeBorrowingService(),
        reservations: FakeReservationService(),
        extensions: FakeExtensionService(),
        fineService: FakeFineService(),
      ),
    ),
  ],
  child: const MaterialApp(home: AuthGate()),
);

UserModel _user({String role = 'student', bool isActive = true}) => UserModel(
  uid: 'test-user',
  name: role == 'admin' ? 'Librarian' : 'Test Student',
  email: 'student@example.edu',
  registrationNumber: 'REG-1',
  department: 'Computing',
  role: role,
  isActive: isActive,
);

class _GateRepository implements AuthRepository {
  _GateRepository(this.profile);

  UserModel? profile;
  final _controller = StreamController<AuthIdentity?>.broadcast();
  final _profiles = StreamController<UserModel?>.broadcast();

  @override
  AuthIdentity? get currentUser => null;
  @override
  Stream<AuthIdentity?> get authStateChanges =>
      Stream<AuthIdentity?>.multi((sink) {
        sink.add(null);
        final subscription = _controller.stream.listen(
          sink.add,
          onError: sink.addError,
        );
        sink.onCancel = subscription.cancel;
      });
  void authenticate() => _controller.add(
    const AuthIdentity(
      uid: 'test-user',
      email: 'student@example.edu',
      displayName: 'Librarian',
      providerIds: ['google.com'],
    ),
  );
  @override
  Future<UserModel?> loadProfile(String uid) async => profile;
  @override
  Stream<UserModel?> watchProfile(String uid) =>
      Stream<UserModel?>.multi((sink) {
        sink.add(profile);
        final subscription = _profiles.stream.listen(sink.add);
        sink.onCancel = subscription.cancel;
      });
  void deactivate() {
    profile = _user(isActive: false);
    _profiles.add(profile);
  }

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {}
  @override
  Future<void> signInWithGoogle() async {}
  @override
  Future<UserModel> registerStudent({
    required String name,
    required String registrationNumber,
    required String department,
    required String email,
    required String password,
  }) async => _user();
  @override
  Future<UserModel> completeStudentProfile({
    required String name,
    required String registrationNumber,
    required String department,
  }) async => _user();
  @override
  Future<void> sendPasswordReset(String email) async {}
  @override
  Future<void> signOut() async {}
  Future<void> dispose() async {
    await _controller.close();
    await _profiles.close();
  }
}

class _FakeBookRepository implements BookRepository {
  @override
  Stream<BookPage> streamBooks({required bool includeArchived}) => Stream.value(
    const BookPage(books: [], lastDocument: null, hasMore: false),
  );
  @override
  Future<BookPage> fetchMore({
    required bool includeArchived,
    DocumentSnapshot? after,
  }) async => const BookPage(books: [], lastDocument: null, hasMore: false);
  @override
  Future<BookModel?> fetchBook(String id) async => null;
  @override
  Future<List<BookModel>> findByIsbn(String isbn) async => const [];
  @override
  Future<String> createBook(BookModel book) async => 'book-id';
  @override
  Future<void> updateBook(BookModel book) async {}
  @override
  Future<void> setActive(String id, bool active) async {}
}
