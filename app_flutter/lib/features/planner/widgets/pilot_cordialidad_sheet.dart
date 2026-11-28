import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/pera_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../state/pera_controller.dart';

class PilotCordialidadSheet extends ConsumerStatefulWidget {
  const PilotCordialidadSheet({super.key});

  @override
  ConsumerState<PilotCordialidadSheet> createState() =>
      _PilotCordialidadSheetState();
}

class _PilotCordialidadSheetState extends ConsumerState<PilotCordialidadSheet> {
  String _direction = 'ida';
  Future<PilotCordialidadResult>? _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = ref
        .read(apiProvider)
        .getPilotCordialidad(
          _direction,
          efficiencyMPerL: 12500,
          priceCentPerL: 400000,
        );
  }

  @override
  Widget build(BuildContext context) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: 0.78,
    maxChildSize: 0.92,
    builder: (_, ctrl) => ListView(
      controller: ctrl,
      padding: const EdgeInsets.all(18),
      children: [
        const Text(
          'Piloto OSM Forense · La Cordialidad',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: PeraColors.ink,
          ),
        ),
        const Text(
          '9.358 nodos OSM · 16.533 aristas dirigidas · 458 restricciones de giro · Resolución 20263040027835',
          style: TextStyle(fontSize: 12, color: PeraColors.inkSoft),
        ),
        const SizedBox(height: 12),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'ida', label: Text('Cartagena → B/quilla')),
            ButtonSegment(value: 'vuelta', label: Text('B/quilla → Cartagena')),
          ],
          selected: {_direction},
          onSelectionChanged: (s) => setState(() {
            _direction = s.first;
            _load();
          }),
        ),
        const SizedBox(height: 12),
        FutureBuilder<PilotCordialidadResult>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(),
                ),
              );
            }
            if (snap.hasError || !snap.hasData) {
              return Text('No se pudo cargar el piloto OSM: ${snap.error}');
            }
            final p = snap.data!;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  color: PeraColors.ink,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          formatCop(p.totalCent),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '12,5 km/L · \$ 4.000/L · ${formatKm(p.distanceM)} · ${formatDuration(p.durationS)} (${p.modelKmh.toStringAsFixed(1)} km/h)',
                          style: const TextStyle(
                            color: Color(0xffccded4),
                            fontSize: 12.5,
                          ),
                        ),
                        Text(
                          'Combustible: ${p.litres?.toStringAsFixed(2)} L (${formatCop(p.fuelCent)}) · Peajes: ${formatCop(p.tollTotalCent)}',
                          style: const TextStyle(
                            color: Color(0xffccded4),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                for (final entry in p.tolls.indexed)
                  ListTile(
                    dense: true,
                    leading: CircleAvatar(
                      radius: 13,
                      backgroundColor: PeraColors.goldSoft,
                      child: Text(
                        '${entry.$1 + 1}',
                        style: const TextStyle(
                          color: PeraColors.gold,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    title: Text('${entry.$2['name']}'),
                    trailing: Text(
                      formatCop((entry.$2['cents'] as num).toInt()),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
}
