import '../models/draft.dart';
import '../models/report_submission.dart';

abstract interface class DraftStore {
  Future<List<Draft>> list(String authorId);
  Future<Draft> save(
    ReportSubmission submission, {
    required bool duplicateCheckComplete,
  });
  Future<ReportSubmission> read(Draft draft);
  Future<void> setStatus(Draft draft, DraftStatus status);
  Future<void> delete(Draft draft);
}

abstract interface class DraftQueue {
  Future<void> enqueue(
    ReportSubmission submission, {
    required bool duplicateCheckComplete,
  });
}

abstract interface class WilayahDraftStore {
  Future<void> setWilayah(Draft draft, String wilayahId);
}

class DraftFailure implements Exception {
  const DraftFailure(this.message);
  final String message;
}
