import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/draft.dart';
import '../models/report_submission.dart';
import 'draft_store.dart';

class DraftDatabase implements DraftStore, WilayahDraftStore {
  DraftDatabase({this._factory, Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;
  final DatabaseFactory? _factory;
  final Future<Directory> Function() _directory;
  final _databases = <String, Database>{};
  Future<void> _queue = Future.value();
  Directory? _root;
  bool _closed = false;
  static final _uuid = RegExp(
    r'^[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{12}$',
  );
  static const schema = '''create table drafts (
    id integer primary key autoincrement,
    lat real not null, lng real not null,
    jenis_sampah text not null, volume text not null,
    deskripsi text, photo_paths text not null,
    created_at text not null, sync_status text not null default 'pending',
    wilayah_id text
  )''';

  Future<T> _serial<T>(Future<T> Function() action) {
    final next = _queue.then((_) async {
      if (_closed) {
        throw const DraftFailure(
          'Penyimpanan draf belum siap. Buka ulang aplikasi.',
        );
      }
      try {
        return await action();
      } on DraftFailure {
        rethrow;
      } catch (_) {
        throw const DraftFailure(
          'Draf belum dapat diakses. Periksa ruang penyimpanan HP, lalu coba lagi.',
        );
      }
    });
    _queue = next.then<void>((_) {}, onError: (Object _, StackTrace stack) {});
    return next;
  }

  Future<Directory> _accountRoot(String id) async {
    if (!_uuid.hasMatch(id)) {
      throw const DraftFailure('Akun draf tidak valid. Silakan masuk kembali.');
    }
    _root ??= Directory(p.join((await _directory()).path, 'ecospot-drafts'))
        .absolute;
    final account = Directory(p.join(_root!.path, id));
    await account.create(recursive: true);
    return account;
  }

  Future<Database> _database(String id) async {
    if (_databases[id] case final existing?) return existing;
    final folder = await _accountRoot(id);
    return _databases[id] = await (_factory ?? databaseFactory).openDatabase(
      p.join(folder.path, 'drafts.db'),
      options: OpenDatabaseOptions(
        version: 2,
        onUpgrade: (db, old, _) async {
          if (old < 2) {
            await db.execute('alter table drafts add column wilayah_id text');
          }
        },
        onCreate: (db, _) => db.execute(schema),
      ),
    );
  }

  Future<List<Draft>> _list(String id) async =>
      (await (await _database(id)).query(
        'drafts',
        orderBy: 'created_at DESC, id DESC',
      )).map((row) => Draft.fromRow(id, row)).toList(growable: false);
  @override
  Future<List<Draft>> list(String authorId) => _serial(() => _list(authorId));

  @override
  Future<Draft> save(
    ReportSubmission submission, {
    required bool duplicateCheckComplete,
  }) => _serial(() async {
    if (!_uuid.hasMatch(submission.id) ||
        submission.photos.isEmpty ||
        submission.photos.length > 3 ||
        submission.photos.any(
          (photo) => !_uuid.hasMatch(photo.id) || photo.bytes.isEmpty,
        )) {
      throw const DraftFailure(
        'Foto atau identitas draf belum valid. Pilih foto dan coba lagi.',
      );
    }
    final existing = (await _list(submission.authorId))
        .where((draft) => draft.reportId == submission.id);
    if (existing.isNotEmpty) return existing.first;
    final account = await _accountRoot(submission.authorId);
    final folder = Directory(p.join(account.path, submission.id));
    await folder.create(recursive: true);
    final paths = <String>[];
    for (final photo in submission.photos) {
      final file = File(p.join(folder.path, '${photo.id}.jpg'));
      final temporary = File('${file.path}.tmp');
      await temporary.writeAsBytes(photo.bytes, flush: true);
      if (await file.exists()) await file.delete();
      await temporary.rename(file.path);
      paths.add(file.path);
    }
    final row = <String, Object?>{
      'wilayah_id': submission.wilayahId,
      'lat': submission.position.latitude,
      'lng': submission.position.longitude,
      'jenis_sampah': submission.wasteType.databaseValue,
      'volume': submission.volume.name,
      'deskripsi': submission.description,
      'photo_paths': jsonEncode(paths),
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'sync_status':
          (duplicateCheckComplete ? DraftStatus.ready : DraftStatus.pending)
              .name,
    };
    row['id'] = await (await _database(submission.authorId))
        .insert('drafts', row);
    return Draft.fromRow(submission.authorId, row);
  });

  Future<Directory> _photoFolder(Draft draft) async {
    final account = await _accountRoot(draft.authorId);
    if (draft.photoPaths.isEmpty || !_uuid.hasMatch(draft.reportId)) {
      throw const DraftFailure(
        'Data foto draf belum valid. Draf tetap disimpan.',
      );
    }
    final folder = p.join(account.path, draft.reportId);
    for (final path in draft.photoPaths) {
      if (!p.isAbsolute(path) ||
          !p.isWithin(folder, p.normalize(path)) ||
          p.dirname(p.normalize(path)) != folder ||
          p.extension(path) != '.jpg' ||
          !_uuid.hasMatch(p.basenameWithoutExtension(path))) {
        throw const DraftFailure(
          'Lokasi foto draf tidak valid. Draf tetap disimpan.',
        );
      }
    }
    return Directory(folder);
  }

  @override
  Future<ReportSubmission> read(Draft draft) => _serial(() async {
    await _photoFolder(draft);
    final photos = <ReportPhoto>[];
    for (final path in draft.photoPaths) {
      final bytes = await File(path).readAsBytes();
      if (bytes.isEmpty) {
        throw const DraftFailure(
          'Foto draf belum dapat dibaca. Draf tetap disimpan.',
        );
      }
      photos.add(
        ReportPhoto(id: p.basenameWithoutExtension(path), bytes: bytes),
      );
    }
    return ReportSubmission(
      id: draft.reportId,
      wilayahId: draft.wilayahId,
      authorId: draft.authorId,
      position: draft.position,
      wasteType: draft.wasteType,
      volume: draft.volume,
      description: draft.description,
      photos: photos,
    );
  });
  @override
  Future<void> setStatus(Draft draft, DraftStatus status) => _serial(() async {
    await (await _database(draft.authorId)).update(
      'drafts',
      {'sync_status': status.name},
      where: 'id = ?',
      whereArgs: [draft.id],
    );
  });
  @override
  Future<void> setWilayah(Draft draft, String wilayahId) => _serial(() async {
    await (await _database(draft.authorId)).update(
      'drafts',
      {'wilayah_id': wilayahId},
      where: 'id = ? AND wilayah_id IS NULL',
      whereArgs: [draft.id],
    );
  });
  @override
  Future<void> delete(Draft draft) => _serial(() async {
    final folder = await _photoFolder(draft);
    await (await _database(draft.authorId))
        .delete('drafts', where: 'id = ?', whereArgs: [draft.id]);
    // Checked above: only this account/report folder inside private app storage.
    try {
      if (await folder.exists()) await folder.delete(recursive: true);
    } catch (_) {
      /* A confirmed upload/deletion must not reappear if file cleanup fails. */
    }
  });
  Future<void> close() async {
    await _queue;
    _closed = true;
    for (final db in _databases.values) {
      await db.close();
    }
    _databases.clear();
  }
}
