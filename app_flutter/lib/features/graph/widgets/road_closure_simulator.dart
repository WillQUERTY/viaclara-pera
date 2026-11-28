import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/pera_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../state/pera_controller.dart';

class RoadClosureSimulatorCard extends ConsumerWidget {
  final RouteOutcome outcome;
  final List<RoadEdge> allEdges;

  const RoadClosureSimulatorCard({
    super.key,
    required this.outcome,
    required this.allEdges,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.construction_rounded, size: 18, color: PeraColors.gold),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Simulador de cierre vial (en vivo)',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: PeraColors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          const Text(
            'Desactiva un tramo de esta ruta y C++ recalculará un desvío real al instante.',
            style: TextStyle(fontSize: 12, color: PeraColors.inkSoft),
          ),
          const SizedBox(height: 8),
          for (final seg in outcome.edges)
            Builder(
              builder: (ctx) {
                final edgeObj = allEdges.firstWhere(
                  (e) => e.id == seg.id,
                  orElse: () => RoadEdge(
                    id: seg.id,
                    from: seg.from,
                    to: seg.to,
                    name: seg.name,
                    corridorCode: seg.corridorCode,
                    source: seg.source,
                    distanceM: seg.distanceM,
                    durationS: seg.durationS,
                    tollCoverage: seg.tollCoverage,
                    unsupportedCostRule: false,
                    active: true,
                    tolls: const [],
                  ),
                );
                return Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: PeraColors.paper,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: PeraColors.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${seg.fromName} → ${seg.toName}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: PeraColors.ink,
                              ),
                            ),
                            Text(
                              '${seg.name} · ${formatKm(seg.distanceM)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: PeraColors.inkSoft,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: PeraColors.danger,
                          side: const BorderSide(color: PeraColors.danger),
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () async {
                          final err = await ref
                              .read(peraControllerProvider.notifier)
                              .toggleEdgeActive(edgeObj, recalculate: true);
                          if (err != null && ctx.mounted) {
                            ScaffoldMessenger.of(
                              ctx,
                            ).showSnackBar(SnackBar(content: Text(err)));
                          }
                        },
                        child: Text(edgeObj.active ? 'Cerrar' : 'Reabrir'),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    ),
  );
}

class ClosedEdgesCard extends ConsumerWidget {
  final List<RoadEdge> closedEdges;
  const ClosedEdgesCard({super.key, required this.closedEdges});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Card(
    color: PeraColors.dangerSoft,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Tramos cerrados actualmente',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: PeraColors.danger,
            ),
          ),
          const SizedBox(height: 6),
          for (final e in closedEdges)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(e.name),
              subtitle: Text('${e.from} → ${e.to}'),
              trailing: FilledButton(
                onPressed: () => ref
                    .read(peraControllerProvider.notifier)
                    .toggleEdgeActive(e, recalculate: true),
                child: const Text('Reactivar'),
              ),
            ),
        ],
      ),
    ),
  );
}
