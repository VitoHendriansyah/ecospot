class AuthValidators {
  static String? name(String? value) =>
      value == null || value.trim().isEmpty ? 'Nama wajib diisi.' : null;

  static String? email(String? value) {
    if (value == null || value.trim().isEmpty) return 'Email wajib diisi.';
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim())
        ? null
        : 'Masukkan alamat email yang valid.';
  }

  static String? password(String? value) =>
      value == null || value.isEmpty ? 'Kata sandi wajib diisi.' : null;

  static String? newPassword(String? value) {
    final empty = password(value);
    if (empty != null) return empty;
    return value!.length < 8 ? 'Kata sandi minimal 8 karakter.' : null;
  }
}
