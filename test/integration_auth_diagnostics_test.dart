import 'package:flutter_test/flutter_test.dart';

import 'support/auth_diagnostics.dart';

void main() {
  test('auth diagnostics are safe before the provider is initialized', () {
    late String diagnostics;

    expect(
      () => diagnostics = formatAuthDiagnostics(
        firebaseUserPresent: false,
        gate: 'not-mounted',
      ),
      returnsNormally,
    );

    expect(diagnostics, contains('Firebase-user=false'));
    expect(diagnostics, contains('provider-initialized=false'));
    expect(diagnostics, contains('provider-user=false'));
    expect(diagnostics, contains('profile-loaded=false'));
    expect(diagnostics, contains('gate=not-mounted'));
  });
}
