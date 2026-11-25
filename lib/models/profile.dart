enum UserRole {
  warga('Warga'),
  petugas('Petugas'),
  admin('Admin'),
  verifikator('Verifikator');

  const UserRole(this.label);
  final String label;
}

class Profile {
  const Profile({
    required this.id,
    required this.name,
    required this.role,
    this.wilayahId,
    this.wilayahLevel,
    this.wilayahName,
  });
  final String id;
  final String name;
  final UserRole role;
  final String? wilayahId;
  final String? wilayahLevel;
  final String? wilayahName;

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
    id: json['id'] as String,
    name: json['nama'] as String,
    role: UserRole.values.byName(json['peran'] as String),
    wilayahId: json['wilayah_id'] as String?,
    wilayahLevel: (json['wilayah'] as Map?)?['level'] as String?,
    wilayahName: (json['wilayah'] as Map?)?['nama'] as String?,
  );
}
