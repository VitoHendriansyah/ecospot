import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:share_plus/share_plus.dart';

import '../models/admin_summary.dart';
import '../models/region_recap.dart';
import 'admin_service.dart';

abstract interface class CsvShareService {
  Future<void> share(Uint8List bytes, String filename);
}

class ReportExportService implements CsvShareService {
  static const columns = [
    'id',
    'tanggal',
    'jenis',
    'volume',
    'status',
    'lat',
    'lng',
    'pelapor',
    'petugas',
  ];

  // Quoting alone does not stop spreadsheet formulas from user-provided names.
  static String _text(String value) =>
      RegExp(r'^\s*[=+@-]').hasMatch(value) ||
          value.startsWith('\t') ||
          value.startsWith('\r')
      ? "'$value"
      : value;

  static Uint8List encode(AdminSummary summary) {
    final rows = <List<Object>>[
      columns,
      for (final item in summary.reports)
        [
          item.report.id,
          item.report.createdAt?.toUtc().toIso8601String() ?? '',
          item.report.wasteType,
          item.report.volume,
          item.report.status.name,
          item.report.position.latitude,
          item.report.position.longitude,
          _text(item.reporterName),
          _text(item.officerName),
        ],
    ];
    return Uint8List.fromList(utf8.encode('\uFEFF${csv.encode(rows)}'));
  }

  static String wibDate(DateTime value) => value
      .toUtc()
      .add(const Duration(hours: 7))
      .toIso8601String()
      .replaceFirst('Z', '+07:00');

  static Uint8List encodeRegion(
    List<Map<String, dynamic>> reports,
    RegionRecap selection,
  ) {
    final rows = <List<Object>>[
      [
        ...columns,
        'wilayah_rekap',
        'tingkat_rekap',
        'periode',
        'awal_wib_inklusif',
        'akhir_wib_eksklusif',
      ],
      for (final row in reports)
        [
          row['id'] as String,
          wibDate(DateTime.parse(row['tanggal'] as String)),
          row['jenis'] as String,
          row['volume'] as String,
          row['status'] as String,
          row['lat'] as num,
          row['lng'] as num,
          _text(row['pelapor'] as String),
          _text(row['petugas'] as String),
          _text(selection.selected.name),
          selection.groupLevel,
          selection.period == RecapPeriod.year
              ? 'Tahun ${selection.selectedYear}'
              : selection.period.label,
          selection.periodStart == null ? '' : wibDate(selection.periodStart!),
          selection.periodEnd == null ? '' : wibDate(selection.periodEnd!),
        ],
    ];
    return Uint8List.fromList(utf8.encode('\uFEFF${csv.encode(rows)}'));
  }

  @override
  Future<void> share(Uint8List bytes, String filename) async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: 'text/csv')],
          fileNameOverrides: [filename],
          subject: 'Laporan EcoSpot',
        ),
      );
    } catch (_) {
      throw const AdminFailure(
        'CSV belum dapat dibagikan. Coba lagi atau pilih aplikasi lain.',
      );
    }
  }
}
