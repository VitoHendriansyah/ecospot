class Wilayah {
  const Wilayah({
    required this.id,
    required this.name,
    required this.level,
    required this.code,
    this.parentId,
  });
  final String id;
  final String name;
  final String level;
  final String code;
  final String? parentId;
  factory Wilayah.fromJson(Map<String, dynamic> json) => Wilayah(
    id: json['id'] as String,
    name: json['nama'] as String,
    level: json['level'] as String,
    code: json['kode_kemendagri'] as String,
    parentId: json['parent_id'] as String?,
  );
}
