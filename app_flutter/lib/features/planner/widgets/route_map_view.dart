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
  final bool useMapTiles;
  final VoidCallback onToggleMapTiles;

  const RouteMapView({
    super.key,
    required this.backgroundRoads,
    required this.comparison,
    required this.activeOutcome,
    required this.useMapTiles,
    required this.onToggleMapTiles,
  });

  @override
  State<RouteMapView> createState() => _RouteMapViewState();
}

class _RouteMapViewState extends State<RouteMapView> {
  final _mapController = MapController();
  final _tileProvider = NetworkTileProvider(
    headers: <String, String>{'User-Agent': 'ViaClara/1.0 (co.pera.pera_rutas)'},
  );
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
          padding: const EdgeInsets.all(38),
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
    _tileProvider.dispose();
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
      builder: (context, bg) => Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              backgroundColor: PeraColors.mapBg,
              initialCenter: initialCenter,
              initialZoom: 6.2,
              initialCameraFit:
                  initialBounds.southWest == initialBounds.northEast
                  ? null
                  : CameraFit.bounds(
                      bounds: initialBounds,
                      padding: const EdgeInsets.all(38),
                      maxZoom: 13.0,
                      minZoom: 4.5,
                    ),
              onMapReady: () {
                _mapReady = true;
              },
              interactionOptions: const InteractionOptions(
                flags:
                    InteractiveFlag.drag |
                    InteractiveFlag.pinchZoom |
                    InteractiveFlag.doubleTapZoom,
              ),
            ),
            children: [
              // Offline fallback Colombian road network always renders cleanly under tiles
              if (bg.hasData) PolylineLayer(polylines: bg.requireData),
              if (widget.useMapTiles)
                TileLayer(
                  urlTemplate:
                      'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
                  maxNativeZoom: 17,
                  tileProvider: _tileProvider,
                  evictErrorTileStrategy:
                      EvictErrorTileStrategy.notVisibleRespectMargin,
                ),
              PolylineLayer(
                polylines: [
                  for (final alt in widget.comparison.results)
                    if (alt.hasPath &&
                        alt.criterion != widget.activeOutcome.criterion &&
                        alt.coordinates.length >= 2)
                      Polyline(
                        points: alt.coordinates,
                        color: PeraColors.gold.withValues(alpha: 0.55),
                        strokeWidth: 3.4,
                      ),
                  if (pts.length >= 2)
                    Polyline(
                      points: pts,
                      color: PeraColors.teal,
                      strokeWidth: 5.0,
                      borderColor: Colors.white,
                      borderStrokeWidth: 2.0,
                    ),
                ],
              ),
              MarkerLayer(
                markers: [
                  for (final entry in widget.activeOutcome.chargedTolls.indexed)
                    if (entry.$2.lat != null && entry.$2.lon != null)
                      Marker(
                        point: LatLng(entry.$2.lat!, entry.$2.lon!),
                        width: 26,
                        height: 26,
                        child: Tooltip(
                          message:
                              'Peaje ${entry.$2.name} · ${formatCop(entry.$2.amountCopCent)}',
                          child: Container(
                            decoration: BoxDecoration(
                              color: PeraColors.gold,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white,
                                width: 1.8,
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x33000000),
                                  blurRadius: 4,
                                  offset: Offset(0, 1),
                                ),
                              ],
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '${entry.$1 + 1}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                  Marker(
                    point: pts.first,
                    width: 26,
                    height: 26,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: PeraColors.teal, width: 2.5),
                        boxShadow: const [
                          BoxShadow(color: Color(0x33000000), blurRadius: 4),
                        ],
                      ),
                      child: const Icon(
                        Icons.trip_origin,
                        color: PeraColors.teal,
                        size: 14,
                      ),
                    ),
                  ),
                  Marker(
                    point: pts.last,
                    width: 28,
                    height: 28,
                    child: Container(
                      decoration: BoxDecoration(
                        color: PeraColors.ink,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.0),
                        boxShadow: const [
                          BoxShadow(color: Color(0x33000000), blurRadius: 4),
                        ],
                      ),
                      child: const Icon(
                        Icons.flag_rounded,
                        color: Colors.white,
                        size: 14,
                      ),
                    ),
                  ),
                ],
              ),
              Align(
                alignment: Alignment.bottomLeft,
                child: Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 6),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Text(
                        widget.useMapTiles
                            ? '© Esri · ANI · INVÍAS · VíaClara'
                            : 'Mapa sin conexión · VíaClara',
                        style: const TextStyle(
                          fontSize: 9.5,
                          color: PeraColors.inkSoft,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          // Floating map mode toggle + recenter controls
          Positioned(
            top: 10,
            right: 10,
            child: Material(
              color: Colors.white.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(20),
              elevation: 1.5,
              child: InkWell(
                onTap: widget.onToggleMapTiles,
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        widget.useMapTiles
                            ? Icons.layers_rounded
                            : Icons.cloud_off_rounded,
                        size: 14,
                        color: PeraColors.ink,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        widget.useMapTiles ? 'Mapa' : 'Offline',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: PeraColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 10,
            right: 10,
            child: Material(
              color: Colors.white.withValues(alpha: 0.94),
              shape: const CircleBorder(),
              elevation: 1.5,
              child: InkWell(
                onTap: _fitCameraToRoute,
                customBorder: const CircleBorder(),
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(
                    Icons.center_focus_strong_rounded,
                    size: 18,
                    color: PeraColors.ink,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
