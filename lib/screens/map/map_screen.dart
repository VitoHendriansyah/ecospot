import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_marker_cluster/flutter_map_marker_cluster.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '../../core/constants/map_constants.dart';
import '../../providers/map_provider.dart';
import '../../models/report.dart';
import '../../models/address_result.dart';
import '../../providers/report_provider.dart';
import '../../providers/address_search_provider.dart';
import '../../widgets/map_search_bar.dart';
import '../../widgets/map_filter_sheet.dart';
import '../../services/osm_tile_provider.dart';
import '../../widgets/report_summary_sheet.dart';
import '../../widgets/status_marker.dart';
import '../../models/profile.dart';
import '../../providers/auth_provider.dart';
import '../../providers/create_report_provider.dart';
import '../../providers/draft_provider.dart';
import '../../services/image_service.dart';
import '../../services/location_service.dart';
import '../../services/report_submission_service.dart';
import '../../services/report_interaction_service.dart';
import '../../services/realtime_service.dart';
import '../../widgets/realtime_refresh.dart';
import '../report/create_report_screen.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    this.tileProviderFactory,
    this.onGuestLogin,
    this.onGuestDetail,
  });
  final TileProvider Function()? tileProviderFactory;
  final VoidCallback? onGuestLogin;
  final Future<void> Function(String)? onGuestDetail;
  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> with WidgetsBindingObserver {
  final _controller = MapController();
  MapProvider? _map;
  ReportProvider? _reports;
  AddressSearchProvider? _search;
  TileProvider? _tiles;
  bool _ready = false;
  bool _tileFailed = false;
  int _tileRevision = 0;
  int _seenCenterRevision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _map = context.read<MapProvider?>();
    _reports = context.read<ReportProvider?>();
    _search = context.read<AddressSearchProvider?>();
    if (_map == null || _reports == null) return;
    _tiles = widget.tileProviderFactory?.call() ?? OsmTileProvider();
    _map!.addListener(_syncCenter);
    _map!.addListener(_syncRadiusCenter);
    _search?.addListener(_syncRadiusCenter);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncRadiusCenter();
      if (!_reports!.initialized) unawaited(_reports!.refresh());
      if (!_map!.initialized) unawaited(_map!.locate());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final map = _map;
    if (state == AppLifecycleState.resumed &&
        map != null &&
        map.initialized &&
        !map.isLocating &&
        (map.location.needsGpsSettings || map.location.needsAppSettings)) {
      unawaited(map.locate());
    }
  }

  void _syncCenter() {
    final map = _map!;
    if (!_ready || map.centerRevision == _seenCenterRevision) return;
    _seenCenterRevision = map.centerRevision;
    _controller.move(map.cameraCenter, map.cameraZoom);
  }

  void _syncRadiusCenter() {
    if (!mounted || _map == null || _reports == null) return;
    final address = _search?.selected;
    final location = _map!.location;
    _reports!.updateRadiusCenter(
      address?.position ??
          (location.isDeviceLocation ? location.position : null),
      label: address != null
          ? 'Hasil pencarian'
          : location.isDeviceLocation
          ? 'Lokasi saya'
          : null,
    );
  }

  Future<void> _locate() async {
    final map = _map!;
    if (map.location.needsAppSettings || map.location.needsGpsSettings) {
      await map.openSettings();
      return;
    }
    if (map.location.needsPermission) {
      final allowed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Gunakan lokasi Anda?'),
          content: const Text(
            'EcoSpot menggunakan lokasi saat aplikasi digunakan untuk memusatkan peta. '
            'Anda tetap dapat melihat laporan jika tidak memberikan izin.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Nanti'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Lanjutkan'),
            ),
          ],
        ),
      );
      if (!mounted || allowed != true) return;
    }
    await map.locate(requestPermission: true);
  }

  void _retryTiles() {
    setState(() {
      _tileFailed = false;
      _tileRevision++;
      // TileLayer disposes the old provider/client when its key changes.
      _tiles = widget.tileProviderFactory?.call() ?? OsmTileProvider();
    });
  }

  void _fitReports() {
    if (!_ready || _reports!.filteredReports.isEmpty) return;
    final points = _reports!.filteredReports.map((r) => r.position).toList();
    if (points.length == 1) {
      _controller.move(points.single, MapConstants.defaultZoom);
    } else {
      _controller.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(points),
          padding: const EdgeInsets.fromLTRB(64, 150, 64, 64),
          maxZoom: 16,
        ),
      );
    }
  }

  Future<void> _createReport() async {
    if (widget.onGuestLogin != null) {
      widget.onGuestLogin!();
      return;
    }
    final profile = context.read<AuthProvider>().profile;
    final service = context.read<ReportSubmissionService?>();
    if (profile?.role != UserRole.warga || service == null) return;
    final images = context.read<ImageService>();
    final locations = context.read<LocationService>();
    final interactions = context.read<ReportInteractionService?>();
    final result = await Navigator.push<Report>(
      context,
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider(
          create: (_) => CreateReportProvider(
            authorId: profile!.id,
            service: service,
            images: images,
            locations: locations,
            interactions: interactions,
            drafts: context.read<DraftProvider?>(),
          ),
          child: const CreateReportScreen(),
        ),
      ),
    );
    if (!mounted || context.read<AuthProvider>().profile?.id != profile!.id) {
      return;
    }
    if (result == null) {
      await _reports!.refresh();
      return;
    }
    _reports!.addCreated(result);
    if (_ready) _controller.move(result.position, 16);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Laporan berhasil dikirim dengan status Baru.'),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _map?.removeListener(_syncCenter);
    _map?.removeListener(_syncRadiusCenter);
    _search?.removeListener(_syncRadiusCenter);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final map = context.watch<MapProvider?>();
    final reports = context.watch<ReportProvider?>();
    final selectedAddress = context.select(
      (AddressSearchProvider? value) => value?.selected,
    );
    if (map == null || reports == null) {
      return const Center(child: Text('Data peta belum tersedia.'));
    }
    if (widget.onGuestLogin != null) {
      return _mapContents(context, map, reports, selectedAddress);
    }
    return RealtimeRefresh(
      request: const LiveRequest.reports(),
      viewerId: context.read<AuthProvider?>()?.profile?.id ?? '',
      refresh: reports.refresh,
      canRefresh: () => !reports.isLoading && !reports.isRadiusLoading,
      child: _mapContents(context, map, reports, selectedAddress),
    );
  }

  Widget _mapContents(
    BuildContext context,
    MapProvider map,
    ReportProvider reports,
    AddressResult? selectedAddress,
  ) {
    return Column(
      children: [
        Container(
          width: double.infinity,
          color: Theme.of(context).colorScheme.surface,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Text(
            '© OpenStreetMap contributors',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        MapSearchBar(
          filterCount: reports.filterCount,
          visibleCount: reports.filteredReports.length,
          totalCount: reports.reports.length,
          onFilter: () {
            FocusScope.of(context).unfocus();
            showModalBottomSheet<void>(
              context: context,
              showDragHandle: true,
              isScrollControlled: true,
              builder: (_) => MapFilterSheet(reports: reports),
            );
          },
          onSelected: (address) {
            if (_ready) _controller.move(address.position, 16);
          },
        ),
        Expanded(
          child: Stack(
            children: [
              FlutterMap(
                mapController: _controller,
                options: MapOptions(
                  initialCenter: map.cameraCenter,
                  initialZoom: map.cameraZoom,
                  minZoom: 3,
                  maxZoom: 19,
                  onMapReady: () {
                    _ready = true;
                    _syncCenter();
                  },
                  onPositionChanged: (camera, _) =>
                      map.rememberCamera(camera.center, camera.zoom),
                ),
                children: [
                  TileLayer(
                    key: ValueKey(_tileRevision),
                    urlTemplate: MapConstants.tileUrl,
                    userAgentPackageName: MapConstants.userAgentPackageName,
                    tileProvider: _tiles,
                    maxNativeZoom: 19,
                    panBuffer: 0,
                    tileDisplay: const TileDisplay.instantaneous(),
                    errorTileCallback: (_, _, _) {
                      if (_tileFailed || !mounted) return;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted && !_tileFailed) {
                          setState(() => _tileFailed = true);
                        }
                      });
                    },
                  ),
                  MarkerClusterLayerWidget(
                    options: MarkerClusterLayerOptions(
                      maxClusterRadius: 45,
                      size: const Size(48, 48),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.all(64),
                      maxZoom: 19,
                      // Keep coincident reports tappable via spiderfy at max zoom.
                      disableClusteringAtZoom: 20,
                      showPolygon: false,
                      markerChildBehavior: true,
                      markers: [
                        for (final report in reports.filteredReports)
                          Marker(
                            point: report.position,
                            width: 48,
                            height: 48,
                            alignment: Alignment.center,
                            child: StatusMarker(
                              key: ValueKey(report.id),
                              report: report,
                              onTap: () => showReportSummary(
                                context,
                                report,
                                reports.service,
                                onOpenDetail: widget.onGuestDetail,
                              ),
                            ),
                          ),
                      ],
                      builder: (context, markers) => Semantics(
                        label:
                            '${markers.length} laporan berdekatan. Ketuk untuk memperbesar.',
                        button: true,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Theme.of(context).colorScheme.primary,
                            border: Border.all(
                              color: Theme.of(context).colorScheme.surface,
                              width: 3,
                            ),
                            boxShadow: [
                              BoxShadow(
                                blurRadius: 4,
                                color: Theme.of(context).colorScheme.shadow
                                    .withValues(alpha: .26),
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '${markers.length}',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onPrimary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (selectedAddress != null)
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: selectedAddress.position,
                          width: 48,
                          height: 48,
                          child: Tooltip(
                            message: 'Lokasi hasil pencarian',
                            child: Icon(
                              Icons.place,
                              size: 44,
                              color: Theme.of(context).colorScheme.tertiary,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              Positioned(
                top: 8,
                left: 8,
                right: 64,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          children: [
                            for (final status in [
                              ReportStatus.baru,
                              ReportStatus.diverifikasi,
                              ReportStatus.diproses,
                              ReportStatus.selesai,
                            ])
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.circle,
                                    size: 10,
                                    color: reportStatusColor(status),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    status.label,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall,
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (reports.isLoading)
                      const LinearProgressIndicator(
                        semanticsLabel: 'Memuat laporan',
                      ),
                    if (reports.isRadiusLoading)
                      const LinearProgressIndicator(
                        semanticsLabel: 'Memuat laporan dalam radius',
                      ),
                    if (reports.selectedRadiusKm != null &&
                        reports.radiusCenter != null)
                      _MapMessage(
                        message:
                            'Radius ${reports.selectedRadiusKm} km dari ${reports.radiusCenterLabel?.toLowerCase() ?? 'titik pilihan'}',
                      ),
                    if (reports.radiusError != null)
                      _MapMessage(
                        message: reports.radiusError!,
                        onRetry: reports.canFilterRadius
                            ? reports.refreshRadius
                            : null,
                      ),
                    if (reports.error != null)
                      _MapMessage(
                        message: reports.error!,
                        onRetry: reports.refresh,
                      ),
                    if (reports.initialized &&
                        !reports.isLoading &&
                        !reports.isRadiusLoading &&
                        reports.radiusError == null &&
                        reports.error == null &&
                        reports.filteredReports.isEmpty)
                      _MapMessage(
                        message: reports.hasFilters
                            ? 'Tidak ada laporan yang sesuai filter.'
                            : 'Belum ada laporan yang ditampilkan.',
                      ),
                    if (map.location.message != null)
                      _MapMessage(message: map.location.message!),
                    if (_tileFailed)
                      _MapMessage(
                        message: 'Sebagian peta belum dapat dimuat. Periksa koneksi internet Anda.',
                        onRetry: _retryTiles,
                      ),
                  ],
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: Column(
                  children: [
                    _MapButton(
                      tooltip: 'Muat ulang laporan',
                      icon: Icons.refresh,
                      onPressed: reports.isLoading ? null : reports.refresh,
                    ),
                    const SizedBox(height: 8),
                    _MapButton(
                      tooltip: 'Lihat semua laporan',
                      icon: Icons.zoom_out_map,
                      onPressed: reports.filteredReports.isEmpty
                          ? null
                          : _fitReports,
                    ),
                    const SizedBox(height: 8),
                    _MapButton(
                      tooltip: map.location.needsGpsSettings
                          ? 'Aktifkan GPS'
                          : map.location.needsAppSettings
                          ? 'Pengaturan izin lokasi'
                          : 'Lokasi saya',
                      icon: Icons.my_location,
                      onPressed: map.isLocating ? null : _locate,
                    ),
                    if (map.isLocating)
                      const Padding(
                        padding: EdgeInsets.all(8),
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                  ],
                ),
              ),
              if (widget.onGuestLogin != null ||
                  (context.watch<AuthProvider?>()?.profile?.role ==
                          UserRole.warga &&
                      context.read<ReportSubmissionService?>() != null))
                Positioned(
                  bottom: 16,
                  right: 16,
                  child: Semantics(
                    label: 'Lapor sampah',
                    button: true,
                    onTap: _createReport,
                    excludeSemantics: true,
                    child: FloatingActionButton(
                      tooltip: 'Lapor sampah',
                      onPressed: _createReport,
                      child: SvgPicture.asset(
                        'assets/images/logo.svg',
                        width: 32,
                        height: 32,
                        colorFilter: ColorFilter.mode(
                          Theme.of(context).colorScheme.onPrimaryContainer,
                          BlendMode.srcIn,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MapMessage extends StatelessWidget {
  const _MapMessage({required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message, style: Theme.of(context).textTheme.bodySmall),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Coba lagi')),
        ],
      ),
    ),
  );
}

class _MapButton extends StatelessWidget {
  const _MapButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => Material(
    elevation: 2,
    shape: const CircleBorder(),
    color: Theme.of(context).colorScheme.surface,
    child: IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon),
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    ),
  );
}
