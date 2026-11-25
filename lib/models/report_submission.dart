import 'dart:math';
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

enum WasteType {
  rumahTangga('Rumah tangga'),
  plastik('Plastik'),
  konstruksi('Konstruksi'),
  organik('Organik'),
  elektronik('Elektronik'),
  lainnya('Lainnya');

  const WasteType(this.label);
  final String label;
  String get databaseValue =>
      this == WasteType.rumahTangga ? 'rumah_tangga' : name;
}

enum WasteVolume {
  kecil('Kecil'),
  sedang('Sedang'),
  besar('Besar');

  const WasteVolume(this.label);
  final String label;
}

String newReportId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

class ReportPhoto {
  ReportPhoto({required this.id, required Uint8List bytes})
    : bytes = Uint8List.fromList(bytes).asUnmodifiableView();
  final String id;
  final Uint8List bytes;
}

class DuplicateChoice {
  const DuplicateChoice.keepSending() : reportId = null;
  const DuplicateChoice.support(this.reportId);
  final String? reportId;
}

class ReportSubmission {
  ReportSubmission({
    required this.id,
    required this.authorId,
    required this.position,
    required this.wasteType,
    required this.volume,
    required this.description,
    required List<ReportPhoto> photos,
    this.wilayahId,
  }) : photos = List.unmodifiable(photos);
  final String id;
  final String? wilayahId;
  final String authorId;
  final LatLng position;
  final WasteType wasteType;
  final WasteVolume volume;
  final String description;
  final List<ReportPhoto> photos;
  String photoPath(ReportPhoto photo) => '$authorId/$id/${photo.id}.jpg';
}
