import 'dart:async';
import 'dart:typed_data';

import 'package:ecospot/models/report.dart';
import 'package:ecospot/models/report_submission.dart';
import 'package:ecospot/providers/create_report_provider.dart';
import 'package:ecospot/services/image_service.dart';
import 'package:ecospot/services/location_service.dart';
import 'package:ecospot/services/report_service.dart';
import 'package:ecospot/services/report_submission_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

class FakeImages extends ImageService {
  bool fail = false;
  @override
  Future<List<ReportPhoto>> pick(PhotoSource source, int remaining) async {
    if (fail) throw const ImageFailure('Foto tidak dapat diproses.');
    return List.generate(
      remaining,
      (_) =>
          ReportPhoto(id: newReportId(), bytes: Uint8List.fromList([1, 2, 3])),
    );
  }
}

class FakeLocations extends LocationService {
  LocationResult result = const LocationResult(needsPermission: true);
  Completer<LocationResult>? pending;
  @override
  Future<LocationResult> locate({bool requestPermission = false}) async =>
      pending == null ? result : await pending!.future;
}

class FakeSubmission implements ReportSubmissionService {
  final requests = <ReportSubmission>[];
  bool fail = false;
  Completer<void>? pending;
  @override
  Future<Report> submitReport(
    ReportSubmission submission, {
    required void Function(String message) onProgress,
  }) async {
    requests.add(submission);
    onProgress('Mengunggah foto…');
    if (pending != null) await pending!.future;
    if (fail) throw const ReportFailure('Koneksi terputus. Coba lagi.');
    return Report(
      id: submission.id,
      position: submission.position,
      wasteType: submission.wasteType.databaseValue,
      volume: submission.volume.name,
      status: ReportStatus.baru,
      supportCount: 0,
    );
  }
}

void main() {
  late FakeImages images;
  late FakeLocations locations;
  late FakeSubmission service;
  late CreateReportProvider provider;
  setUp(() {
    images = FakeImages();
    locations = FakeLocations();
    service = FakeSubmission();
    provider = CreateReportProvider(
      authorId: 'owner',
      service: service,
      images: images,
      locations: locations,
    );
  });
  tearDown(() => provider.dispose());
  Future<void> validForm() async {
    await provider.addPhotos(PhotoSource.gallery);
    provider.selectPosition(const LatLng(.9187, 104.4553));
    provider.wasteType = WasteType.plastik;
    provider.volume = WasteVolume.sedang;
  }

  test(
    'required photos and real selection; fallback is not a valid location',
    () async {
      expect(await provider.submit(), isNull);
      expect(provider.error, contains('foto'));
      await provider.addPhotos(PhotoSource.camera);
      await provider.locate();
      expect(provider.position, isNull);
      expect(await provider.submit(), isNull);
      expect(provider.error, contains('lokasi'));
      expect(service.requests, isEmpty);
    },
  );
  test(
    'photo limit, removal and canceled/failed picker preserve selection',
    () async {
      await provider.addPhotos(PhotoSource.gallery);
      expect(provider.photos, hasLength(3));
      await provider.addPhotos(PhotoSource.camera);
      expect(provider.photos, hasLength(3));
      provider.removePhoto(provider.photos.first.id);
      images.fail = true;
      await provider.addPhotos(PhotoSource.gallery);
      expect(provider.photos, hasLength(2));
      expect(provider.isPicking, isFalse);
      expect(provider.error, 'Foto tidak dapat diproses.');
    },
  );
  test(
    'GPS fills location but late GPS does not overwrite a manually chosen pin',
    () async {
      locations.pending = Completer();
      final loading = provider.locate();
      provider.selectPosition(const LatLng(1, 105));
      locations.pending!.complete(
        const LocationResult(position: LatLng(2, 106), isDeviceLocation: true),
      );
      await loading;
      expect(provider.position, const LatLng(1, 105));
      locations.pending = null;
      locations.result = const LocationResult(
        position: LatLng(3, 107),
        isDeviceLocation: true,
      );
      await provider.locate();
      expect(provider.position, const LatLng(3, 107));
    },
  );
  test(
    'enum and 300 character validation prevents sending invalid input',
    () async {
      await validForm();
      provider.wasteType = null;
      expect(await provider.submit(), isNull);
      provider.wasteType = WasteType.plastik;
      provider.volume = null;
      expect(await provider.submit(), isNull);
      provider.volume = WasteVolume.besar;
      provider.description = List.filled(301, 'a').join();
      expect(await provider.submit(), isNull);
      expect(service.requests, isEmpty);
      provider.description = List.filled(300, 'a').join();
      expect((await provider.submit())!.status, ReportStatus.baru);
    },
  );
  test('concurrent send is blocked, result remains one report', () async {
    await validForm();
    service.pending = Completer();
    final first = provider.submit();
    expect(provider.isSubmitting, isTrue);
    expect(await provider.submit(), isNull);
    provider.removePhoto(provider.photos.first.id);
    expect(provider.photos, hasLength(3));
    service.pending!.complete();
    final result = await first;
    expect((await provider.submit())!.id, result!.id);
    expect(service.requests, hasLength(1));
    expect(provider.isSubmitting, isFalse);
  });
  test(
    'network retry keeps the same immutable ID, photo keys and payload',
    () async {
      await validForm();
      service.fail = true;
      expect(await provider.submit(), isNull);
      final first = service.requests.single;
      provider.description = 'Changed after network failure';
      provider.selectPosition(const LatLng(9, 99));
      service.fail = false;
      final result = await provider.submit();
      expect(service.requests.last, same(first));
      expect(result!.id, first.id);
      expect(first.description, '');
      expect(provider.position, first.position);
    },
  );
  test('description is trimmed before it reaches the service', () async {
    await validForm();
    provider.description = '  Sampah di tepi jalan  ';

    expect(await provider.submit(), isNotNull);
    expect(service.requests.single.description, 'Sampah di tepi jalan');
  });
  test('compression targets preserve aspect ratio and never upscale', () {
    expect(ImageService.targetSize(4032, 3024), (1280, 960));
    expect(ImageService.targetSize(3024, 4032), (960, 1280));
    expect(ImageService.targetSize(600, 400), (600, 400));
    expect(ImageService.targetSize(9000, 1000), (1280, 142));
  });
}
