import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../models/user_model.dart';

abstract interface class AuthRepository {
  AuthIdentity? get currentUser;
  Stream<AuthIdentity?> get authStateChanges;
  Future<void> signIn({required String email, required String password});
  Future<void> signInWithGoogle();
  Future<UserModel> registerStudent({
    required String name,
    required String registrationNumber,
    required String department,
    required String email,
    required String password,
  });
  Future<UserModel> completeStudentProfile({
    required String name,
    required String registrationNumber,
    required String department,
  });
  Future<UserModel?> loadProfile(String uid);
  Stream<UserModel?> watchProfile(String uid);
  Future<void> sendPasswordReset(String email);
  Future<void> signOut();
}

class AuthIdentity {
  const AuthIdentity({
    required this.uid,
    required this.email,
    this.displayName,
    this.photoUrl,
    this.providerIds = const [],
  });

  final String uid;
  final String email;
  final String? displayName;
  final String? photoUrl;
  final List<String> providerIds;

  bool get isGoogleUser => providerIds.contains('google.com');
}

class AuthService implements AuthRepository {
  AuthService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    GoogleSignIn? googleSignIn,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance,
       _googleSignIn = googleSignIn ?? GoogleSignIn.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final GoogleSignIn _googleSignIn;
  Future<void>? _googleInitialization;

  @override
  AuthIdentity? get currentUser => _toIdentity(_auth.currentUser);
  @override
  Stream<AuthIdentity?> get authStateChanges =>
      _auth.authStateChanges().map(_toIdentity);

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');

  @override
  Future<void> signIn({required String email, required String password}) async {
    await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  @override
  Future<void> signInWithGoogle() async {
    await _ensureGoogleSignInInitialized();
    final googleAccount = await _googleSignIn.authenticate();
    final idToken = googleAccount.authentication.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw const AuthOperationException(
        'Google did not return an authentication token. Please try again.',
      );
    }

    final credential = GoogleAuthProvider.credential(idToken: idToken);
    await _auth.signInWithCredential(credential);
  }

  @override
  Future<UserModel> registerStudent({
    required String name,
    required String registrationNumber,
    required String department,
    required String email,
    required String password,
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = credential.user;
    if (user == null) {
      throw const AuthOperationException(
        'Your account could not be created. Please try again.',
      );
    }

    final profileReference = _users.doc(user.uid);
    final existing = await profileReference.get();
    if (existing.exists && existing.data() != null) {
      return UserModel.fromMap(user.uid, existing.data()!);
    }
    final profile = UserModel(
      uid: user.uid,
      name: name.trim(),
      email: user.email ?? email.trim(),
      registrationNumber: registrationNumber.trim(),
      department: department.trim(),
      role: 'student',
      isActive: true,
    );

    try {
      await _users.doc(user.uid).set(profile.toFirestore());
    } on FirebaseException catch (error) {
      throw ProfileSetupException(profile, messageForFirebaseCode(error.code));
    }
    return profile;
  }

  @override
  Future<UserModel> completeStudentProfile({
    required String name,
    required String registrationNumber,
    required String department,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthOperationException(
        'Your session expired. Please sign in again.',
      );
    }
    final profileReference = _users.doc(user.uid);
    final existing = await profileReference.get();
    if (existing.exists && existing.data() != null) {
      return UserModel.fromMap(user.uid, existing.data()!);
    }
    final profile = UserModel(
      uid: user.uid,
      name: name.trim(),
      email: user.email ?? '',
      registrationNumber: registrationNumber.trim(),
      department: department.trim(),
      role: 'student',
      isActive: true,
    );
    try {
      await profileReference.set(profile.toFirestore());
    } on FirebaseException catch (error) {
      // A profile can be created concurrently on another device. Preserve the
      // first profile and let the Firestore rules reject other writes.
      if (error.code == 'permission-denied') {
        final created = await profileReference.get();
        if (created.exists && created.data() != null) {
          return UserModel.fromMap(user.uid, created.data()!);
        }
      }
      throw ProfileSetupException(profile, messageForFirebaseCode(error.code));
    }
    return profile;
  }

  @override
  Future<UserModel?> loadProfile(String uid) async {
    final snapshot = await _users.doc(uid).get();
    if (!snapshot.exists || snapshot.data() == null) return null;
    return UserModel.fromMap(uid, snapshot.data()!);
  }

  @override
  Stream<UserModel?> watchProfile(String uid) => _users
      .doc(uid)
      .snapshots()
      .map(
        (snapshot) => snapshot.exists && snapshot.data() != null
            ? UserModel.fromMap(uid, snapshot.data()!)
            : null,
      );

  @override
  Future<void> sendPasswordReset(String email) async {
    await _auth.sendPasswordResetEmail(email: email.trim());
  }

  @override
  Future<void> signOut() async {
    Object? googleSignOutError;
    try {
      await _ensureGoogleSignInInitialized();
      await _googleSignIn.signOut();
    } catch (error) {
      googleSignOutError = error;
    }

    await _auth.signOut();
    if (googleSignOutError != null) {
      throw const AuthOperationException(
        'You are signed out of Smart Library, but Google sign-out did not finish. Reopen the app and try again.',
      );
    }
  }

  Future<void> _ensureGoogleSignInInitialized() =>
      _googleInitialization ??= _googleSignIn.initialize();

  static AuthIdentity? _toIdentity(User? user) {
    if (user == null) return null;
    return AuthIdentity(
      uid: user.uid,
      email: user.email ?? '',
      displayName: user.displayName,
      photoUrl: user.photoURL,
      providerIds: user.providerData
          .map((provider) => provider.providerId)
          .toList(),
    );
  }

  static String messageForFirebaseCode(String code) => switch (code) {
    'invalid-email' => 'Enter a valid email address.',
    'user-not-found' ||
    'invalid-credential' ||
    'wrong-password' => 'The email or password is incorrect.',
    'email-already-in-use' =>
      'An account already exists for this email. Try signing in.',
    'account-exists-with-different-credential' || 'credential-already-in-use' => 'This email is already associated with another sign-in method. Sign in with that method first; accounts are not linked automatically.',
    'weak-password' => 'Choose a stronger password with at least 8 characters.',
    'too-many-requests' =>
      'Too many attempts. Please wait a little and try again.',
    'network-request-failed' || 'unavailable' =>
      'Could not connect. Check your internet connection and try again.',
    'permission-denied' => 'Your profile could not be saved because access was denied. Check your Firestore rules.',
    _ => 'Something went wrong. Please try again.',
  };
}

class ProfileSetupException implements Exception {
  const ProfileSetupException(this.profile, this.message);

  final UserModel profile;
  final String message;
}

class AuthOperationException implements Exception {
  const AuthOperationException(this.message);

  final String message;
}
