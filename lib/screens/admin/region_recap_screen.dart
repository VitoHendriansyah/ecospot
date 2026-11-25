import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/profile.dart';
import '../../models/region_recap.dart';
import '../../models/report.dart';
import '../../providers/auth_provider.dart';
import '../../providers/region_recap_provider.dart';
import '../../services/region_recap_service.dart';
import '../../services/report_export_service.dart';
import '../../widgets/region_recap_charts.dart';

class RegionRecapScreen extends StatefulWidget {
  const RegionRecapScreen({
    super.key,
    required this.service,
    this.viewerId,
    this.viewerScopeId,
  });
  final RegionRecapService service;
  final String? viewerId;
  final String? viewerScopeId;
  @override
  State<RegionRecapScreen> createState() => _RegionRecapScreenState();
}

class _RegionRecapScreenState extends State<RegionRecapScreen> {
  late final RegionRecapProvider _state;
  @override
  void initState() {
    super.initState();
    _state = RegionRecapProvider(widget.service);
    unawaited(_state.refresh());
  }

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider?>();
    final profile = auth?.profile;
    if (auth != null &&
        (auth.status != AuthStatus.ready ||
            profile?.role != UserRole.admin ||
            (widget.viewerId != null && profile?.id != widget.viewerId) ||
            (widget.viewerScopeId != null &&
                profile?.wilayahId != widget.viewerScopeId))) {
      return Scaffold(
        appBar: AppBar(title: const Text('Rekap wilayah')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Sesi atau cakupan berubah. Kembali dan buka ulang rekap.',
            ),
          ),
        ),
      );
    }
    return AnimatedBuilder(
      animation: _state,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: const Text('Rekap wilayah'),
          actions: [
            IconButton(
              tooltip: 'Muat ulang rekap',
              onPressed: _state.isLoading || _state.isExporting
                  ? null
                  : _state.refresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          child: RefreshIndicator(
            onRefresh: _state.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                if (_state.isLoading || _state.isExporting)
                  const LinearProgressIndicator(),
                if (_state.error != null) ...[
                  Text(
                    _state.error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  TextButton(
                    onPressed: _state.refresh,
                    child: const Text('Coba lagi'),
                  ),
                ],
                if (_state.data case final data?) ..._content(context, data),
                if (_state.data == null && _state.isLoading)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Memuat rekap wilayah…'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _content(BuildContext context, RegionRecap data) {
    const levels = ['kota', 'kecamatan', 'kelurahan'];
    final availableLevels = levels.skip(levels.indexOf(data.scope.level));
    return [
      Text(
        'Cakupan akun: ${data.scope.name} (${_levelLabel(data.scope.level)})',
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        key: ValueKey('recap-level-${data.groupLevel}'),
        initialValue: data.groupLevel,
        decoration: const InputDecoration(labelText: 'Tingkat rekap'),
        items: [
          for (final level in availableLevels)
            DropdownMenuItem(value: level, child: Text(_levelLabel(level))),
        ],
        onChanged: _state.isLoading || _state.isExporting
            ? null
            : (value) {
                if (value != null) unawaited(_state.selectLevel(value));
              },
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        key: ValueKey('recap-region-${data.selected.id}'),
        initialValue: data.selected.id,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Wilayah rekap'),
        items: [
          for (final region in data.regions.where(
            (r) => r.level == data.groupLevel,
          ))
            DropdownMenuItem(
              value: region.id,
              child: Text(
                '${region.name} (${_levelLabel(region.level)})',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: _state.isLoading || _state.isExporting
            ? null
            : (value) {
                if (value != null) unawaited(_state.selectRegion(value));
              },
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<RecapPeriod>(
        key: ValueKey('recap-period-${data.period.name}'),
        initialValue: data.period,
        decoration: const InputDecoration(labelText: 'Periode'),
        items: [
          for (final period in RecapPeriod.values)
            DropdownMenuItem(value: period, child: Text(period.label)),
        ],
        onChanged: _state.isLoading || _state.isExporting
            ? null
            : (value) {
                if (value != null) unawaited(_state.selectPeriod(value));
              },
      ),
      if (data.period == RecapPeriod.year) ...[
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          key: ValueKey('recap-year-${data.selectedYear}'),
          initialValue: data.selectedYear,
          decoration: const InputDecoration(labelText: 'Tahun'),
          hint: const Text('Belum ada data tahun'),
          items: [
            for (final year in data.years)
              DropdownMenuItem(value: year, child: Text('$year')),
          ],
          onChanged:
              _state.isLoading || _state.isExporting || data.years.isEmpty
              ? null
              : (value) {
                  if (value != null) unawaited(_state.selectYear(value));
                },
        ),
      ],
      const SizedBox(height: 12),
      _infoTitle(
        context,
        'Aturan periode',
        'Periode ditentukan oleh waktu pembuatan laporan (reports.created_at), dalam WIB (Asia/Jakarta). Batas awal termasuk, batas akhir tidak termasuk. Hari ini dimulai pukul 00.00 WIB. Periode 7/30 hari mencakup hari ini dan 6/29 hari sebelumnya. Semua menghitung seluruh riwayat yang berada dalam cakupan. Status adalah status laporan saat ini.',
      ),
      const Text(
        'Semua rekap dan durasi memakai laporan yang DIBUAT dalam periode ini, termasuk yang selesai di periode berikutnya. Status yang ditampilkan adalah status saat ini.',
      ),
      if (data.periodStart != null && data.periodEnd != null)
        Text(
          '${_wib(data.periodStart!)} sampai ${_wib(data.periodEnd!)} (batas akhir tidak termasuk).',
        ),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed:
            _state.isLoading ||
                _state.isExporting ||
                data.total == 0 ||
                widget.service is! RegionRecapExportService
            ? null
            : () => _state.export(
                context.read<CsvShareService?>() ?? ReportExportService(),
                canShare: () {
                  if (!mounted) return false;
                  final auth = context.read<AuthProvider?>();
                  return auth == null ||
                      (auth.status == AuthStatus.ready &&
                          auth.profile?.role == UserRole.admin &&
                          (widget.viewerId == null ||
                              auth.profile?.id == widget.viewerId) &&
                          (widget.viewerScopeId == null ||
                              auth.profile?.wilayahId == widget.viewerScopeId));
                },
              ),
        icon: const Icon(Icons.share_outlined),
        label: Text(
          _state.isExporting ? 'Menyiapkan CSV…' : 'Ekspor CSV sesuai filter',
        ),
      ),
      const Text(
        'Ekspor daftar laporan sesuai wilayah dan periode di atas, dengan tanggal dan batas periode dalam WIB.',
      ),
      if (data.unassignedCount > 0)
        Card(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              '${data.unassignedCount} laporan lama belum ditentukan wilayahnya; tidak termasuk rekap. Angka ini memakai semua periode.',
            ),
          ),
        ),
      const SizedBox(height: 20),
      _infoTitle(
        context,
        'Jumlah laporan dalam periode',
        'Jumlah laporan yang dibuat pada periode terpilih dan berada dalam wilayah yang dipilih. Setiap laporan dihitung satu kali. Ditolak ikut dihitung bagi admin yang berwenang. Laporan yang baru diketahui sampai kecamatan masuk kategori kelurahan belum ditentukan, bukan dibagi ke kelurahan secara perkiraan.',
      ),
      if (data.total == 0)
        const Text('Belum ada data', key: ValueKey('recap-empty-period'))
      else ...[
        Text(
          '${data.total} laporan',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            for (final status in ReportStatus.values)
              Text('${status.label}: ${data.count(status)}'),
          ],
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: [
              const DataColumn(label: Text('Wilayah')),
              for (final status in ReportStatus.values)
                DataColumn(label: Text(status.label), numeric: true),
              const DataColumn(label: Text('Total'), numeric: true),
            ],
            rows: [
              for (final row in data.rows)
                DataRow(
                  cells: [
                    DataCell(SizedBox(width: 165, child: Text(row.name))),
                    for (final status in ReportStatus.values)
                      DataCell(
                        Text(row.total == 0 ? '—' : '${row.count(status)}'),
                      ),
                    DataCell(
                      Text(row.total == 0 ? 'Belum ada data' : '${row.total}'),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 20),
      _infoTitle(
        context,
        'Waktu respons',
        'Rata-rata adalah jumlah durasi dibagi n; median adalah nilai tengah (dua nilai tengah dirata-ratakan bila n genap). n adalah jumlah laporan dalam kelompok waktu pembuatan terpilih dengan pasangan catatan status yang lengkap dan berurutan. Waktu tahap berasal dari catatan status_logs pertama untuk Baru, Diverifikasi, Diproses, dan Selesai. Pasangan yang belum lengkap atau berurutan terbalik tidak dihitung. Penyelesaian di luar periode tetap dihitung jika laporan dibuat dalam periode.',
      ),
      for (final key in _metricDefinitions.keys)
        _responseMetric(
          context,
          data.durations.where((metric) => metric.key == key).firstOrNull,
          key,
        ),
      const SizedBox(height: 12),
      _infoTitle(
        context,
        'Pernah diteruskan',
        'Jumlah laporan yang DIBUAT dalam periode terpilih dan pernah diteruskan oleh verifikator (aksi teruskan di report_routing_logs). Satu laporan tetap dihitung sekali meskipun diteruskan beberapa kali. Pemindahan oleh admin saja tidak dihitung sebagai penerusan.',
      ),
      Text(
        data.total == 0 ? 'Belum ada data' : '${data.forwardedCount} laporan',
      ),
      const SizedBox(height: 12),
      _infoTitle(
        context,
        'Menunggu verifikasi > 2 hari',
        'Jumlah laporan berstatus Baru dalam wilayah terpilih yang dibuat lebih dari 48 jam sebelum waktu server. Angka ini memakai SEMUA PERIODE dan tidak mengikuti filter periode. Tepat 48 jam belum termasuk.',
      ),
      Text(
        data.annual.isEmpty
            ? 'Belum ada data'
            : '${data.waitingVerificationCount} laporan',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const Text(
        'Semua periode · tidak mengikuti filter periode · lebih dari 48 jam sejak dibuat.',
      ),
      const SizedBox(height: 20),
      _infoTitle(
        context,
        'Perbandingan antar tahun',
        'Grafik batang bertumpuk menghitung laporan menurut tahun PEMBUATAN dalam WIB dan status saat ini. Grafik memakai seluruh tahun yang memiliki laporan di wilayah terpilih, tidak mengikuti filter periode. Angka per status tersedia di bawah setiap batang dan melalui pembaca layar.',
      ),
      const Text(
        'Seluruh tahun pada wilayah terpilih · tidak mengikuti filter periode.',
      ),
      const SizedBox(height: 12),
      RegionRecapBars(
        rows: [
          for (final row in data.annual)
            RecapBarData('${row.year}', row.total, row.counts),
        ],
      ),
      if (data.period == RecapPeriod.year) ...[
        const SizedBox(height: 20),
        _infoTitle(
          context,
          'Rincian per bulan${data.selectedYear == null ? '' : ' ${data.selectedYear}'}',
          'Laporan dikelompokkan berdasarkan bulan pembuatan Januari sampai Desember dalam tahun terpilih, memakai WIB dan status saat ini. Bulan yang tidak memiliki laporan ditandai Belum ada data.',
        ),
        const SizedBox(height: 12),
        RegionRecapBars(
          rows: [
            for (final row in data.monthly)
              RecapBarData(_months[row.month - 1], row.total, row.counts),
          ],
        ),
      ],
    ];
  }

  Widget _responseMetric(
    BuildContext context,
    ResponseMetric? metric,
    String key,
  ) {
    final definition = _metricDefinitions[key]!;
    return Card(
      key: ValueKey('response-metric-$key'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _infoTitle(context, definition.$1, definition.$2),
            if (metric == null || metric.n == 0)
              const Text('Belum ada data')
            else ...[
              Text('Rata-rata: ${formatRecapDuration(metric.meanSeconds)}'),
              Text('Median: ${formatRecapDuration(metric.medianSeconds)}'),
            ],
            Text(
              'n = ${metric?.n ?? 0} laporan dengan pasangan log yang valid',
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoTitle(BuildContext context, String title, String definition) =>
      Row(
        children: [
          Expanded(
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          IconButton(
            tooltip: 'Definisi $title',
            icon: const Icon(Icons.info_outline),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: Text(title),
                content: SingleChildScrollView(child: Text(definition)),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Tutup'),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
}

String _levelLabel(String value) => switch (value) {
  'kota' => 'Kota',
  'kecamatan' => 'Kecamatan',
  'kelurahan' => 'Kelurahan',
  _ => value,
};

String _wib(DateTime value) {
  // Display only; filtering boundaries always come from the SQL period function.
  final date = value.toUtc().add(const Duration(hours: 7));
  String pad(int value) => value.toString().padLeft(2, '0');
  return '${date.day} ${_months[date.month - 1]} ${date.year}, ${pad(date.hour)}.${pad(date.minute)} WIB';
}

String formatRecapDuration(double? seconds) {
  if (seconds == null || !seconds.isFinite || seconds < 0) {
    return 'Belum ada data';
  }
  if (seconds == 0) return '0 detik';
  if (seconds < 1) return 'kurang dari 1 detik';
  final value = Duration(seconds: seconds.round());
  if (value.inDays > 0) {
    return '${value.inDays} hari ${value.inHours.remainder(24)} jam';
  }
  if (value.inHours > 0) {
    return '${value.inHours} jam ${value.inMinutes.remainder(60)} menit';
  }
  if (value.inMinutes > 0) {
    return '${value.inMinutes} menit ${value.inSeconds.remainder(60)} detik';
  }
  return '${value.inSeconds} detik';
}

const _months = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];
const _metricDefinitions = {
  'created_verified': (
    'Dibuat → diverifikasi',
    'Selisih waktu catatan Baru dan Diverifikasi pertama pada laporan yang dibuat dalam periode terpilih. Hanya pasangan waktu lengkap dan tidak negatif yang dihitung.',
  ),
  'verified_processing': (
    'Diverifikasi → mulai diproses',
    'Selisih waktu catatan Diverifikasi dan Diproses pertama. Laporan tetap dipilih berdasarkan waktu pembuatannya, bukan waktu mulai ditangani.',
  ),
  'processing_completed': (
    'Mulai diproses → selesai',
    'Selisih waktu catatan Diproses dan Selesai pertama. Laporan yang belum memiliki kedua catatan tidak masuk n.',
  ),
  'created_completed': (
    'Dibuat → selesai',
    'Selisih waktu catatan Baru dan Selesai pertama. Penyelesaian di periode berikutnya tetap masuk jika laporan DIBUAT dalam periode yang dipilih.',
  ),
};
