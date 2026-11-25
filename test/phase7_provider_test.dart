import 'dart:async';

import 'package:ecospot/models/comment.dart';
import 'package:ecospot/models/report.dart';
import 'package:ecospot/models/report_submission.dart';
import 'package:ecospot/providers/create_report_provider.dart';
import 'package:ecospot/providers/report_interaction_provider.dart';
import 'package:ecospot/services/image_service.dart';
import 'package:ecospot/services/report_interaction_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'create_report_provider_test.dart'
    show FakeImages, FakeLocations, FakeSubmission;
import 'report_read_service_test.dart' show detailRow;
import 'report_interaction_service_test.dart' show commentRow;

class FakeInteractions implements ReportInteractionService {
  int count = 2;
  bool supported = false;
  List<Report> nearby = [];
  List<ReportComment> comments = [];
  int supportCalls = 0;
  int nearbyCalls = 0;
  int loadCalls = 0;
  LatLng? checkedPosition;
  Object? failure;
  Completer<SupportResult>? pendingSupport;
  Completer<List<Report>>? pendingNearby;
  final commentAttempts = <Map<String, String>>[];
  Report get report =>
      Report.fromJson({...detailRow('report'), 'support_count': count});
  @override
  Future<ReportInteractionsData> loadInteractions(String reportId) async {
    loadCalls++;
    if (failure != null) throw failure!;
    return ReportInteractionsData(
      report: report,
      hasSupported: supported,
      comments: comments,
    );
  }

  @override
  Future<SupportResult> supportReport(String reportId) async {
    supportCalls++;
    if (pendingSupport != null) return pendingSupport!.future;
    if (failure != null) throw failure!;
    final already = supported;
    if (!supported) count++;
    supported = true;
    return SupportResult(report: report, alreadySupported: already);
  }

  @override
  Future<ReportComment> addComment({
    required String id,
    required String reportId,
    required String authorId,
    required String text,
  }) async {
    commentAttempts.add({'id': id, 'text': text});
    if (failure != null) throw failure!;
    final saved = ReportComment.fromJson(
      commentRow(id: id, text: text, owner: authorId),
    );
    comments = [saved, ...comments];
    return saved;
  }

  @override
  Future<List<Report>> nearbyReports(LatLng position) async {
    nearbyCalls++;
    checkedPosition = position;
    if (pendingNearby != null) return pendingNearby!.future;
    if (failure != null) throw failure!;
    return nearby;
  }
}

void main() {
  group('detail interactions', () {
    test(
      'counter from server, second press is friendly and sends no duplicate',
      () async {
        final service = FakeInteractions();
        final state = ReportInteractionProvider(service, 'report', 'owner');
        addTearDown(state.dispose);
        await state.load();
        expect(state.report!.supportCount, 2);
        await state.support();
        expect(state.report!.supportCount, 3);
        await state.support();
        expect(state.message, 'Anda sudah mendukung laporan ini.');
        expect(service.supportCalls, 1);
      },
    );
    test(
      'pending support blocks double tap and disposal ignores late result',
      () async {
        final service = FakeInteractions()..pendingSupport = Completer();
        final state = ReportInteractionProvider(service, 'report', 'owner');
        final pending = state.support();
        await state.support();
        expect(service.supportCalls, 1);
        state.dispose();
        service.pendingSupport!.complete(
          SupportResult(report: service.report, alreadySupported: false),
        );
        await pending;
        expect(state.report, isNull);
      },
    );
    test('comments require 1-500 code points; 500 accepted and newest ordered first', () async {
      final service = FakeInteractions()
        ..comments = [
          ReportComment.fromJson({
            ...commentRow(id: 'older'),
            'created_at': '2026-10-20T10:00:00Z',
          }),
        ];
      final state = ReportInteractionProvider(service, 'report', 'owner');
      addTearDown(state.dispose);
      await state.load();
      for (final text in [' ', 'x' * 501, List.filled(501, '😀').join()]) {
        state.draft = text;
        expect(await state.sendComment(), isFalse);
      }
      expect(service.commentAttempts, isEmpty);
      state.draft = 'x' * 500;
      expect(await state.sendComment(), isTrue);
      expect(state.comments.first.text.length, 500);
      expect(state.comments.last.id, 'older');
      expect(state.draft, isEmpty);
    });
    test(
      'failed comment retains immutable ID/text for retry and no raw error',
      () async {
        final service = FakeInteractions()
          ..failure = StateError('private message');
        final state = ReportInteractionProvider(service, 'report', 'owner')
          ..draft = 'Komentar uji';
        addTearDown(state.dispose);
        expect(await state.sendComment(), isFalse);
        expect(state.error, isNot(contains('private')));
        expect(state.hasPendingComment, isTrue);
        expect(state.draft, 'Komentar uji');
        service.failure = null;
        expect(await state.sendComment(), isTrue);
        expect(service.commentAttempts[0], service.commentAttempts[1]);
        expect(state.comments, hasLength(1));
      },
    );
  });

  group('duplicate check before submission', () {
    late FakeInteractions interactions;
    late FakeSubmission submission;
    late CreateReportProvider state;
    setUp(() async {
      interactions = FakeInteractions();
      submission = FakeSubmission();
      state = CreateReportProvider(
        authorId: 'owner',
        service: submission,
        images: FakeImages(),
        locations: FakeLocations(),
        interactions: interactions,
      );
      await state.addPhotos(PhotoSource.gallery);
      state.selectPosition(const LatLng(.92, 104.45));
      state.wasteType = WasteType.plastik;
      state.volume = WasteVolume.kecil;
    });
    tearDown(() => state.dispose());
    test(
      'no nearby result submits after RPC and correct selected coordinates',
      () async {
        expect(await state.submit(), isNotNull);
        expect(interactions.checkedPosition, const LatLng(.92, 104.45));
        expect(interactions.nearbyCalls, 1);
        expect(submission.requests, hasLength(1));
      },
    );
    test(
      'support choice records support without uploading or creating report',
      () async {
        interactions.nearby = [interactions.report];
        expect(
          await state.submit(
            chooseDuplicate: (_) async =>
                const DuplicateChoice.support('report'),
          ),
          isNull,
        );
        expect(interactions.supportCalls, 1);
        expect(state.supportedReport!.supportCount, 3);
        expect(submission.requests, isEmpty);
      },
    );
    test('keep sending is allowed and failed send retry reuses ID without checking against itself', () async {
      interactions.nearby = [interactions.report];
      submission.fail = true;
      var dialogs = 0;
      await state.submit(
        chooseDuplicate: (_) async {
          dialogs++;
          return const DuplicateChoice.keepSending();
        },
      );
      submission.fail = false;
      expect(await state.submit(), isNotNull);
      expect(dialogs, 1);
      expect(interactions.nearbyCalls, 1);
      expect(submission.requests[0].id, submission.requests[1].id);
    });
    test('cancel keeps photos/location editable; failed RPC does not silently bypass check', () async {
      interactions.nearby = [interactions.report];
      await state.submit(chooseDuplicate: (_) async => null);
      expect(state.locked, isFalse);
      expect(state.photos, hasLength(3));
      interactions.failure = const InteractionFailure(
        'Pemeriksaan lokasi gagal.',
      );
      await state.submit();
      expect(state.error, 'Pemeriksaan lokasi gagal.');
      expect(submission.requests, isEmpty);
      interactions.failure = null;
      interactions.nearby = [];
      expect(await state.submit(), isNotNull);
      expect(interactions.nearbyCalls, 3);
    });
    test(
      'checking and dialog lock pin and double submit until a decision',
      () async {
        interactions.nearby = [interactions.report];
        final decision = Completer<DuplicateChoice?>();
        final pending = state.submit(chooseDuplicate: (_) => decision.future);
        await Future<void>.delayed(Duration.zero);
        state.selectPosition(const LatLng(1, 100));
        expect(state.position, const LatLng(.92, 104.45));
        expect(await state.submit(), isNull);
        decision.complete(const DuplicateChoice.keepSending());
        expect(await pending, isNotNull);
        expect(interactions.nearbyCalls, 1);
        expect(submission.requests, hasLength(1));
      },
    );
  });
}
