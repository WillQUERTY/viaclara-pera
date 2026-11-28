import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

const ink = Color(0xff163c3a);
const teal = Color(0xff08736c);
const gold = Color(0xffa2491a);
const paper = Color(0xfffaf9f4);

void main() => runApp(const PeraApp());

LatLng point(List<dynamic> xy) =>
    LatLng((xy[1] as num).toDouble(), (xy[0] as num).toDouble());
String money(int cents) =>
    '\$ ${(cents ~/ 100).toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.')}${cents % 100 == 0 ? '' : ',${(cents % 100).toString().padLeft(2, '0')}'}';
String city(String code) =>
    code == 'cartagena' ? 'Cartagena' : 'Área de Barranquilla';

class Journey {
  final String origin, destination, day, category;
  final int metres, total, seconds;
  final double speed;
  final int? fuel, combined;
  final double? litres;
  final List<LatLng> line;
  final List<dynamic> tolls;
  Journey(Map<String, dynamic> j)
    : origin = j['origin'],
      destination = j['destination'],
      day = j['review_date'],
      category = j['category'],
      metres = j['distance_m'],
      seconds = j['metrics']['duration_s'],
      speed = (j['metrics']['model_kmh'] as num).toDouble(),
      litres = (j['metrics']['litres'] as num?)?.toDouble(),
      fuel = j['metrics']['fuel_cent'],
      combined = j['metrics']['total_cent'],
      total = j['toll_total_cent'],
      tolls = j['tolls'],
      line = (j['coordinates'] as List).map((v) => point(v)).toList();
}

typedef LoadTrip =
    Future<Journey> Function(
      String origin,
      String destination,
      int? efficiency,
      int? price,
    );

Future<Journey> fetchJourney(
  String origin,
  String destination,
  int? efficiency,
  int? price,
) async {
  const base = String.fromEnvironment(
    'PERA_API',
    defaultValue: 'http://127.0.0.1:8765',
  );
  final response = await http
      .get(
        Uri.parse('$base/pilot/trip').replace(
          queryParameters: {
            'origin': origin,
            'destination': destination,
            if (efficiency != null) 'm_per_l': '$efficiency',
            if (price != null) 'cent_per_l': '$price',
          },
        ),
      )
      .timeout(const Duration(seconds: 8));
  if (response.statusCode != 200) throw StateError('Servicio no disponible');
  return Journey(jsonDecode(utf8.decode(response.bodyBytes)));
}

class PeraApp extends StatelessWidget {
  final LoadTrip load;
  const PeraApp({super.key, this.load = fetchJourney});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'PERA',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: teal),
      scaffoldBackgroundColor: paper,
      useMaterial3: true,
    ),
    home: TripScreen(load: load),
  );
}

class TripScreen extends StatefulWidget {
  final LoadTrip load;
  const TripScreen({super.key, required this.load});
  @override
  State<TripScreen> createState() => _TripState();
}

class _TripState extends State<TripScreen> {
  String origin = 'cartagena', destination = 'barranquilla';
  final efficiency = TextEditingController(), price = TextEditingController();
  final form = GlobalKey<FormState>();
  int? appliedEfficiency, appliedPrice;

  @override
  void dispose() {
    efficiency.dispose();
    price.dispose();
    super.dispose();
  }

  int? scaled(String raw, int digits, int low, int high) {
    final parts = raw.trim().replaceAll(',', '.').split('.');
    if (parts.length > 2 ||
        parts.any((p) => !RegExp(r'^[0-9]+$').hasMatch(p)) ||
        (parts.length == 2 && parts.last.length > digits)) {
      return null;
    }
    final value = int.tryParse(
      parts.first + (parts.length == 2 ? parts.last : '').padRight(digits, '0'),
    );
    return value != null && value >= low && value <= high ? value : null;
  }

  void apply() {
    if (!form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      appliedEfficiency = scaled(efficiency.text, 3, 100, 1000000);
      appliedPrice = scaled(price.text, 2, 1, 10000000);
      trip = requestTrip();
    });
  }

  void clearEstimate(String _) {
    if (appliedEfficiency == null) return;
    setState(() {
      appliedEfficiency = appliedPrice = null;
      trip = requestTrip();
    });
  }

  Widget cityField(String label, bool first) {
    return InputDecorator(
      decoration: InputDecoration(labelText: label),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: first ? origin : destination,
          isDense: true,
          isExpanded: true,
          items: [
            for (final code in ['cartagena', 'barranquilla'])
              DropdownMenuItem(value: code, child: Text(city(code))),
          ],
          onChanged: (value) {
            if (value == null || value == (first ? origin : destination)) {
              return;
            }
            setState(() {
              final previous = origin;
              origin = destination;
              destination = previous;
              trip = requestTrip();
            });
          },
        ),
      ),
    );
  }

  late Future<Journey?> trip;
  Future<Journey?> requestTrip() async {
    try {
      return await widget.load(
        origin,
        destination,
        appliedEfficiency,
        appliedPrice,
      );
    } catch (_) {
      return null;
    }
  }

  late final Future<List<Polyline>> roads;
  @override
  void initState() {
    super.initState();
    trip = requestTrip();
    roads = rootBundle
        .loadString('assets/vias.json')
        .then(
          (s) => (jsonDecode(s) as List)
              .map(
                (line) => Polyline(
                  points: (line as List).map((p) => point(p)).toList(),
                  strokeWidth: 1.3,
                  color: const Color(0xffb8c6b7),
                ),
              )
              .toList(),
        );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
        children: [
          const Row(
            children: [
              Icon(Icons.route_rounded, color: teal),
              SizedBox(width: 8),
              Text(
                'PERA',
                style: TextStyle(
                  letterSpacing: 3,
                  fontWeight: FontWeight.w800,
                  color: ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'La Cordialidad',
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              color: ink,
            ),
          ),
          const SizedBox(height: 12),
          cityField('Origen', true),
          cityField('Destino', false),
          const SizedBox(height: 12),
          Form(
            key: form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: efficiency,
                  onChanged: clearEstimate,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Rendimiento (km/L)',
                    hintText: 'Ej. 12,5',
                  ),
                  validator: (v) => scaled(v ?? '', 3, 100, 1000000) == null
                      ? 'De 0,1 a 1000 km/L, hasta 3 decimales'
                      : null,
                ),
                TextFormField(
                  controller: price,
                  onChanged: clearEstimate,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Precio por litro (COP/L)',
                    hintText: 'Ej. 4000',
                  ),
                  validator: (v) => scaled(v ?? '', 2, 1, 10000000) == null
                      ? 'De 0,01 a 100000 COP/L, hasta 2 decimales'
                      : null,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: apply,
                  child: const Text('Calcular gasto'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FutureBuilder<Journey?>(
            future: trip,
            builder: (context, state) {
              if (state.connectionState != ConnectionState.done) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(36),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              if (state.hasError || !state.hasData) {
                return Column(
                  children: [
                    const Text(
                      'No se pudo cargar el recorrido. Comprueba la conexión con PERA.',
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        trip = requestTrip();
                      }),
                      child: const Text('Reintentar'),
                    ),
                  ],
                );
              }
              final j = state.data!;
              final stops = j.tolls;
              final date = j.day.split('-').reversed.join('/');
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${city(j.origin)} → ${city(j.destination)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Duración estimada · ${(j.seconds / 60).round() ~/ 60} h ${(j.seconds / 60).round() % 60} min',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    'Media modelada del corredor: ${j.speed.toStringAsFixed(1).replaceAll(".", ",")} km/h · sin tráfico en vivo ni paradas.',
                  ),
                  if (j.combined != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Total del viaje · ${money(j.combined!)}',
                      style: const TextStyle(
                        color: teal,
                        fontWeight: FontWeight.bold,
                        fontSize: 22,
                      ),
                    ),
                    Text(
                      'Combustible · ${j.litres!.toStringAsFixed(2).replaceAll(".", ",")} L · ${money(j.fuel!)}',
                    ),
                    Text('Peajes · ${money(j.total)}'),
                  ],
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 270,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          if (constraints.maxWidth <= 56 ||
                              constraints.maxHeight <= 56) {
                            return const SizedBox.shrink();
                          }
                          final fit =
                              CameraFit.bounds(
                                bounds: LatLngBounds.fromPoints(j.line),
                                padding: const EdgeInsets.all(28),
                              ).fit(
                                MapCamera.initialCamera(
                                  const MapOptions(),
                                ).withNonRotatedSize(constraints.biggest),
                              );
                          return FutureBuilder<List<Polyline>>(
                            future: roads,
                            builder: (context, background) => FlutterMap(
                              key: ValueKey(origin),
                              options: MapOptions(
                                backgroundColor: const Color(0xffe8eddf),
                                initialCenter: fit.center,
                                initialZoom: fit.zoom,
                                interactionOptions: const InteractionOptions(
                                  flags:
                                      InteractiveFlag.drag |
                                      InteractiveFlag.pinchZoom |
                                      InteractiveFlag.doubleTapZoom,
                                ),
                              ),
                              children: [
                                if (background.hasData)
                                  PolylineLayer(
                                    polylines: background.requireData,
                                  ),
                                PolylineLayer(
                                  polylines: [
                                    Polyline(
                                      points: j.line,
                                      color: teal,
                                      strokeWidth: 4.5,
                                      borderColor: Colors.white,
                                      borderStrokeWidth: 1.5,
                                    ),
                                  ],
                                ),
                                MarkerLayer(
                                  markers: [
                                    for (final entry in stops.indexed)
                                      Marker(
                                        point: LatLng(
                                          entry.$2['lat'],
                                          entry.$2['lon'],
                                        ),
                                        width: 25,
                                        height: 25,
                                        child: Tooltip(
                                          message: entry.$2['name'],
                                          child: CircleAvatar(
                                            backgroundColor: gold,
                                            child: Text(
                                              '${entry.$1 + 1}',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    Marker(
                                      point: j.line.first,
                                      width: 20,
                                      height: 20,
                                      child: const Icon(
                                        Icons.trip_origin,
                                        color: ink,
                                        size: 20,
                                      ),
                                    ),
                                    Marker(
                                      point: j.line.last,
                                      width: 24,
                                      height: 24,
                                      child: const Icon(
                                        Icons.flag,
                                        color: ink,
                                        size: 24,
                                      ),
                                    ),
                                  ],
                                ),
                                const Align(
                                  alignment: Alignment.bottomRight,
                                  child: ColoredBox(
                                    color: Color(0xdfffffff),
                                    child: Text(
                                      ' © OpenStreetMap contributors ',
                                      style: TextStyle(fontSize: 10),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: ink,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Metric(
                            'Distancia',
                            '${(j.metres / 1000).toStringAsFixed(2).replaceAll('.', ',')} km',
                          ),
                        ),
                        Expanded(child: Metric('Total peajes', money(j.total))),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Peajes del recorrido',
                    style: TextStyle(
                      color: ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                    ),
                  ),
                  for (final entry in stops.indexed)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: CircleAvatar(
                        radius: 14,
                        backgroundColor: const Color(0xfff4e4cc),
                        child: Text(
                          '${entry.$1 + 1}',
                          style: const TextStyle(color: gold),
                        ),
                      ),
                      title: Text(
                        (entry.$2['name'] as String)
                            .toLowerCase()
                            .replaceFirstMapped(
                              RegExp('^.'),
                              (m) => m[0]!.toUpperCase(),
                            ),
                      ),
                      trailing: Text(
                        money(entry.$2['cents']),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                    ),
                  Text(
                    'Categoría ${j.category} ordinaria · COP · Tarifas del $date',
                    style: const TextStyle(
                      color: Color(0xff4e635c),
                      fontSize: 12,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}

class Metric extends StatelessWidget {
  final String label, value;
  const Metric(this.label, this.value, {super.key});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(color: Color(0xffccded4), fontSize: 13),
      ),
      Text(
        value,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 23,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}
