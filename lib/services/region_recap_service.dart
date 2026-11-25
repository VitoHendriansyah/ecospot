import '../models/region_recap.dart';

import 'dart:typed_data';

abstract interface class RegionRecapService {
  Future<RegionRecap> loadRegionRecap({
    String? wilayahId,
    String? groupLevel,
    RecapPeriod period = RecapPeriod.all,
    int? year,
  });
}

class RegionRecapExport {
  const RegionRecapExport(this.bytes, this.filename);
  final Uint8List bytes;
  final String filename;
}

abstract interface class RegionRecapExportService {
  Future<RegionRecapExport> loadRegionRecapExport(RegionRecap selection);
}
