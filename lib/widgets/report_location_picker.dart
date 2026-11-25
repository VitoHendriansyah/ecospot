import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/constants/map_constants.dart';
import '../models/report.dart';
import '../services/osm_tile_provider.dart';
import 'status_marker.dart';

class ReportLocationPicker extends StatefulWidget {
  const ReportLocationPicker({
    super.key,
    required this.position,
    required this.onChanged,
    required this.enabled,
    this.tileProviderFactory,
  });
  final LatLng? position;
  final ValueChanged<LatLng> onChanged;
  final bool enabled;
  final TileProvider Function()? tileProviderFactory;
  @override
  State<ReportLocationPicker> createState() => _ReportLocationPickerState();
}

class _ReportLocationPickerState extends State<ReportLocationPicker> {
  final _controller = MapController();
  late TileProvider _tiles;
  bool _ready = false;
  bool _dragging = false;
  bool _tileFailed = false;
  int _tileRevision = 0;

  @override
  void initState() {
    super.initState();
    _tiles = widget.tileProviderFactory?.call() ?? OsmTileProvider();
  }

  @override
  void didUpdateWidget(covariant ReportLocationPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_ready &&
        !_dragging &&
        widget.position != null &&
        oldWidget.position != widget.position) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_dragging && widget.position != null) {
          _controller.move(widget.position!, _controller.camera.zoom);
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final point = widget.position ?? MapConstants.defaultCenter;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Ketuk peta atau geser pin ke titik sampah.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 240,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final offset = _ready
                    ? _controller.camera.latLngToScreenOffset(point)
                    : Offset(constraints.maxWidth / 2, 120);
                return Stack(
                  children: [
                    FlutterMap(
                      mapController: _controller,
                      options: MapOptions(
                        initialCenter: point,
                        initialZoom: 16,
                        minZoom: 3,
                        maxZoom: 19,
                        interactionOptions: InteractionOptions(
                          flags: widget.enabled
                              ? InteractiveFlag.all & ~InteractiveFlag.rotate
                              : InteractiveFlag.none,
                        ),
                        onMapReady: () {
                          if (mounted) setState(() => _ready = true);
                        },
                        onPositionChanged: (_, _) {
                          if (_ready && mounted) setState(() {});
                        },
                        onTap: widget.enabled
                            ? (_, position) => widget.onChanged(position)
                            : null,
                      ),
                      children: [
                        TileLayer(
                          key: ValueKey(_tileRevision),
                          urlTemplate: MapConstants.tileUrl,
                          userAgentPackageName:
                              MapConstants.userAgentPackageName,
                          tileProvider: _tiles,
                          panBuffer: 0,
                          maxNativeZoom: 19,
                          tileDisplay: const TileDisplay.instantaneous(),
                          errorTileCallback: (_, _, _) {
                            if (_tileFailed || !mounted) return;
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (mounted) setState(() => _tileFailed = true);
                            });
                          },
                        ),
                      ],
                    ),
                    // Sibling overlay: pin drag never enters FlutterMap's gesture arena.
                    Positioned(
                      left: offset.dx - 28,
                      top: offset.dy - 28,
                      width: 56,
                      height: 56,
                      child: Semantics(
                        label: 'Pin lokasi laporan, geser untuk memindahkan',
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onPanStart: widget.enabled
                              ? (_) {
                                  _dragging = true;
                                }
                              : null,
                          onPanUpdate: widget.enabled
                              ? (details) {
                                  if (!_ready) return;
                                  final camera = _controller.camera;
                                  widget.onChanged(
                                    camera.screenOffsetToLatLng(
                                      camera.latLngToScreenOffset(
                                            widget.position ?? point,
                                          ) +
                                          details.delta,
                                    ),
                                  );
                                }
                              : null,
                          onPanEnd: (_) {
                            _dragging = false;
                          },
                          onPanCancel: () {
                            _dragging = false;
                          },
                          child: Center(
                            child: ReportMarkerDot(
                              color: widget.position == null
                                  ? reportStatusColor(ReportStatus.ditolak)
                                  : reportStatusColor(ReportStatus.baru),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        const Text(
          '© OpenStreetMap contributors',
          style: TextStyle(fontSize: 12),
        ),
        if (_tileFailed)
          Row(
            children: [
              const Expanded(
                child: Text('Peta belum dapat dimuat. Periksa koneksi.'),
              ),
              TextButton(
                onPressed: widget.enabled
                    ? () {
                        setState(() {
                          _tileFailed = false;
                          _tileRevision++;
                          _tiles =
                              widget.tileProviderFactory?.call() ??
                              OsmTileProvider();
                        });
                      }
                    : null,
                child: const Text('Coba lagi'),
              ),
            ],
          ),
        if (widget.position != null)
          Text(
            '${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
      ],
    );
  }
}
