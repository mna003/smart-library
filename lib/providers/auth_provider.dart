import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../models/user_model.dart';
import '../services/auth_service.dart';

class AuthProvider extends ChangeNotifier {
  AuthProvider({AuthRepository? service})
    : _service = service ?? AuthService() {
    _subscription = _service.authStateChanges.listen(
      _handleAuthState,
      onError: _handleAuthError,
    );
  }

  final AuthRepository _service;
  late final StreamSubscription<AuthIdentity?> _subscription;
  StreamSubscription<UserModel?>? _profileSubscription;
  AuthIdentity? _authUser;
  UserModel? _profile;
  bool _isInitializing = true;
  bool _isLoadingProfile = false;
  bool _isBusy = false;
  bool _profileMissing = false;
  String? _errorMessage;
  int _authGeneration = 0;

  AuthIdentity? get authUser => _authUser;
  bool get isGoogleUser => _authUser?.isGoogleUser ?? false;
  UserModel? get profile => _profile;
  bool get isInitializing => _isInitializing;
  bool get isLoadingProfile => _isLoadingProfile;
  bool get isBusy => _isBusy;
  bool get profileMissing => _profileMissing;
  String? get errorMessage => _errorMessage;

  Future<void> _handleAuthState(AuthIdentity? user) async {
    final generation = ++_authGeneration;
    await _profileSubscription?.cancel();
    _profileSubscription = null;
    _authUser = user;
    _profile = null;
    _errorMessage = null;
    _profileMissing = false;
    _isInitializing = false;
    _isLoadingProfile = user != null;
    notifyListeners();

    if (user == null) return;
    try {
      final profile = await _service.loadProfile(user.uid);
      if (generation != _authGeneration) return;
      _profile = profile;
      _profileMissing = profile == null;
      if (profile != null) {
        _profileSubscription = _service
            .watchProfile(user.uid)
            .listen(
              (latest) {
                if (generation != _authGeneration) return;
                _profile = latest;
                _profileMissing = latest == null;
                _errorMessage = null;
                notifyListeners();
              },
              onError: (Object error) {
                if (generation != _authGeneration) return;
                _errorMessage = _messageFor(error);
                notifyListeners();
              },
            );
      }
    } catch (error) {
      if (generation != _authGeneration) return;
      _errorMessage = _messageFor(error);
    } finally {
      if (generation == _authGeneration) {
        _isLoadingProfile = false;
        notifyListeners();
      }
    }
  }

  void _handleAuthError(Object error) {
    _errorMessage = _messageFor(error);
    _isInitializing = false;
    _isLoadingProfile = false;
    notifyListeners();
  }

  Future<bool> signIn(String email, String password) async {
    if (_isBusy) return false;
    _beginAction();
    try {
      await _service.signIn(email: email, password: password);
      return true;
    } catch (error) {
      _errorMessage = _messageFor(error);
      return false;
    } finally {
      _endAction();
    }
  }

  Future<bool> signInWithGoogle() async {
    if (_isBusy) return false;
    _beginAction();
    try {
      await _service.signInWithGoogle();
      return true;
    } catch (error) {
      _errorMessage = _messageFor(error);
      return false;
    } finally {
      _endAction();
    }
  }

  Future<bool> registerStudent({
    required String name,
    required String registrationNumber,
    required String department,
    required String email,
    required String password,
  }) async {
    if (_isBusy) return false;
    _beginAction();
    try {
      _profile = await _service.registerStudent(
        name: name,
        registrationNumber: registrationNumber,
        department: department,
        email: email,
        password: password,
      );
      _profileMissing = false;
      return true;
    } on ProfileSetupException catch (error) {
      _profile = null;
      _profileMissing = true;
      _errorMessage =
          '${error.message} Your account exists; complete your profile below to retry.';
      return false;
    } catch (error) {
      _errorMessage = _messageFor(error);
      return false;
    } finally {
      _endAction();
      notifyListeners();
    }
  }

  Future<bool> completeStudentProfile({
    required String name,
    required String registrationNumber,
    required String department,
  }) async {
    if (_isBusy) return false;
    _beginAction();
    try {
      _profile = await _service.completeStudentProfile(
        name: name,
        registrationNumber: registrationNumber,
        department: department,
      );
      _profileMissing = false;
      _errorMessage = null;
      return true;
    } catch (error) {
      _errorMessage = _messageFor(error);
      return false;
    } finally {
      _endAction();
      notifyListeners();
    }
  }

  Future<bool> sendPasswordReset(String email) async {
    if (_isBusy) return false;
    _beginAction();
    try {
      await _service.sendPasswordReset(email);
      return true;
    } catch (error) {
      _errorMessage = _messageFor(error);
      return false;
    } finally {
      _endAction();
    }
  }

  Future<void> signOut() async {
    if (_isBusy) return;
    _beginAction();
    try {
      await _service.signOut();
    } catch (error) {
      _errorMessage = _messageFor(error);
    } finally {
      _endAction();
    }
  }

  Future<void> refreshProfile() async {
    final user = _authUser;
    if (user == null) return;
    _isLoadingProfile = true;
    _errorMessage = null;
    notifyListeners();
    await _handleAuthState(user);
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  void _beginAction() {
    _isBusy = true;
    _errorMessage = null;
    notifyListeners();
  }

  void _endAction() {
    _isBusy = false;
    notifyListeners();
  }

  String _messageFor(Object error) {
    if (error is ProfileSetupException) return error.message;
    if (error is AuthOperationException) return error.message;
    if (error is FirebaseAuthException) {
      return AuthService.messageForFirebaseCode(error.code);
    }
    if (error is FirebaseException) {
      return AuthService.messageForFirebaseCode(error.code);
    }
    if (error is GoogleSignInException) {
      return switch (error.code) {
        GoogleSignInExceptionCode.canceled => 'Google sign-in was canceled.',
        GoogleSignInExceptionCode.clientConfigurationError ||
        GoogleSignInExceptionCode.providerConfigurationError => 'Google sign-in is not configured correctly. Check the Firebase Android OAuth settings.',
        GoogleSignInExceptionCode.uiUnavailable =>
          'Google sign-in could not open. Try again from the foreground app.',
        _ => 'Google sign-in could not be completed. Check your connection and try again.',
      };
    }
    return 'Could not complete the request. Check your connection and try again.';
  }

  @override
  void dispose() {
    _profileSubscription?.cancel();
    _subscription.cancel();
    super.dispose();
  }
}
