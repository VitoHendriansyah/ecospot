import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/report_date.dart';
import '../../models/report_detail.dart';
import '../../providers/address_search_provider.dart';
import '../../providers/map_provider.dart';
import '../../providers/report_provider.dart';
import '../../providers/theme_provider.dart';
import '../../services/guest_service.dart';
import '../../services/location_service.dart';
import '../../services/nominatim_service.dart';
import '../../services/report_read_service.dart';
import '../../widgets/report_mini_map.dart';
import '../../widgets/report_photo_view.dart';
import '../../widgets/status_chip.dart';
import '../../widgets/status_timeline.dart';
import '../admin/region_recap_screen.dart';
import '../map/map_screen.dart';

class GuestHome extends StatefulWidget {
  const GuestHome({
    super.key,
    required this.service,
    required this.onAuthenticate,
  });
  final GuestService service;
  final void Function(bool register) onAuthenticate;

  @override
  State<GuestHome> createState() => _GuestHomeState();
}

class _GuestHomeState extends State<GuestHome> {
  int _tab = 0;

  Future<bool> _askLogin(BuildContext context) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Masuk untuk menggunakan fitur ini'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Masuk'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _login() async {
    if (await _askLogin(context) && mounted) widget.onAuthenticate(false);
  }

  Future<void> _detail(String id) async {
    final login = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => Provider<ReportReadService>.value(
          value: widget.service,
          child: GuestDetailScreen(
            service: widget.service,
            reportId: id,
            onLogin: (context) async {
              if (await _askLogin(context) && context.mounted) {
                Navigator.pop(context, true);
              }
            },
          ),
        ),
      ),
    );
    if (login == true && mounted) widget.onAuthenticate(false);
  }

  @override
  Widget build(BuildContext context) {
    final search = context.read<NominatimService?>();
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ReportProvider(widget.service)),
        ChangeNotifierProvider(
          create: (_) => MapProvider(
            context.read<LocationService?>() ?? LocationService(),
          ),
        ),
        if (search != null)
          ChangeNotifierProvider(create: (_) => AddressSearchProvider(search))
        else
          Provider<NominatimService>(
            create: (_) => NominatimService(),
            dispose: (_, value) => value.dispose(),
          ),
        if (search == null)
          ChangeNotifierProvider(
            create: (context) =>
                AddressSearchProvider(context.read<NominatimService>()),
          ),
      ],
      child: Scaffold(
        appBar: AppBar(
          title: Text(['Peta', 'Statistik publik', 'Profil'][_tab]),
        ),
        body: switch (_tab) {
          0 => MapScreen(onGuestLogin: _login, onGuestDetail: _detail),
          1 => RegionRecapScreen(
            service: widget.service,
            embedded: true,
            publicMode: true,
          ),
          _ => _GuestProfile(onAuthenticate: widget.onAuthenticate),
        },
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (value) => setState(() => _tab = value),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.map_outlined),
              label: 'Peta',
            ),
            NavigationDestination(
              icon: Icon(Icons.bar_chart_outlined),
              label: 'Statistik',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              label: 'Profil',
            ),
          ],
        ),
      ),
    );
  }
}

class _GuestProfile extends StatelessWidget {
  const _GuestProfile({required this.onAuthenticate});
  final void Function(bool) onAuthenticate;

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider?>();
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Icon(Icons.account_circle_outlined, size: 72),
        const SizedBox(height: 12),
        Text(
          'Guest',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        const Text(
          'Masuk atau daftar untuk melaporkan sampah dan berinteraksi.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: () => onAuthenticate(false),
          child: const Text('Masuk'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => onAuthenticate(true),
          child: const Text('Daftar'),
        ),
        const SizedBox(height: 24),
        if (theme != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: DropdownButtonFormField<ThemeMode>(
                key: ValueKey(theme.mode),
                initialValue: theme.mode,
                decoration: const InputDecoration(labelText: 'Tampilan'),
                items: const [
                  DropdownMenuItem(
                    value: ThemeMode.light,
                    child: Text('Terang'),
                  ),
                  DropdownMenuItem(value: ThemeMode.dark, child: Text('Gelap')),
                  DropdownMenuItem(
                    value: ThemeMode.system,
                    child: Text('Ikuti sistem'),
                  ),
                ],
                onChanged: theme.isSaving
                    ? null
                    : (value) {
                        if (value != null) theme.setMode(value);
                      },
              ),
            ),
          ),
        if (theme?.error != null) Text(theme!.error!),
        const Card(
          child: ExpansionTile(
            leading: Icon(Icons.privacy_tip_outlined),
            title: Text('Kebijakan data'),
            childrenPadding: EdgeInsets.all(16),
            children: [
              Text(
                'Peta, foto, lokasi, deskripsi, perkembangan penanganan dan komentar laporan publik dapat dilihat tanpa akun. Identitas akun disembunyikan. Lokasi perangkat digunakan untuk memusatkan peta jika izin diberikan.',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class GuestDetailScreen extends StatefulWidget {
  const GuestDetailScreen({
    super.key,
    required this.service,
    required this.reportId,
    required this.onLogin,
  });
  final GuestService service;
  final String reportId;
  final void Function(BuildContext) onLogin;

  @override
  State<GuestDetailScreen> createState() => _GuestDetailScreenState();
}

class _GuestDetailScreenState extends State<GuestDetailScreen> {
  late Future<GuestDetail> _data = widget.service.loadGuestDetail(
    widget.reportId,
  );

  Future<void> _refresh() async {
    setState(() => _data = widget.service.loadGuestDetail(widget.reportId));
    try {
      await _data;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Detail laporan'),
      actions: [
        IconButton(
          onPressed: _refresh,
          tooltip: 'Muat ulang detail',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder<GuestDetail>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final data = snapshot.data;
        if (data == null) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Laporan tidak tersedia. Periksa koneksi lalu coba lagi.',
                ),
                TextButton(onPressed: _refresh, child: const Text('Coba lagi')),
              ],
            ),
          );
        }
        final detail = data.detail;
        final report = detail.report;
        Widget photos(ReportPhotoType type, String title) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            for (final photo in detail.photos.where(
              (photo) => photo.type == type,
            ))
              ReportPhotoView(photo: photo, label: title),
            if (!detail.photos.any((photo) => photo.type == type))
              const Text('Belum ada foto.'),
          ],
        );
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                report.wasteLabel,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: StatusChip(status: report.status),
              ),
              const SizedBox(height: 16),
              if (detail.photos.any(
                (photo) => photo.type == ReportPhotoType.sesudah,
              ))
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: photos(ReportPhotoType.sebelum, 'Foto sebelum'),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: photos(ReportPhotoType.sesudah, 'Foto sesudah'),
                    ),
                  ],
                )
              else
                photos(ReportPhotoType.sebelum, 'Foto laporan'),
              ReportMiniMap(position: report.position, status: report.status),
              if (report.address?.isNotEmpty == true) Text(report.address!),
              Text('Kecamatan: ${report.kecamatan ?? 'Belum ditentukan'}'),
              Text('Kelurahan: ${report.kelurahan ?? 'Belum ditentukan'}'),
              Text('Volume: ${report.volumeLabel}'),
              const SizedBox(height: 16),
              Text('Deskripsi', style: Theme.of(context).textTheme.titleMedium),
              Text(
                report.description?.isNotEmpty == true
                    ? report.description!
                    : 'Tidak ada deskripsi.',
              ),
              const SizedBox(height: 24),
              Text(
                'Linimasa status',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              StatusTimeline(
                logs: detail.logs,
                routingLogs: detail.routingLogs,
                canRead: true,
              ),
              Text('${report.supportCount} dukungan'),
              OutlinedButton.icon(
                onPressed: () => widget.onLogin(context),
                icon: const Icon(Icons.thumb_up_outlined),
                label: const Text('Saya juga melihat ini'),
              ),
              const SizedBox(height: 16),
              Text('Komentar', style: Theme.of(context).textTheme.titleMedium),
              if (data.comments.isEmpty) const Text('Belum ada komentar.'),
              for (final comment in data.comments)
                ListTile(
                  title: Text(comment.text),
                  subtitle: Text(formatReportDate(comment.date)),
                ),
              FilledButton(
                onPressed: () => widget.onLogin(context),
                child: const Text('Tambah komentar'),
              ),
            ],
          ),
        );
      },
    ),
  );
}
