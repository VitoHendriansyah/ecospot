import 'dart:convert';
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

enum ReportStatus {
  baru('Baru'),
  diverifikasi('Diverifikasi'),
  diproses('Diproses'),
  selesai('Selesai'),
  ditolak('Ditolak');

  const ReportStatus(this.label);
  final String label;
}

class Report {
  const Report({
    required this.id,
    required this.position,
    required this.wasteType,
    required this.volume,
    required this.status,
    required this.supportCount,
    this.address,
    this.description,
    this.createdAt,
    this.reporterId,
    this.assignedTo,
    this.rejectionReason,
    this.wilayahId,
    this.kecamatan,
    this.kelurahan,
    this.wilayahLevel,
    this.routingVersion = 0,
    this.wilayahSource,
  });
  final String id;
  final LatLng position;
  final String wasteType;
  final String volume;
  final ReportStatus status;
  final int supportCount;
  final String? address;
  final String? description;
  final DateTime? createdAt;
  final String? reporterId;
  final String? assignedTo;
  final String? rejectionReason;
  final String? wilayahId;
  final String? kecamatan;
  final String? kelurahan;
  final String? wilayahLevel;
  final int routingVersion;
  final String? wilayahSource;

  String get wasteLabel => switch (wasteType) {
    'rumah_tangga' => 'Rumah tangga',
    'plastik' => 'Plastik',
    'konstruksi' => 'Konstruksi',
    'organik' => 'Organik',
    'elektronik' => 'Elektronik',
    _ => 'Lainnya',
  };
  String get volumeLabel => switch (volume) {
    'kecil' => 'Kecil',
    'sedang' => 'Sedang',
    'besar' => 'Besar',
    _ => volume,
  };

  factory Report.fromJson(Map<String, dynamic> json) => Report(
    id: json['id'] as String,
    position: decodePosition(json['lokasi']),
    wasteType: json['jenis_sampah'] as String,
    volume: json['volume'] as String,
    status: ReportStatus.values.byName(json['status'] as String),
    supportCount: (json['support_count'] as num).toInt(),
    address: json['alamat'] as String?,
    description: json['deskripsi'] as String?,
    createdAt: json['created_at'] == null
        ? null
        : DateTime.parse(json['created_at'] as String),
    reporterId: json['reporter_id'] as String?,
    assignedTo: json['assigned_to'] as String?,
    rejectionReason: json['alasan_penolakan'] as String?,
    wilayahId: json['wilayah_id'] as String?,
    wilayahLevel: (json['wilayah'] as Map?)?['level'] as String?,
    routingVersion: (json['routing_version'] as num?)?.toInt() ?? 0,
    wilayahSource: json['wilayah_sumber'] as String?,
    kelurahan: (json['wilayah'] as Map?)?['level'] == 'kecamatan'
        ? null
        : (json['wilayah'] as Map?)?['nama'] as String?,
    kecamatan: (json['wilayah'] as Map?)?['level'] == 'kecamatan'
        ? ((json['wilayah'] as Map?)?['nama'] as String?)
        : ((json['wilayah'] as Map?)?['parent'] as Map?)?['nama'] as String?,
  );

  /// PostgREST/PostGIS returns geography as EWKB hex. Also accepts GeoJSON.
  /// Decode longitude first, then latitude; never infer a missing location.
  static LatLng decodePosition(Object? value) {
    if (value is String && value.trimLeft().startsWith('{')) {
      return decodePosition(jsonDecode(value));
    }
    if (value is Map && value['type'] == 'Point') {
      final coordinates = value['coordinates'] as List;
      return _checked(
        (coordinates[1] as num).toDouble(),
        (coordinates[0] as num).toDouble(),
      );
    }
    if (value is! String) throw const FormatException('Invalid point');
    final hex = value.startsWith(r'\x') ? value.substring(2) : value;
    if (hex.length.isOdd || hex.length < 42) {
      throw const FormatException('Invalid EWKB');
    }
    final bytes = Uint8List(hex.length ~/ 2);
    for (var i = 0; i < bytes.length; i++) {
      bytes[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
    }
    final data = ByteData.sublistView(bytes);
    if (bytes[0] != 0 && bytes[0] != 1) {
      throw const FormatException('Invalid byte order');
    }
    final endian = bytes[0] == 1 ? Endian.little : Endian.big;
    final type = data.getUint32(1, endian);
    if ((type & 0x1fffffff) % 1000 != 1) {
      throw const FormatException('Not a point');
    }
    var offset = 5;
    if ((type & 0x20000000) != 0) {
      if (bytes.length < 25 || data.getUint32(offset, endian) != 4326) {
        throw const FormatException('Invalid SRID');
      }
      offset += 4;
    }
    if (bytes.length < offset + 16) {
      throw const FormatException('Incomplete point');
    }
    return _checked(
      data.getFloat64(offset + 8, endian),
      data.getFloat64(offset, endian),
    );
  }

  static LatLng _checked(double lat, double lng) {
    if (!lat.isFinite ||
        !lng.isFinite ||
        lat < -90 ||
        lat > 90 ||
        lng < -180 ||
        lng > 180) {
      throw const FormatException('Invalid coordinates');
    }
    return LatLng(lat, lng);
  }
}
