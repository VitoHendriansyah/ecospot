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
import '../../widgets/status_marker.dart';

enum _RecapSection { summary, trends, response }

class RegionRecapScreen extends StatefulWidget {
  const RegionRecapScreen({
    super.key,
    required this.service,
    this.viewerId,
    this.viewerScopeId,
    this.embedded = false,
    this.publicMode = false,
  });
  final RegionRecapService service;
  final String? viewerId;
  final String? viewerScopeId;
  final bool embedded;
  final bool publicMode;
  @override
  State<RegionRecapScreen> createState() => _RegionRecapScreenState();
}

class _RegionRecapScreenState extends State<RegionRecapScreen> {
  late final RegionRecapProvider _state;
  _RecapSection _section = _RecapSection.summary;
  bool get _busy => _state.isLoading || _state.isExporting;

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

  bool _canShare() {
    if (!mounted) return false;
    final auth = context.read<AuthProvider?>();
    return auth == null ||
        (auth.status == AuthStatus.ready &&
            auth.profile?.role == UserRole.admin &&
            (widget.viewerId == null || auth.profile?.id == widget.viewerId) &&
            (widget.viewerScopeId == null ||
                auth.profile?.wilayahId == widget.viewerScopeId));
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider?>();
    final profile = auth?.profile;
    if (!widget.publicMode &&
        auth != null &&
        (auth.status != AuthStatus.ready ||
            profile?.role != UserRole.admin ||
            (widget.viewerId != null && profile?.id != widget.viewerId) ||
            (widget.viewerScopeId != null &&
                profile?.wilayahId != widget.viewerScopeId))) {
      const message = Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Sesi atau cakupan berubah. Kembali dan buka ulang rekap.',
          ),
        ),
      );
      return widget.embedded
          ? message
          : Scaffold(
              appBar: AppBar(title: const Text('Rekap wilayah')),
              body: message,
            );
    }
    return AnimatedBuilder(
      animation: _state,
      builder: (context, _) {
        final content = SafeArea(
          top: !widget.embedded,
          bottom: !widget.embedded,
          child: RefreshIndicator(
            onRefresh: _state.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                if (widget.embedded)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Rekap wilayah',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      _refreshButton(),
                    ],
                  ),
                if (_busy) const LinearProgressIndicator(),
                if (_state.error != null)
                  Card(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _state.error!,
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onErrorContainer,
                            ),
                          ),
                          TextButton(
                            onPressed: _busy ? null : _state.refresh,
                            child: const Text('Coba lagi'),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (_state.data case final data?) ..._content(context, data),
                if (_state.data == null && _state.isLoading)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Memuat rekap wilayah…'),
                  ),
              ],
            ),
          ),
        );
        return widget.embedded
            ? content
            : Scaffold(
                appBar: AppBar(
                  title: const Text('Rekap wilayah'),
                  actions: [_refreshButton()],
                ),
                body: content,
              );
      },
    );
  }

  Widget _refreshButton() => IconButton(
    tooltip: 'Muat ulang rekap',
    onPressed: _busy ? null : _state.refresh,
    icon: const Icon(Icons.refresh),
  );

  List<Widget> _content(BuildContext context, RegionRecap data) => [
    const SizedBox(height: 8),
    Text(
      '${widget.publicMode ? 'Wilayah publik' : 'Cakupan akun'}: ${data.scope.name} (${_levelLabel(data.scope.level)})',
      style: Theme.of(context).textTheme.bodySmall,
    ),
    const SizedBox(height: 12),
    _filters(context, data),
    const SizedBox(height: 16),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final section in _RecapSection.values)
          ChoiceChip(
            key: ValueKey('recap-section-${section.name}'),
            label: Text(switch (section) {
              _RecapSection.summary => 'Ringkasan',
              _RecapSection.trends => 'Tren',
              _RecapSection.response => 'Waktu respons',
            }),
            selected: _section == section,
            onSelected: (_) => setState(() => _section = section),
          ),
      ],
    ),
    const SizedBox(height: 16),
    Text(
      _section == _RecapSection.trends
          ? data.selected.name
          : '${data.selected.name} · ${data.period.label}${data.period == RecapPeriod.year && data.selectedYear != null ? ' ${data.selectedYear}' : ''}',
      style: Theme.of(context).textTheme.titleMedium,
    ),
    const SizedBox(height: 4),
    Text(
      _section == _RecapSection.trends
          ? 'Tren berdasarkan tahun pembuatan (WIB), dengan status saat ini.'
          : 'Berdasarkan tanggal laporan dibuat (WIB), dengan status saat ini.',
    ),
    const SizedBox(height: 16),
    ...switch (_section) {
      _RecapSection.summary => _summary(context, data),
      _RecapSection.trends => _trends(context, data),
      _RecapSection.response => _response(context, data),
    },
  ];

  Widget _filters(BuildContext context, RegionRecap data) {
    const levels = ['kota', 'kecamatan', 'kelurahan'];
    final availableLevels = levels.skip(levels.indexOf(data.scope.level));
    final regions = data.regions.where((r) => r.level == data.groupLevel);
    InputDecoration decoration(String label) => InputDecoration(
      labelText: label,
      filled: true,
      fillColor: Theme.of(context).colorScheme.surface,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: const PageStorageKey('recap-filters'),
        initiallyExpanded: true,
        maintainState: true,
        shape: const Border(),
        collapsedShape: const Border(),
        leading: const Icon(Icons.tune),
        title: const Text('Filter rekap'),
        subtitle: Text(
          '${_levelLabel(data.groupLevel)} · ${data.period.label}',
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        children: [
          DropdownButtonFormField<String>(
            key: ValueKey('recap-level-${data.groupLevel}'),
            initialValue: data.groupLevel,
            isExpanded: true,
            decoration: decoration('Tingkat rekap'),
            items: [
              for (final level in availableLevels)
                DropdownMenuItem(value: level, child: Text(_levelLabel(level))),
            ],
            onChanged: _busy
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
            disabledHint: Text(
              data.selected.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
            ),
            decoration: decoration('Wilayah rekap'),
            items: [
              for (final region in regions)
                DropdownMenuItem(
                  value: region.id,
                  child: Text(
                    region.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: _busy || regions.length < 2
                ? null
                : (value) {
                    if (value != null) unawaited(_state.selectRegion(value));
                  },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<RecapPeriod>(
            key: ValueKey('recap-period-${data.period.name}'),
            initialValue: data.period,
            isExpanded: true,
            decoration: decoration('Periode'),
            items: [
              for (final period in RecapPeriod.values)
                DropdownMenuItem(value: period, child: Text(period.label)),
            ],
            onChanged: _busy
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
              decoration: decoration('Tahun'),
              hint: const Text('Belum ada data tahun'),
              items: [
                for (final year in data.years)
                  DropdownMenuItem(value: year, child: Text('$year')),
              ],
              onChanged: _busy || data.years.isEmpty
                  ? null
                  : (value) {
                      if (value != null) unawaited(_state.selectYear(value));
                    },
            ),
          ],
          _infoTitle(
            context,
            'Aturan periode',
            'Periode mengikuti tanggal laporan dibuat dalam WIB (Asia/Jakarta). Hari ini dimulai pukul 00.00. Periode 7/30 hari mencakup hari ini dan 6/29 hari sebelumnya. Batas awal termasuk, batas akhir tidak termasuk. Laporan yang selesai di periode berikutnya tetap dihitung jika dibuat dalam periode terpilih. Status yang ditampilkan adalah status saat ini.',
          ),
          if (data.periodStart != null && data.periodEnd != null)
            Text(
              '${_wib(data.periodStart!)} sampai ${_wib(data.periodEnd!)} (batas akhir tidak termasuk).',
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
  }

  List<Widget> _summary(BuildContext context, RegionRecap data) => [
    Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _infoTitle(
              context,
              'Jumlah laporan dalam periode',
              'Laporan yang dibuat dalam periode dan wilayah terpilih beserta turunannya. Setiap laporan dihitung sekali, termasuk Ditolak dalam angka agregat. Laporan tanpa wilayah tidak termasuk rekap.',
            ),
            if (data.total == 0)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Belum ada data',
                  key: ValueKey('recap-empty-period'),
                ),
              )
            else ...[
              Text(
                '${data.total} laporan',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 16),
              for (final status in ReportStatus.values)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Icon(
                        Icons.circle,
                        size: 12,
                        color: reportStatusColor(status),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(status.label)),
                      Text(
                        '${data.count(status)}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    ),
    if (data.rows.length > 1) ...[
      const SizedBox(height: 12),
      Card(
        margin: EdgeInsets.zero,
        child: ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          title: const Text('Rincian wilayah'),
          childrenPadding: const EdgeInsets.all(16),
          children: [
            for (final row in data.rows)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(row.name),
                subtitle: Text(
                  row.total == 0
                      ? 'Belum ada data'
                      : [
                          for (final status in ReportStatus.values)
                            '${status.label} ${row.count(status)}',
                        ].join(' · '),
                ),
                trailing: Text('${row.total}'),
              ),
          ],
        ),
      ),
    ],
    if (!widget.publicMode && data.unassignedCount > 0) ...[
      const SizedBox(height: 12),
      Text(
        '${data.unassignedCount} laporan lama belum ditentukan wilayahnya; tidak termasuk rekap. Angka ini memakai semua periode.',
      ),
    ],
    if (!widget.publicMode) ...[
      const SizedBox(height: 16),
      FilledButton.icon(
        key: const ValueKey('recap-export'),
        onPressed:
            _busy ||
                data.total == 0 ||
                widget.service is! RegionRecapExportService
            ? null
            : () => _state.export(
                context.read<CsvShareService?>() ?? ReportExportService(),
                canShare: _canShare,
              ),
        icon: const Icon(Icons.file_download_outlined),
        label: Text(
          _state.isExporting ? 'Menyiapkan CSV…' : 'Ekspor CSV sesuai filter',
        ),
      ),
      const SizedBox(height: 4),
      Text(
        'Daftar laporan sesuai wilayah dan periode yang dipilih.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  ];

  List<Widget> _trends(BuildContext context, RegionRecap data) => [
    _sectionCard(context, [
      _infoTitle(
        context,
        'Perbandingan antar tahun',
        'Jumlah laporan menurut tahun pembuatan dalam WIB, dibagi berdasarkan status saat ini. Memakai seluruh tahun dengan data pada wilayah terpilih, tidak mengikuti filter periode.',
      ),
      const Text(
        'Seluruh tahun pada wilayah terpilih · tidak mengikuti filter periode.',
      ),
      const SizedBox(height: 16),
      RegionRecapBars(
        rows: [
          for (final row in data.annual)
            RecapBarData('${row.year}', row.total, row.counts),
        ],
      ),
    ]),
    const SizedBox(height: 12),
    if (data.period == RecapPeriod.year)
      _sectionCard(context, [
        _infoTitle(
          context,
          'Rincian per bulan${data.selectedYear == null ? '' : ' ${data.selectedYear}'}',
          'Laporan menurut bulan pembuatan Januari–Desember dalam tahun terpilih (WIB), memakai status saat ini. Bulan tanpa laporan ditandai Belum ada data.',
        ),
        const SizedBox(height: 12),
        RegionRecapBars(
          rows: [
            for (final row in data.monthly)
              RecapBarData(_months[row.month - 1], row.total, row.counts),
          ],
        ),
      ])
    else
      const Text(
        'Pilih periode Per tahun untuk melihat rincian Januari–Desember.',
      ),
  ];

  List<Widget> _response(BuildContext context, RegionRecap data) => [
    _infoTitle(
      context,
      'Waktu respons',
      widget.publicMode
          ? 'Rata-rata durasi pembuatan hingga selesai, berdasarkan pasangan status yang lengkap dan berurutan. n adalah jumlah laporan yang dihitung.'
          : 'Rata-rata adalah jumlah durasi dibagi n; median adalah nilai tengah (dua nilai tengah dirata-ratakan bila n genap). n adalah jumlah laporan yang dibuat dalam periode terpilih dengan pasangan status_logs pertama yang lengkap dan berurutan. Pasangan yang belum lengkap atau berurutan terbalik tidak dihitung. Penyelesaian di luar periode tetap dihitung jika laporan dibuat dalam periode.',
    ),
    for (final key
        in widget.publicMode ? ['created_completed'] : _metricDefinitions.keys)
      _responseMetric(
        context,
        data.durations.where((metric) => metric.key == key).firstOrNull,
        key,
      ),
    if (!widget.publicMode) ...[
      const SizedBox(height: 12),
      _sectionCard(context, [
        _infoTitle(
          context,
          'Pernah diteruskan',
          'Jumlah laporan yang dibuat dalam periode terpilih dan pernah diteruskan oleh verifikator. Satu laporan dihitung sekali meskipun diteruskan beberapa kali. Pemindahan oleh admin saja tidak dihitung sebagai penerusan.',
        ),
        Text(
          data.total == 0 ? 'Belum ada data' : '${data.forwardedCount} laporan',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        _infoTitle(
          context,
          'Menunggu verifikasi > 2 hari',
          'Laporan Baru dalam wilayah terpilih yang dibuat lebih dari 48 jam sebelum waktu server. Memakai semua periode, tidak mengikuti filter periode. Tepat 48 jam belum termasuk.',
        ),
        Text(
          data.annual.isEmpty
              ? 'Belum ada data'
              : '${data.waitingVerificationCount} laporan',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 4),
        const Text(
          'Semua periode · tidak mengikuti filter periode · lebih dari 48 jam sejak dibuat.',
        ),
      ]),
    ],
  ];

  Widget _sectionCard(BuildContext context, List<Widget> children) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );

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
              if (!widget.publicMode)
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
