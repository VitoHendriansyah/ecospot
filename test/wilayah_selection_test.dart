import 'dart:async';

import 'package:ecospot/models/wilayah.dart';
import 'package:ecospot/providers/wilayah_selection.dart';
import 'package:ecospot/services/wilayah_service.dart';
import 'package:ecospot/widgets/wilayah_fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

const regions = [
  Wilayah(
    id: 'k1',
    name: 'Bukit Bestari',
    level: 'kecamatan',
    code: '21.72.04',
  ),
  Wilayah(
    id: 'k2',
    name: 'Tanjungpinang Timur',
    level: 'kecamatan',
    code: '21.72.02',
  ),
  Wilayah(
    id: 'a',
    name: 'Tanjungpinang Timur',
    level: 'kelurahan',
    code: '21.72.04.1001',
    parentId: 'k1',
  ),
  Wilayah(
    id: 'b',
    name: 'Air Raja',
    level: 'kelurahan',
    code: '21.72.02.1003',
    parentId: 'k2',
  ),
];

class FakeWilayah implements WilayahService {
  int calls = 0;
  List<String> found = ['a'];
  Completer<List<String>>? pending;
  @override
  Future<List<Wilayah>> loadWilayah() async => regions;
  @override
  Future<List<String>> findWilayah(LatLng point) async {
    calls++;
    return pending == null ? found : pending!.future;
  }

  @override
  Future<void> setReportWilayah(String reportId, String wilayahId) async {}
}

void main() {
  testWidgets(
    'debounced interior match fills parent by ID and newer pin invalidates selection',
    (tester) async {
      final service = FakeWilayah();
      final state = WilayahSelection(service);
      addTearDown(state.dispose);
      await state.load();
      state.positionChanged(const LatLng(.92, 104.45));
      state.positionChanged(const LatLng(.921, 104.451));
      await tester.pump(const Duration(milliseconds: 449));
      expect(service.calls, 0);
      await tester.pump(const Duration(milliseconds: 1));
      expect(service.calls, 1);
      expect(state.kecamatanId, 'k1');
      expect(state.kelurahanId, 'a');
      state.positionChanged(const LatLng(0, 0));
      expect(state.kelurahanId, isNull);
      state.selectKecamatan('k2');
      state.selectKelurahan('b');
      await tester.pump(const Duration(seconds: 1));
      expect(service.calls, 1);
      expect(state.kelurahanId, 'b');
    },
  );
  testWidgets(
    'outside or boundary requires manual selection; does not choose arbitrary first',
    (tester) async {
      final service = FakeWilayah();
      final state = WilayahSelection(service);
      addTearDown(state.dispose);
      await state.load();
      for (final result in [
        <String>[],
        ['a', 'b'],
      ]) {
        service.found = result;
        state.positionChanged(const LatLng(0, 0));
        await tester.pump(const Duration(milliseconds: 450));
        expect(state.kelurahanId, isNull);
        expect(
          state.message,
          contains(result.isEmpty ? 'di luar poligon' : 'perbatasan'),
        );
      }
    },
  );
  testWidgets(
    'late response never overwrites a manual correction, including after dispose',
    (tester) async {
      final service = FakeWilayah()..pending = Completer();
      final state = WilayahSelection(service);
      await state.load();
      state.positionChanged(const LatLng(.92, 104.45));
      await tester.pump(const Duration(milliseconds: 450));
      state.selectKecamatan('k2');
      state.selectKelurahan('b');
      service.pending!.complete(['a']);
      await tester.pump();
      expect(state.kelurahanId, 'b');
      state.positionChanged(const LatLng(.93, 104.46));
      state.dispose();
      await tester.pump(const Duration(seconds: 1));
      expect(service.calls, 1);
    },
  );
  testWidgets('fields require kelurahan and use cascading choices', (
    tester,
  ) async {
    final state = WilayahSelection(FakeWilayah());
    await state.load();
    addTearDown(state.dispose);
    final form = GlobalKey<FormState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Form(
            key: form,
            child: WilayahFields(selection: state),
          ),
        ),
      ),
    );
    expect(form.currentState!.validate(), false);
    await tester.pump();
    expect(find.text('Pilih kelurahan.'), findsOneWidget);
    state.selectKecamatan('k1');
    state.selectKelurahan('a');
    await tester.pump();
    expect(form.currentState!.validate(), true);
    state.selectKecamatan('k2');
    await tester.pump();
    expect(state.kelurahanId, isNull);
  });
}
