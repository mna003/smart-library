import 'package:smart_library/providers/auth_provider.dart';

String formatAuthDiagnostics({
  required bool firebaseUserPresent,
  required String gate,
  AuthProvider? provider,
}) {
  final profile = provider?.profile;
  return 'Firebase-user=$firebaseUserPresent, '
      'provider-initialized=${provider != null}, '
      'provider-user=${provider?.authUser != null}, '
      'initializing=${provider?.isInitializing}, '
      'profile-loading=${provider?.isLoadingProfile}, '
      'profile-loaded=${profile != null}, '
      'profile-role=${profile?.role ?? 'none'}, '
      'profile-name=${profile?.name ?? 'none'}, '
      'profile-active=${profile?.isActive}, '
      'profile-missing=${provider?.profileMissing}, '
      'provider-error-present=${provider?.errorMessage != null}, '
      'gate=$gate.';
}
