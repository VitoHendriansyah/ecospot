import 'dart:async';
import 'dart:io';

import 'package:ecospot/models/draft.dart';
import 'package:ecospot/models/profile.dart';
import 'package:ecospot/models/report.dart';
import 'package:ecospot/models/report_submission.dart';
import 'package:ecospot/providers/auth_provider.dart';
import 'package:ecospot/providers/create_report_provider.dart';
import 'package:ecospot/providers/draft_provider.dart';
import 'package:ecospot/services/auth_service.dart';
import 'package:ecospot/services/connectivity_service.dart';
import 'package:ecospot/services/draft_store.dart';
import 'package:ecospot/services/image_service.dart';
import 'package:ecospot/services/report_interaction_service.dart';
import 'package:ecospot/services/report_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:path/path.dart' as p;

import 'auth_provider_test.dart' show FakeAuthService;
import 'create_report_provider_test.dart'
    show FakeImages, FakeLocations, FakeSubmission;
import 'draft_database_test.dart' show draftOwner, otherOwner, sampleSubmission;
import 'phase7_provider_test.dart' show FakeInteractions;

class FakeNetwork implements NetworkMonitor {
  FakeNetwork([this.online = false]);
  bool online;
  final events = StreamController<bool>.broadcast(sync: true);
  @override
  Future<bool> hasNetwork() async => online;
  @override
  Stream<bool> get changes => events.stream;
}

Draft copyStatus(Draft draft, DraftStatus status) => Draft(
  id: draft.id,
  authorId: draft.authorId,
  position: draft.position,
  wasteType: draft.wasteType,
  volume: draft.volume,
  description: draft.description,
  photoPaths: draft.photoPaths,
  createdAt: draft.createdAt,
  status: status,
);

class MemoryDraftStore implements DraftStore {
  final rows = <Draft>[];
  final payloads = <String, ReportSubmission>{};
  int deletes = 0;
  bool failSave = false;
  bool failDelete = false;
  bool missingPhoto = false;
  final unreadableReports = <String>{};
  @override
  Future<List<Draft>> list(String authorId) async =>
      rows.where((draft) => draft.authorId == authorId).toList();
  @override
  Future<Draft> save(
    ReportSubmission submission, {
    required bool duplicateCheckComplete,
  }) async {
    if (failSave) {
      throw const DraftFailure('Draf belum tersimpan. Periksa ruang HP.');
    }
    final matches = rows.where(
      (draft) =>
          draft.reportId == submission.id &&
          draft.authorId == submission.authorId,
    );
    if (matches.isNotEmpty) return matches.first;
    payloads[submission.id] = submission;
    final draft = Draft(
      id: rows.length + 1,
      authorId: submission.authorId,
      position: submission.position,
      wasteType: submission.wasteType,
      volume: submission.volume,
      description: submission.description,
      photoPaths: [
        for (final photo in submission.photos)
          p.join(
            Directory.systemTemp.path,
            submission.authorId,
            submission.id,
            '${photo.id}.jpg',
          ),
      ],
      createdAt: DateTime.now(),
      status: duplicateCheckComplete ? DraftStatus.ready : DraftStatus.pending,
    );
    rows.add(draft);
    return draft;
  }

  @override
  Future<ReportSubmission> read(Draft draft) async {
    if (missingPhoto || unreadableReports.contains(draft.reportId)) {
      throw const DraftFailure('Foto draf belum dapat dibaca.');
    }
    return payloads[draft.reportId]!;
  }

  @override
  Future<void> setStatus(Draft draft, DraftStatus status) async {
    final index = rows.indexWhere(
      (row) => row.authorId == draft.authorId && row.id == draft.id,
    );
    rows[index] = copyStatus(rows[index], status);
  }

  @override
  Future<void> delete(Draft draft) async {
    if (failDelete) throw const DraftFailure('Draf belum dapat diperbarui.');
    deletes++;
    rows.removeWhere(
      (row) => row.authorId == draft.authorId && row.id == draft.id,
    );
  }
}

class OfflineSubmission extends FakeSubmission {
  @override
  Future<Report> submitReport(
    ReportSubmission submission, {
    required void Function(String) onProgress,
  }) async {
    requests.add(submission);
    throw const ReportFailure('Koneksi putus.', isNetworkFailure: true);
  }
}

Future<void> flushDrafts() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  late MemoryDraftStore store;
  late FakeNetwork network;
  late FakeSubmission service;
  late FakeAuthService authService;
  late AuthProvider auth;
  late DraftProvider state;
  late FakeInteractions interactions;
  setUp(() async {
    store = MemoryDraftStore();
    network = FakeNetwork();
    service = FakeSubmission();
    authService = FakeAuthService(id: draftOwner);
    auth = AuthProvider(authService);
    await auth.initialize();
    interactions = FakeInteractions();
    state = DraftProvider(
      store,
      network,
      service,
      auth,
      interactions: interactions,
    );
    await flushDrafts();
  });
  tearDown(() async {
    state.dispose();
    auth.dispose();
    await network.events.close();
    await authService.events.close();
  });

  test('offline keeps local draft, reconnect sends exact original attempt and deletes only after success', () async {
    final original = sampleSubmission();
    await state.enqueue(original, duplicateCheckComplete: false);
    expect(state.drafts, hasLength(1));
    expect(service.requests, isEmpty);
    network.online = true;
    await state.resume();
    await flushDrafts();
    expect(service.requests.single.id, original.id);
    expect(service.requests.single.photos.single.id, original.photos.single.id);
    expect(store.rows, isEmpty);
    expect(state.completed, 1);
  });
  test(
    'connectivity event automatically synchronizes without an open form',
    () async {
      await state.enqueue(sampleSubmission(), duplicateCheckComplete: true);
      network.online = true;
      network.events.add(true);
      await Future<void>.delayed(const Duration(milliseconds: 650));
      expect(service.requests, hasLength(1));
      expect(store.rows, isEmpty);
    },
  );
  test(
    'reopening app with persisted queue automatically syncs when account ready',
    () async {
      await state.enqueue(sampleSubmission(), duplicateCheckComplete: true);
      state.dispose();
      network.online = true;
      state = DraftProvider(
        store,
        network,
        service,
        auth,
        interactions: interactions,
      );
      await flushDrafts();
      expect(service.requests, hasLength(1));
      expect(store.rows, isEmpty);
    },
  );
  test('failed submit and missing photos never delete drafts', () async {
    await state.enqueue(sampleSubmission(), duplicateCheckComplete: true);
    service.fail = true;
    network.online = true;
    await state.resume();
    expect(store.rows, hasLength(1));
    expect(store.deletes, 0);
    service.fail = false;
    store.missingPhoto = true;
    await state.resume();
    expect(store.rows, hasLength(1));
    expect(store.deletes, 0);
  });
  test('unreadable local photo retains its draft without blocking the next healthy draft', () async {
    final damaged = sampleSubmission();
    final healthy = sampleSubmission();
    await state.enqueue(damaged, duplicateCheckComplete: true);
    await state.enqueue(healthy, duplicateCheckComplete: true);
    store.unreadableReports.add(damaged.id);
    network.online = true;
    await state.resume();
    expect(service.requests.single.id, healthy.id);
    expect(store.rows.single.reportId, damaged.id);
    expect(state.error, contains('Foto draf'));
    expect(state.completed, 1);
  });
  test('network failure retains the entire batch and does not attempt remaining uploads', () async {
    state.dispose();
    final offlineService = OfflineSubmission();
    state = DraftProvider(
      store,
      network,
      offlineService,
      auth,
      interactions: interactions,
    );
    await flushDrafts();
    await state.enqueue(sampleSubmission(), duplicateCheckComplete: true);
    await state.enqueue(sampleSubmission(), duplicateCheckComplete: true);
    network.online = true;
    await state.resume();
    expect(offlineService.requests, hasLength(1));
    expect(store.rows, hasLength(2));
    expect(store.deletes, 0);
  });
  test('lost acknowledgment retry retains stable ID and skips duplicate discovery after approved upload', () async {
    final original = sampleSubmission();
    await state.enqueue(original, duplicateCheckComplete: true);
    service.fail = true;
    network.online = true;
    await state.resume();
    interactions.nearby = [interactions.report];
    service.fail = false;
    await state.resume();
    expect(service.requests.map((r) => r.id).toSet(), {original.id});
    expect(interactions.nearbyCalls, 0);
    expect(store.rows, isEmpty);
  });
  test(
    'automatic duplicate is held; cancel keeps draft; explicit keep sends',
    () async {
      interactions.nearby = [interactions.report];
      await state.enqueue(sampleSubmission(), duplicateCheckComplete: false);
      network.online = true;
      await state.resume();
      expect(service.requests, isEmpty);
      expect(state.drafts.single.status, DraftStatus.review);
      await state.review(state.drafts.single, (_) async => null);
      expect(store.rows, hasLength(1));
      expect(service.requests, isEmpty);
      await state.review(
        state.drafts.single,
        (_) async => const DuplicateChoice.keepSending(),
      );
      expect(service.requests, hasLength(1));
      expect(store.rows, isEmpty);
    },
  );
  test('support choice removes draft only after confirmed support and sends no new report', () async {
    interactions.nearby = [interactions.report];
    await state.enqueue(sampleSubmission(), duplicateCheckComplete: false);
    network.online = true;
    await state.resume();
    await state.review(
      state.drafts.single,
      (_) async => DuplicateChoice.support(interactions.report.id),
    );
    expect(interactions.supportCalls, 1);
    expect(service.requests, isEmpty);
    expect(store.rows, isEmpty);
  });
  test('failed support keeps reviewed draft and local photos', () async {
    interactions.nearby = [interactions.report];
    await state.enqueue(sampleSubmission(), duplicateCheckComplete: false);
    network.online = true;
    await state.resume();
    interactions.pendingSupport = Completer<SupportResult>();
    final review = state.review(
      state.drafts.single,
      (_) async => DuplicateChoice.support(interactions.report.id),
    );
    await flushDrafts();
    interactions.pendingSupport!.completeError(
      const InteractionFailure('Koneksi putus.', isNetworkFailure: true),
    );
    await review;
    expect(store.rows, hasLength(1));
    expect(store.deletes, 0);
  });
  test('successful remote save but failed local delete retries same ID, preserving row until acknowledgment', () async {
    final original = sampleSubmission();
    await state.enqueue(original, duplicateCheckComplete: true);
    store.failDelete = true;
    network.online = true;
    await state.resume();
    expect(store.rows, hasLength(1));
    store.failDelete = false;
    await state.resume();
    expect(service.requests.map((r) => r.id).toSet(), {original.id});
    expect(store.rows, isEmpty);
  });
  test('switching accounts during upload cannot send old drafts using new identity', () async {
    await state.enqueue(sampleSubmission(), duplicateCheckComplete: true);
    service.pending = Completer<void>();
    network.online = true;
    final sync = state.resume();
    await flushDrafts();
    authService.id = otherOwner;
    authService.events.add(otherOwner);
    await flushDrafts();
    service.pending!.complete();
    await sync;
    await flushDrafts();
    expect(store.rows, hasLength(1));
    expect(store.rows.single.authorId, draftOwner);
    expect(state.drafts, isEmpty);
    expect(service.requests.single.authorId, draftOwner);
  });
  test('role admin cannot synchronize locally retained warga drafts', () async {
    await state.enqueue(sampleSubmission(), duplicateCheckComplete: true);
    authService.role = UserRole.admin;
    await auth.reloadProfile();
    network.online = true;
    await state.resume();
    expect(store.rows, hasLength(1));
    expect(service.requests, isEmpty);
  });
  test(
    'delete manual is blocked while synchronization waits for server',
    () async {
      await state.enqueue(sampleSubmission(), duplicateCheckComplete: true);
      service.pending = Completer<void>();
      network.online = true;
      final sync = state.resume();
      await flushDrafts();
      await state.remove(state.drafts.single);
      expect(store.rows, hasLength(1));
      service.pending!.complete();
      await sync;
      expect(store.rows, isEmpty);
    },
  );
  test('offline cold-start profile failure allows local list; reconnect reloads profile then syncs', () async {
    await state.enqueue(sampleSubmission(), duplicateCheckComplete: true);
    state.dispose();
    auth.dispose();
    authService.profileFailure = const AuthFailure(
      'Offline',
      isTransient: true,
    );
    auth = AuthProvider(authService);
    await auth.initialize();
    state = DraftProvider(
      store,
      network,
      service,
      auth,
      interactions: interactions,
    );
    await flushDrafts();
    expect(auth.status, AuthStatus.profileError);
    expect(state.drafts, hasLength(1));
    authService.profileFailure = null;
    network.online = true;
    await state.resume();
    await flushDrafts();
    expect(auth.status, AuthStatus.ready);
    expect(store.rows, isEmpty);
  });

  Future<CreateReportProvider> form({FakeSubmission? sender}) async {
    final result = CreateReportProvider(
      authorId: draftOwner,
      service: sender ?? OfflineSubmission(),
      images: FakeImages(),
      locations: FakeLocations(),
      drafts: state,
    );
    addTearDown(result.dispose);
    await result.addPhotos(PhotoSource.gallery);
    result.selectPosition(const LatLng(.92, 104.45));
    result.wasteType = WasteType.plastik;
    result.volume = WasteVolume.kecil;
    return result;
  }

  test(
    'network failure saves draft and repeated submit cannot enqueue twice',
    () async {
      final create = await form();
      await create.submit();
      expect(create.savedAsDraft, isTrue);
      expect(store.rows, hasLength(1));
      await create.submit();
      expect(store.rows, hasLength(1));
      expect(store.rows.single.status, DraftStatus.ready);
    },
  );
  test('server/validation failure is not misclassified as offline', () async {
    final create = await form(sender: FakeSubmission()..fail = true);
    await create.submit();
    expect(create.savedAsDraft, isFalse);
    expect(store.rows, isEmpty);
    expect(create.error, isNotNull);
  });
  test(
    'disk save failure retains form and photos instead of claiming saved',
    () async {
      store.failSave = true;
      final create = await form();
      await create.submit();
      expect(create.savedAsDraft, isFalse);
      expect(create.photos, hasLength(3));
      expect(create.error, contains('belum tersimpan'));
    },
  );
  test(
    'offline duplicate check saves pending draft before any upload',
    () async {
      final create = CreateReportProvider(
        authorId: draftOwner,
        service: service,
        images: FakeImages(),
        locations: FakeLocations(),
        drafts: state,
        interactions: FakeInteractions()
          ..failure = const InteractionFailure(
            'Offline',
            isNetworkFailure: true,
          ),
      );
      addTearDown(create.dispose);
      await create.addPhotos(PhotoSource.camera);
      create.selectPosition(const LatLng(.92, 104.45));
      create.wasteType = WasteType.plastik;
      create.volume = WasteVolume.kecil;
      await create.submit();
      expect(create.savedAsDraft, isTrue);
      expect(store.rows.single.status, DraftStatus.pending);
      expect(service.requests, isEmpty);
    },
  );
}
