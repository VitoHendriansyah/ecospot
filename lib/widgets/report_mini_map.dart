import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/constants/map_constants.dart';
import '../models/report.dart';
import '../services/osm_tile_provider.dart';
import 'status_marker.dart';

class ReportMiniMap extends StatefulWidget {
  const ReportMiniMap({
    super.key,
    required this.position,
    required this.status,
    this.tileProviderFactory,
  });
  final LatLng position;
  final ReportStatus status;
  final TileProvider Function()? tileProviderFactory;
  @override
  State<ReportMiniMap> createState() => _ReportMiniMapState();
}

class _ReportMiniMapState extends State<ReportMiniMap> {
  late TileProvider _tiles;
  bool _failed = false;
  int _revision = 0;
  @override
  void initState() {
    super.initState();
    _tiles = widget.tileProviderFactory?.call() ?? OsmTileProvider();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        height: 200,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: FlutterMap(
            options: MapOptions(
              initialCenter: widget.position,
              initialZoom: 16,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.none,
              ),
            ),
            children: [
              TileLayer(
                key: ValueKey(_revision),
                urlTemplate: MapConstants.tileUrl,
                userAgentPackageName: MapConstants.userAgentPackageName,
                tileProvider: _tiles,
                maxNativeZoom: 19,
                panBuffer: 0,
                tileDisplay: const TileDisplay.instantaneous(),
                errorTileCallback: (_, _, _) {
                  if (_failed || !mounted) return;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) setState(() => _failed = true);
                  });
                },
              ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: widget.position,
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    child: Semantics(
                      label: 'Lokasi laporan',
                      child: Center(
                        child: ReportMarkerDot(
                          color: reportStatusColor(widget.status),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      const Text(
        '© OpenStreetMap contributors',
        style: TextStyle(fontSize: 12),
      ),
      Text(
        '${widget.position.latitude.toStringAsFixed(6)}, ${widget.position.longitude.toStringAsFixed(6)}',
      ),
      if (_failed) ...[
        const Text(
          'Peta belum dapat dimuat. Koordinat laporan tetap tersedia.',
        ),
        TextButton(
          onPressed: () {
            setState(() {
              _failed = false;
              _revision++;
              _tiles = widget.tileProviderFactory?.call() ?? OsmTileProvider();
            });
          },
          child: const Text('Muat ulang peta'),
        ),
      ],
    ],
  );
}
