import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:smart_library/models/user_model.dart';
import 'package:smart_library/providers/auth_provider.dart';
import 'package:smart_library/services/auth_service.dart';

void main() {
  late _FakeAuthRepository repository;
  late AuthProvider provider;

  setUp(() {
    repository = _FakeAuthRepository();
    provider = AuthProvider(service: repository);
  });
  tearDown(() {
    provider.dispose();
    repository.dispose();
  });

  test('restores a signed-out state and supports email sign-in', () async {
    await Future<void>.delayed(Duration.zero);
    expect(provider.isInitializing, isFalse);
    expect(provider.authUser, isNull);
    expect(await provider.signIn('student@example.edu', 'password123'), isTrue);
    expect(repository.lastEmail, 'student@example.edu');
  });

  test(
    'Google sign-in identity without a profile requires completion',
    () async {
      await repository.emitGoogleUser();
      await _settle();
      expect(provider.authUser?.isGoogleUser, isTrue);
      expect(provider.profileMissing, isTrue);
      expect(provider.profile, isNull);
    },
  );

  test(
    'new Google user completes a student profile without a password',
    () async {
      await repository.emitGoogleUser();
      await _settle();
      expect(
        await provider.completeStudentProfile(
          name: 'Google Student',
          registrationNumber: 'REG-10',
          department: 'Computing',
        ),
        isTrue,
      );
      expect(provider.profile?.role, 'student');
      expect(provider.profile?.isActive, isTrue);
      expect(provider.profileMissing, isFalse);
    },
  );

  test('existing admin profile and inactive status are retained', () async {
    repository.profileToLoad = _profile(role: 'admin', isActive: false);
    await repository.emitGoogleUser();
    await _settle();
    expect(provider.profile?.role, 'admin');
    expect(provider.profile?.isActive, isFalse);
    expect(repository.completeProfileCalls, 0);
  });

  test('profile completion errors are surfaced and allow retry', () async {
    await repository.emitGoogleUser();
    await _settle();
    repository.completeProfileError = const AuthOperationException(
      'Please retry.',
    );
    expect(
      await provider.completeStudentProfile(
        name: 'Google Student',
        registrationNumber: 'REG-10',
        department: 'Computing',
      ),
      isFalse,
    );
    expect(provider.errorMessage, 'Please retry.');
    repository.completeProfileError = null;
    expect(
      await provider.completeStudentProfile(
        name: 'Google Student',
        registrationNumber: 'REG-10',
        department: 'Computing',
      ),
      isTrue,
    );
  });

  test('failed Google authentication is shown without crashing', () async {
    repository.googleError = const GoogleSignInException(
      code: GoogleSignInExceptionCode.canceled,
    );
    expect(await provider.signInWithGoogle(), isFalse);
    expect(provider.errorMessage, 'Google sign-in was canceled.');
  });

  test('Google configuration errors are actionable', () async {
    repository.googleError = const GoogleSignInException(
      code: GoogleSignInExceptionCode.clientConfigurationError,
    );
    expect(await provider.signInWithGoogle(), isFalse);
    expect(
      provider.errorMessage,
      'Google sign-in is not configured correctly. Check the Firebase Android OAuth settings.',
    );
  });
}

Future<void> _settle() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

UserModel _profile({String role = 'student', bool isActive = true}) =>
    UserModel(
      uid: 'google-user',
      name: 'Google Student',
      email: 'student@example.edu',
      registrationNumber: 'REG-10',
      department: 'Computing',
      role: role,
      isActive: isActive,
    );

class _FakeAuthRepository implements AuthRepository {
  final _auth = StreamController<AuthIdentity?>.broadcast();
  String? lastEmail;
  UserModel? profileToLoad;
  Object? googleError;
  Object? completeProfileError;
  int completeProfileCalls = 0;

  @override
  AuthIdentity? get currentUser => null;
  @override
  Stream<AuthIdentity?> get authStateChanges =>
      Stream<AuthIdentity?>.multi((sink) {
        sink.add(null);
        final subscription = _auth.stream.listen(
          sink.add,
          onError: sink.addError,
          onDone: sink.close,
        );
        sink.onCancel = subscription.cancel;
      });
  @override
  Future<void> signIn({required String email, required String password}) async {
    lastEmail = email;
  }

  @override
  Future<void> signInWithGoogle() async {
    if (googleError != null) throw googleError!;
  }

  @override
  Future<UserModel> registerStudent({
    required String name,
    required String registrationNumber,
    required String department,
    required String email,
    required String password,
  }) async => _profile();
  @override
  Future<UserModel> completeStudentProfile({
    required String name,
    required String registrationNumber,
    required String department,
  }) async {
    completeProfileCalls++;
    if (completeProfileError != null) throw completeProfileError!;
    return _profile();
  }

  @override
  Future<UserModel?> loadProfile(String uid) async => profileToLoad;
  @override
  Stream<UserModel?> watchProfile(String uid) => Stream.value(profileToLoad);
  @override
  Future<void> sendPasswordReset(String email) async {}
  @override
  Future<void> signOut() async {}

  Future<void> emitGoogleUser() async {
    _auth.add(
      const AuthIdentity(
        uid: 'google-user',
        email: 'student@example.edu',
        displayName: 'Google Student',
        providerIds: ['google.com'],
      ),
    );
    await Future<void>.delayed(Duration.zero);
  }

  void dispose() => _auth.close();
}
