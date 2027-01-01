import 'package:ecospot/core/utils/auth_validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AuthValidators.newPassword', () {
    test('mengembalikan pesan minimal 8 karakter untuk kata sandi 7 karakter', () {
      expect(
        AuthValidators.newPassword('1234567'),
        'Kata sandi minimal 8 karakter.',
      );
    });

    test('lolos validator (null) untuk kata sandi 8 karakter', () {
      expect(AuthValidators.newPassword('12345678'), isNull);
    });
  });
}