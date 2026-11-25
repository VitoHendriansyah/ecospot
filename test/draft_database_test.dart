import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ecospot/models/draft.dart';
import 'package:ecospot/models/report_submission.dart';
import 'package:ecospot/services/draft_database.dart';
import 'package:ecospot/services/draft_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const draftOwner = '00000000-0000-0000-0000-000000000001';
const otherOwner = '00000000-0000-0000-0000-000000000002';
ReportSubmission sampleSubmission({
  String owner = draftOwner,
  String? id,
  String? wilayahId,
}) => ReportSubmission(
  id: id ?? newReportId(),
  wilayahId: wilayahId,
  authorId: owner,
  position: const LatLng(.92, 104.45),
  wasteType: WasteType.rumahTangga,
  volume: WasteVolume.sedang,
  description: 'Sampah di jalan',
  photos: [
    ReportPhoto(id: newReportId(), bytes: Uint8List.fromList([1, 2, 3, 4])),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late Directory folder;
  late DraftDatabase store;
  DraftDatabase open() =>
      DraftDatabase(factory: databaseFactoryFfi, directory: () async => folder);
  setUp(() async {
    folder = await Directory.systemTemp.createTemp('ecospot-drafts-test-');
    store = open();
  });
  tearDown(() async {
    await store.close();
    // Explicit temp directory created by this test, never a computed user path.
    expect(
      p.isWithin(Directory.systemTemp.absolute.path, folder.absolute.path),
      isTrue,
    );
    await folder.delete(recursive: true);
  });
  test('upgrades a v1 draft without losing photos or IDs and persists a manual wilayah choice', () async {
    final submission = sampleSubmission();
    final account = Directory(
      p.join(folder.path, 'ecospot-drafts', draftOwner),
    );
    final photos = Directory(p.join(account.path, submission.id));
    await photos.create(recursive: true);
    final photo = submission.photos.single;
    final path = p.join(photos.path, '${photo.id}.jpg');
    await File(path).writeAsBytes(photo.bytes);
    final legacy = await databaseFactoryFfi.openDatabase(
      p.join(account.path, 'drafts.db'),
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) => db.execute('''
        create table drafts(id integer primary key autoincrement,lat real not null,lng real not null,
        jenis_sampah text not null,volume text not null,deskripsi text,photo_paths text not null,
        created_at text not null,sync_status text not null default 'pending')
      '''),
      ),
    );
    await legacy.insert('drafts', {
      'lat': .92,
      'lng': 104.45,
      'jenis_sampah': 'rumah_tangga',
      'volume': 'sedang',
      'deskripsi': 'Draf lama',
      'photo_paths': jsonEncode([path]),
      'created_at': DateTime.utc(2026, 11, 1).toIso8601String(),
    });
    await legacy.close();
    final draft = (await store.list(draftOwner)).single;
    expect(draft.wilayahId, isNull);
    expect((await store.read(draft)).photos.single.bytes, photo.bytes);
    await store.setWilayah(draft, '10000000-0000-0000-0000-000000000001');
    await store.close();
    store = open();
    final restored = (await store.list(draftOwner)).single;
    expect(restored.reportId, submission.id);
    expect(restored.wilayahId, '10000000-0000-0000-0000-000000000001');
  });
  test(
    'schema exactly follows PRD and saves private photo paths, not BLOBs',
    () async {
      final submission = sampleSubmission(
        wilayahId: '10000000-0000-0000-0000-000000000001',
      );
      final draft = await store.save(submission, duplicateCheckComplete: false);
      final db = await databaseFactoryFfi.openDatabase(
        p.join(folder.path, 'ecospot-drafts', draftOwner, 'drafts.db'),
      );
      expect(
        (await db.rawQuery('pragma table_info(drafts)'))
            .map((row) => row['name'])
            .toList(),
        [
          'id',
          'lat',
          'lng',
          'jenis_sampah',
          'volume',
          'deskripsi',
          'photo_paths',
          'created_at',
          'sync_status',
          'wilayah_id',
        ],
      );
      final raw = (await db.query('drafts')).single;
      expect(jsonDecode(raw['photo_paths'] as String), draft.photoPaths);
      expect(draft.status, DraftStatus.pending);
      expect(
        await File(draft.photoPaths.single).readAsBytes(),
        submission.photos.single.bytes,
      );
      expect(draft.reportId, submission.id);
    },
  );
  test(
    'restart restores exact report/photo IDs, fields and compressed bytes',
    () async {
      final submission = sampleSubmission(
        wilayahId: '10000000-0000-0000-0000-000000000001',
      );
      await store.save(submission, duplicateCheckComplete: true);
      await store.close();
      store = open();
      final draft = (await store.list(draftOwner)).single;
      final restored = await store.read(draft);
      expect(restored.id, submission.id);
      expect(restored.wilayahId, submission.wilayahId);
      expect(restored.authorId, submission.authorId);
      expect(restored.photos.single.id, submission.photos.single.id);
      expect(restored.photos.single.bytes, submission.photos.single.bytes);
      expect(restored.description, submission.description);
      expect(restored.position, submission.position);
      expect(draft.status, DraftStatus.ready);
    },
  );
  test(
    'per-account databases isolate drafts across logout and login',
    () async {
      final first = await store.save(
        sampleSubmission(),
        duplicateCheckComplete: false,
      );
      expect(await store.list(otherOwner), isEmpty);
      final second = await store.save(
        sampleSubmission(owner: otherOwner),
        duplicateCheckComplete: false,
      );
      expect((await store.list(draftOwner)).single.reportId, first.reportId);
      expect((await store.list(otherOwner)).single.reportId, second.reportId);
      await store.delete(second);
      expect((await store.list(draftOwner)).single.reportId, first.reportId);
    },
  );
  test(
    'concurrent save of the same attempt creates one row and preserves IDs',
    () async {
      final submission = sampleSubmission();
      final results = await Future.wait([
        store.save(submission, duplicateCheckComplete: false),
        store.save(submission, duplicateCheckComplete: false),
      ]);
      expect(results[0].id, results[1].id);
      expect(await store.list(draftOwner), hasLength(1));
    },
  );
  test('missing photo never deletes the pending draft', () async {
    final draft = await store.save(
      sampleSubmission(),
      duplicateCheckComplete: false,
    );
    await File(draft.photoPaths.single).delete();
    await expectLater(store.read(draft), throwsA(isA<DraftFailure>()));
    expect(await store.list(draftOwner), hasLength(1));
  });
  test(
    'malicious photo path cannot read or delete files of another account',
    () async {
      final own = await store.save(
        sampleSubmission(),
        duplicateCheckComplete: false,
      );
      final other = await store.save(
        sampleSubmission(owner: otherOwner),
        duplicateCheckComplete: false,
      );
      final forged = Draft(
        id: own.id,
        authorId: draftOwner,
        position: own.position,
        wasteType: own.wasteType,
        volume: own.volume,
        description: own.description,
        photoPaths: other.photoPaths,
        createdAt: own.createdAt,
        status: own.status,
      );
      await expectLater(store.read(forged), throwsA(isA<DraftFailure>()));
      await expectLater(store.delete(forged), throwsA(isA<DraftFailure>()));
      expect(await File(other.photoPaths.single).exists(), isTrue);
      expect(await store.list(draftOwner), hasLength(1));
    },
  );
  test('manual deletion removes row and its local photo folder only', () async {
    final draft = await store.save(
      sampleSubmission(),
      duplicateCheckComplete: false,
    );
    await store.delete(draft);
    expect(await store.list(draftOwner), isEmpty);
    expect(await File(draft.photoPaths.single).exists(), isFalse);
  });
}
