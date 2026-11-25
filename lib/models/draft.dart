import 'dart:convert';

import 'package:latlong2/latlong.dart';
import 'package:path/path.dart' as p;

import 'report_submission.dart';

enum DraftStatus { pending, ready, review }

class Draft {
  Draft({
    required this.id,
    required this.authorId,
    required this.position,
    required this.wasteType,
    required this.volume,
    required this.description,
    required List<String> photoPaths,
    required this.createdAt,
    required this.status,
    this.wilayahId,
  }) : photoPaths = List.unmodifiable(photoPaths);
  final int id;
  final String? wilayahId;
  final String authorId;
  final LatLng position;
  final WasteType wasteType;
  final WasteVolume volume;
  final String description;
  final List<String> photoPaths;
  final DateTime createdAt;
  final DraftStatus status;
  String get reportId => p.basename(p.dirname(photoPaths.first));

  factory Draft.fromRow(String authorId, Map<String, Object?> row) => Draft(
    id: row['id'] as int,
    wilayahId: row['wilayah_id'] as String?,
    authorId: authorId,
    position: LatLng(
      (row['lat'] as num).toDouble(),
      (row['lng'] as num).toDouble(),
    ),
    wasteType: WasteType.values.firstWhere(
      (type) => type.databaseValue == row['jenis_sampah'],
    ),
    volume: WasteVolume.values.byName(row['volume'] as String),
    description: row['deskripsi'] as String? ?? '',
    photoPaths: List<String>.from(
      jsonDecode(row['photo_paths'] as String) as List,
    ),
    createdAt: DateTime.parse(row['created_at'] as String),
    status: DraftStatus.values.byName(row['sync_status'] as String),
  );
}
