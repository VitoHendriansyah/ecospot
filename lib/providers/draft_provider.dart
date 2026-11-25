import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/draft.dart';
import '../models/profile.dart';
import '../models/report.dart';
import '../models/report_submission.dart';
import '../services/connectivity_service.dart';
import '../services/draft_store.dart';
import '../services/report_interaction_service.dart';
import '../services/report_service.dart';
import '../services/report_submission_service.dart';
import 'auth_provider.dart';

typedef DuplicateResolver = Future<DuplicateChoice?> Function(
  List<Report> reports,
);

class DraftProvider extends ChangeNotifier implements DraftQueue {
  DraftProvider(
    this._store,
    this._network,
    this._service,
    this._auth, {
    this.interactions,
  }) {
    _auth.addListener(_authChanged);
    _connection = _network.changes.listen(
      (_) {
        _debounce?.cancel();
        _debounce = Timer(
          const Duration(milliseconds: 500),
          () => unawaited(resume()),
        );
      },
      onError: (Object _, StackTrace stack) {
        error = 'Koneksi belum dapat diperiksa. Draf tetap disimpan.';
        _notify();
      },
    );
    _authChanged();
  }
  final DraftStore _store;
  final NetworkMonitor _network;
  final ReportSubmissionService _service;
  final AuthProvider _auth;
  final ReportInteractionService? interactions;
  StreamSubscription<bool>? _connection;
  Timer? _debounce;
  List<Draft> drafts = const [];
  String? authorId;
  String? error;
  String? message;
  bool isLoading = false;
  bool isSyncing = false;
  bool _online = false;
  bool _disposed = false;
  bool _again = false;
  bool _editing = false;
  int _revision = 0;
  int completed = 0;
  bool get isBusy => isSyncing || _editing;
  bool get canSync => _eligible;
  bool get _eligible =>
      !_disposed &&
      authorId != null &&
      !_auth.isBusy &&
      _auth.status == AuthStatus.ready &&
      _auth.profile?.id == authorId &&
      _auth.profile?.role == UserRole.warga;
  bool _current(String id, int revision) =>
      !_disposed &&
      authorId == id &&
      _auth.sessionUserId == id &&
      revision == _revision;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _authChanged() {
    if (_disposed) return;
    final id = _auth.sessionUserId;
    if (id != authorId) {
      authorId = id;
      _revision++;
      drafts = const [];
      error = null;
      message = null;
      if (id != null) unawaited(_activate(id, _revision));
      _notify();
    } else if (_eligible) {
      unawaited(resume());
    }
  }

  Future<void> _activate(String id, int revision) async {
    await reload();
    if (_current(id, revision)) await resume();
  }

  Future<void> reload() async {
    final id = authorId;
    if (id == null || _disposed) return;
    final revision = _revision;
    isLoading = true;
    _notify();
    try {
      final rows = await _store.list(id);
      if (_current(id, revision)) drafts = List.unmodifiable(rows);
    } catch (failure) {
      if (_current(id, revision)) {
        error = failure is DraftFailure
            ? failure.message
            : 'Draf belum dapat dimuat. Coba lagi.';
      }
    } finally {
      if (_current(id, revision)) {
        isLoading = false;
        _notify();
      }
    }
  }

  Future<void> resume() async {
    final id = authorId;
    final revision = _revision;
    if (id == null || _disposed) return;
    _online = await _network.hasNetwork();
    if (!_current(id, revision)) return;
    if (_online && _auth.status == AuthStatus.profileError && !_auth.isBusy) {
      unawaited(_auth.reloadProfile());
    }
    if (_online && _eligible) await synchronize();
  }

  @override
  Future<void> enqueue(
    ReportSubmission submission, {
    required bool duplicateCheckComplete,
  }) async {
    final id = authorId;
    final revision = _revision;
    if (id != submission.authorId ||
        _auth.sessionUserId != submission.authorId ||
        _disposed) {
      throw const DraftFailure(
        'Sesi berubah. Kembali ke akun pelapor sebelum menyimpan draf.',
      );
    }
    await _store.save(
      submission,
      duplicateCheckComplete: duplicateCheckComplete,
    );
    if (!_current(id!, revision)) return;
    message = 'Disimpan sebagai draf';
    await reload();
    // Retry only when the platform still reports a network; HTTP remains authoritative.
    unawaited(resume());
  }

  Future<void> synchronize() async {
    if (!_eligible || !_online || _editing) return;
    if (isSyncing) {
      _again = true;
      return;
    }
    isSyncing = true;
    error = null;
    _notify();
    try {
      do {
        _again = false;
        final id = authorId!;
        final revision = _revision;
        final rows = await _store.list(id);
        for (final draft in rows) {
          if (!_current(id, revision) || !_eligible || !_online) break;
          if (draft.status == DraftStatus.review) continue;
          final proceed = await _send(draft, revision);
          if (!proceed) break;
        }
        if (_current(id, revision)) await reload();
      } while (_again && _eligible && _online);
    } catch (failure) {
      error = _friendly(failure);
    } finally {
      isSyncing = false;
      _notify();
    }
  }

  String _friendly(Object failure) => switch (failure) {
    DraftFailure() => failure.message,
    ReportFailure() => failure.message,
    InteractionFailure() => failure.message,
    _ =>
      'Draf belum dapat dikirim. Data tetap disimpan. Coba lagi saat online.',
  };

  Future<bool> _send(
    Draft draft,
    int revision, {
    DuplicateResolver? chooseDuplicate,
  }) async {
    bool current() => _current(draft.authorId, revision) && _eligible;
    try {
      final submission = await _store.read(draft);
      if (!current()) return false;
      if (draft.status != DraftStatus.ready) {
        final nearby = interactions == null
            ? <Report>[]
            : await interactions!.nearbyReports(draft.position);
        if (!current()) return false;
        if (nearby.isNotEmpty) {
          await _store.setStatus(draft, DraftStatus.review);
          if (!current()) return false;
          if (chooseDuplicate == null) return true;
          final choice = await chooseDuplicate(List.unmodifiable(nearby));
          if (!current() || choice == null) return false;
          if (choice.reportId != null) {
            if (!nearby.any((report) => report.id == choice.reportId)) {
              throw const DraftFailure('Pilih laporan dari daftar terdekat.');
            }
            final result = await interactions!.supportReport(choice.reportId!);
            if (!current()) return false;
            await _store.delete(draft);
            if (!current()) return false;
            message = result.message;
            completed++;
            _notify();
            return true;
          }
        }
        // Persist before any upload/RPC. Unknown responses must retry same IDs,
        // not rediscover their own already-committed report as a duplicate.
        await _store.setStatus(draft, DraftStatus.ready);
      }
      if (!current()) return false;
      await _service.submitReport(submission, onProgress: (_) {});
      if (!current()) return false;
      await _store.delete(draft);
      if (!current()) return false;
      completed++;
      message = 'Draf berhasil dikirim.';
      _notify();
      return true;
    } catch (failure) {
      if (current()) {
        error = _friendly(failure);
        _notify();
        // A damaged local draft stays available for review/removal, while the
        // next healthy draft can still sync. Network/server failures stop a batch.
        return failure is DraftFailure ||
            (failure is ReportFailure &&
                failure.message ==
                    'Pilih wilayah draf lama di Riwayat, lalu coba kirim lagi.');
      }
      return false;
    }
  }

  Future<void> review(Draft draft, DuplicateResolver chooseDuplicate) async {
    if (isBusy || !_eligible || draft.authorId != authorId) return;
    isSyncing = true;
    error = null;
    final revision = _revision;
    _notify();
    try {
      await _send(draft, revision, chooseDuplicate: chooseDuplicate);
    } finally {
      if (_current(draft.authorId, revision)) await reload();
      isSyncing = false;
      _notify();
      if (_again && _eligible) {
        _again = false;
        unawaited(resume());
      }
    }
  }

  Future<void> setWilayah(Draft draft, String wilayahId) async {
    final store = _store;
    if (isBusy ||
        !_eligible ||
        draft.authorId != authorId ||
        store is! WilayahDraftStore) {
      return;
    }
    _editing = true;
    try {
      await (store as WilayahDraftStore).setWilayah(draft, wilayahId);
      if (draft.authorId == authorId) await reload();
    } catch (failure) {
      error = _friendly(failure);
    } finally {
      _editing = false;
      _notify();
    }
  }

  Future<void> remove(Draft draft) async {
    if (isBusy || _disposed || draft.authorId != authorId) return;
    _editing = true;
    error = null;
    final revision = _revision;
    _notify();
    try {
      await _store.delete(draft);
      if (_current(draft.authorId, revision)) await reload();
    } catch (failure) {
      if (_current(draft.authorId, revision)) error = _friendly(failure);
    } finally {
      _editing = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _revision++;
    _auth.removeListener(_authChanged);
    _debounce?.cancel();
    unawaited(_connection?.cancel());
    super.dispose();
  }
}
