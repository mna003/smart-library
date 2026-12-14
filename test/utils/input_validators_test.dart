import 'package:flutter_test/flutter_test.dart';
import 'package:smart_library/utils/input_validators.dart';

void main() {
  group('InputValidators', () {
    test('rejects malformed email addresses', () {
      expect(InputValidators.email('student@'), isNotNull);
      expect(InputValidators.email('student@example.edu'), isNull);
    });

    test('requires passwords of at least eight characters', () {
      expect(InputValidators.password('short'), isNotNull);
      expect(InputValidators.password('long-enough-password'), isNull);
    });

    test(
      'validates required student profile details and their length bounds',
      () {
        expect(
          InputValidators.requiredText(
            '',
            label: 'Full name',
            minLength: 2,
            maxLength: 100,
          ),
          'Full name is required.',
        );
        expect(
          InputValidators.requiredText(
            'A',
            label: 'Full name',
            minLength: 2,
            maxLength: 100,
          ),
          'Full name must be at least 2 characters.',
        );
        expect(
          InputValidators.requiredText(
            List.filled(41, 'R').join(),
            label: 'Registration number',
            minLength: 2,
            maxLength: 40,
          ),
          'Registration number must be no longer than 40 characters.',
        );
        expect(
          InputValidators.requiredText(
            'Computing',
            label: 'Department',
            minLength: 2,
            maxLength: 100,
          ),
          isNull,
        );
      },
    );
  });
}
