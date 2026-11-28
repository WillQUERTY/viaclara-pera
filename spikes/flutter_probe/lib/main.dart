import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:latlong2/latlong.dart';

final probeMessage = Provider<String>((ref) => 'Datos sintéticos de prueba');

void main() {
  runApp(const ProviderScope(child: MainApp()));
}

class MainApp extends ConsumerWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('PERA · Prueba de herramientas')),
        body: Column(
          children: [
            Text(ref.watch(probeMessage)),
            Expanded(
              child: FlutterMap(
                options: const MapOptions(
                  initialCenter: LatLng(10, -74),
                  initialZoom: 5,
                  interactionOptions: InteractionOptions(flags: InteractiveFlag.none),
                ),
                children: [
                  PolylineLayer(polylines: [
                    Polyline(
                      points: const [LatLng(10, -74), LatLng(10.5, -73.5)],
                      color: Colors.blue,
                      strokeWidth: 4,
                    ),
                  ]),
                  const RichAttributionWidget(attributions: [
                    TextSourceAttribution('Esquema sintético · sin teselas'),
                  ]),
                ],
              ),
            ),
            SizedBox(
              height: 160,
              child: BarChart(BarChartData(barGroups: [
                BarChartGroupData(x: 0, barRods: [BarChartRodData(toY: 10)]),
                BarChartGroupData(x: 1, barRods: [BarChartRodData(toY: 15)]),
              ])),
            ),
          ],
        ),
      ),
    );
  }
}
