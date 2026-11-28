import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/theme/pera_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';

class RouteMapView extends StatefulWidget {
  final Future<List<Polyline>> backgroundRoads;
  final RouteComparison comparison;
  final RouteOutcome activeOutcome;

  const RouteMapView({
    super.key,
    required this.backgroundRoads,
    required this.comparison,
    required this.activeOutcome,
  });

  @override
  State<RouteMapView> createState() => _RouteMapViewState();
}

class _RouteMapViewState extends State<RouteMapView> {
  final _mapController = MapController();
  bool _mapReady = false;

  String get _routeSignature =>
      '${widget.comparison.origin.id}_${widget.comparison.destination.id}_'
      '${widget.activeOutcome.criterion}_${widget.comparison.revisionNumber}';

  List<LatLng> _routePoints() => widget.activeOutcome.coordinates.isNotEmpty
      ? widget.activeOutcome.coordinates
      : [
          LatLng(widget.comparison.origin.lat, widget.comparison.origin.lon),
          LatLng(
            widget.comparison.destination.lat,
            widget.comparison.destination.lon,
          ),
        ];

  void _fitCameraToRoute() {
    if (!_mapReady || !mounted) return;
    final pts = _routePoints();
    if (pts.isEmpty) return;
    final bounds = LatLngBounds.fromPoints(pts);
    if (bounds.southWest == bounds.northEast) {
      _mapController.move(pts.first, 10.0);
    } else {
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.all(36),
          maxZoom: 13.0,
          minZoom: 4.5,
        ),
      );
    }
  }

  @override
  void didUpdateWidget(covariant RouteMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldSig =
        '${oldWidget.comparison.origin.id}_${oldWidget.comparison.destination.id}_'
        '${oldWidget.activeOutcome.criterion}_${oldWidget.comparison.revisionNumber}';
    if (oldSig != _routeSignature) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitCameraToRoute());
    }
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pts = _routePoints();
    final initialBounds = LatLngBounds.fromPoints(pts);
    final initialCenter = pts.isEmpty
        ? const LatLng(4.6097, -74.0817)
        : initialBounds.center;

    return FutureBuilder<List<Polyline>>(
      future: widget.backgroundRoads,
      builder: (context, bg) => FlutterMap(
        mapController: _mapController,
        options: MapOptions(
          backgroundColor: PeraColors.mapBg,
          initialCenter: initialCenter,
          initialZoom: 6.2,
          initialCameraFit: initialBounds.southWest == initialBounds.northEast
              ? null
              : CameraFit.bounds(
                  bounds: initialBounds,
                  padding: const EdgeInsets.all(36),
                  maxZoom: 13.0,
                  minZoom: 4.5,
                ),
          onMapReady: () {
            _mapReady = true;
            _fitCameraToRoute();
          },
          interactionOptions: const InteractionOptions(
            flags:
                InteractiveFlag.drag |
                InteractiveFlag.pinchZoom |
                InteractiveFlag.doubleTapZoom,
          ),
        ),
        children: [
          if (bg.hasData) PolylineLayer(polylines: bg.requireData),
          PolylineLayer(
            polylines: [
              for (final alt in widget.comparison.results)
                if (alt.hasPath &&
                    alt.criterion != widget.activeOutcome.criterion &&
                    alt.coordinates.length >= 2)
                  Polyline(
                    points: alt.coordinates,
                    color: PeraColors.gold.withValues(alpha: 0.45),
                    strokeWidth: 3.0,
                  ),
              if (pts.length >= 2)
                Polyline(
                  points: pts,
                  color: PeraColors.teal,
                  strokeWidth: 4.8,
                  borderColor: Colors.white,
                  borderStrokeWidth: 1.8,
                ),
            ],
          ),
          MarkerLayer(
            markers: [
              for (final entry in widget.activeOutcome.chargedTolls.indexed)
                if (entry.$2.lat != null && entry.$2.lon != null)
                  Marker(
                    point: LatLng(entry.$2.lat!, entry.$2.lon!),
                    width: 24,
                    height: 24,
                    child: Tooltip(
                      message:
                          '${entry.$2.name} (${formatCop(entry.$2.amountCopCent)})',
                      child: CircleAvatar(
                        backgroundColor: PeraColors.gold,
                        child: Text(
                          '${entry.$1 + 1}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
              Marker(
                point: pts.first,
                width: 24,
                height: 24,
                child: const CircleAvatar(
                  backgroundColor: Colors.white,
                  child: Icon(
                    Icons.trip_origin,
                    color: PeraColors.teal,
                    size: 16,
                  ),
                ),
              ),
              Marker(
                point: pts.last,
                width: 26,
                height: 26,
                child: const CircleAvatar(
                  backgroundColor: PeraColors.ink,
                  child: Icon(Icons.flag, color: Colors.white, size: 15),
                ),
              ),
            ],
          ),
          Align(
            alignment: Alignment.bottomRight,
            child: ColoredBox(
              color: const Color(0xdfffffff),
              child: Text(
                widget.activeOutcome.schematic
                    ? ' Vista esquemática · Red PERA '
                    : ' © OpenStreetMap · ANI · INVÍAS ',
                style: const TextStyle(fontSize: 10),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
