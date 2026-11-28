import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/pera_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../state/pera_controller.dart';

class RoadClosureSimulatorCard extends ConsumerWidget {
  final RouteOutcome outcome;
  final List<RoadEdge> allEdges;
  final bool technicalMode;
  final VoidCallback? onViewOnMap;

  const RoadClosureSimulatorCard({
    super.key,
    required this.outcome,
    required this.allEdges,
    this.technicalMode = false,
    this.onViewOnMap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.construction_rounded,
                size: 18,
                color: PeraColors.gold,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Cierres y desvíos viales',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: PeraColors.ink,
                  ),
                ),
              ),
              if (onViewOnMap != null)
                TextButton(
                  onPressed: onViewOnMap,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('Ver mapa'),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            technicalMode
                ? 'Desactiva una arista de la ruta actual para recalcular el desvío en C++20 al instante.'
                : '¿Derrumbe o cierre en tu ruta? Marca un tramo como cerrado para ver el mejor desvío al instante.',
            style: const TextStyle(fontSize: 12, color: PeraColors.inkSoft),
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
                        child: Text(edgeObj.active ? 'Cerrar vía' : 'Reabrir'),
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
  final Map<String, String> nodeNames;

  const ClosedEdgesCard({
    super.key,
    required this.closedEdges,
    this.nodeNames = const {},
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) => Card(
    color: PeraColors.dangerSoft,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.warning_amber_rounded, size: 18, color: PeraColors.danger),
              SizedBox(width: 6),
              Text(
                'Vías cerradas actualmente',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: PeraColors.danger,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final e in closedEdges)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${nodeNames[e.from] ?? e.from} → ${nodeNames[e.to] ?? e.to}',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              subtitle: Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: FilledButton(
                onPressed: () => ref
                    .read(peraControllerProvider.notifier)
                    .toggleEdgeActive(e, recalculate: true),
                child: const Text('Reabrir'),
              ),
            ),
        ],
      ),
    ),
  );
}
