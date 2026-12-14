import 'package:flutter_test/flutter_test.dart';
import 'package:smart_library/models/user_model.dart';

void main() {
  group('UserModel', () {
    test('loads the protected role and active state from a profile', () {
      final model = UserModel.fromMap('uid-123', {
        'name': 'Amina Khan',
        'email': 'amina@example.edu',
        'registrationNumber': 'CS-2026-04',
        'department': 'Computer Science',
        'role': 'admin',
        'isActive': true,
      });

      expect(model.uid, 'uid-123');
      expect(model.isAdmin, isTrue);
      expect(model.isActive, isTrue);
      expect(model.registrationNumber, 'CS-2026-04');
    });

    test('fails closed for a profile with no active status', () {
      final model = UserModel.fromMap('uid-123', const {});

      expect(model.role, 'student');
      expect(model.isActive, isFalse);
      expect(model.name, isEmpty);
    });

    test(
      'legacy and malformed optional fields do not break profile parsing',
      () {
        final model = UserModel.fromMap('legacy-user', {
          'name': 42,
          'department': null,
          'isActive': 'true',
          'statusReason': 7,
        });

        expect(model.name, isEmpty);
        expect(model.department, isEmpty);
        expect(model.isActive, isFalse);
        expect(model.statusReason, isNull);
      },
    );
  });
}
