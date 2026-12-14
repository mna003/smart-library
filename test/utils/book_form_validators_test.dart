import 'package:flutter_test/flutter_test.dart';
import 'package:smart_library/utils/book_form_validators.dart';

void main() {
  test('validates required text and size bounds', () {
    expect(BookFormValidators.required(' ', label: 'Title'), isNotNull);
    expect(BookFormValidators.required('A good book', label: 'Title'), isNull);
    expect(BookFormValidators.optional('XX', label: 'ISBN'), isNull);
  });
  test('validates year and inventory inputs', () {
    expect(BookFormValidators.year('not-a-year'), isNotNull);
    expect(BookFormValidators.year('2020'), isNull);
    expect(BookFormValidators.copies('-1'), isNotNull);
    expect(BookFormValidators.copies('8'), isNull);
  });
}
