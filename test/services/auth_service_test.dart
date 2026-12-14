import 'package:flutter_test/flutter_test.dart';
import 'package:smart_library/services/auth_service.dart';

void main() {
  group('AuthService error messages', () {
    test('maps invalid credentials to a readable message', () {
      expect(
        AuthService.messageForFirebaseCode('invalid-credential'),
        'The email or password is incorrect.',
      );
    });

    test('maps network failures without exposing provider details', () {
      expect(
        AuthService.messageForFirebaseCode('network-request-failed'),
        'Could not connect. Check your internet connection and try again.',
      );
    });
  });
}
