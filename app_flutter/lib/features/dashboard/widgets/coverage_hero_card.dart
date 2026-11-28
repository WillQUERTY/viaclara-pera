import 'package:flutter/material.dart';

import '../../../core/theme/pera_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';

class CoverageHeroCard extends StatelessWidget {
  final DashboardStats stats;
  final bool technicalMode;

  const CoverageHeroCard({
    super.key,
    required this.stats,
    this.technicalMode = false,
  });

  @override
  Widget build(BuildContext context) {
    final activeNodes =
        (stats.networkSummary['active_nodes'] as num?)?.toInt() ?? 0;
    final activeCaps =
        (stats.networkSummary['active_capitals'] as num?)?.toInt() ?? 0;
    final activeMunis =
        (stats.networkSummary['active_municipalities'] as num?)?.toInt() ??
        (activeNodes > activeCaps ? activeNodes - activeCaps : 0);
    final depts =
        (stats.networkSummary['departments_covered'] as num?)?.toInt() ?? 0;
    final connectedCaps =
        (stats.networkSummary['road_connected_capitals'] as num?)?.toInt() ?? 0;
    final unconnected =
        (stats.networkSummary['unconnected_capitals'] as num?)?.toInt() ?? 0;
    final corridors =
        (stats.networkSummary['unique_corridors'] as num?)?.toInt() ?? 0;
    final tolls =
        (stats.networkSummary['unique_toll_stations'] as num?)?.toInt() ?? 0;
    final pct = activeCaps > 0 ? connectedCaps / activeCaps : 0.0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [PeraColors.ink, Color(0xff184844)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      technicalMode
                          ? 'Dashboard estadístico · PERA'
                          : 'Peajes de Colombia',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      activeMunis > 0
                          ? (technicalMode
                                ? '$activeNodes nodos en $depts deptos · Cálculo Python'
                                : '$activeNodes destinos en $depts departamentos · Tarifas ANI / INVÍAS')
                          : (technicalMode
                                ? 'Cálculo descriptivo en Python · Red vial nacional'
                                : 'Tarifas oficiales ANI / INVÍAS · Red vial nacional'),
                      style: const TextStyle(
                        color: Color(0xffa7cfc4),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${(pct * 100).round()} %',
                  style: const TextStyle(
                    color: Color(0xff5eead4),
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: pct.clamp(0.0, 1.0),
              minHeight: 7,
              backgroundColor: Colors.white.withValues(alpha: 0.15),
              valueColor: const AlwaysStoppedAnimation(Color(0xff2dd4bf)),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            activeMunis > 0
                ? '$connectedCaps de $activeCaps capitales + $activeMunis municipios conectados · $unconnected sin vía terrestre'
                : '$connectedCaps de $activeCaps capitales conectadas por carretera · $unconnected sin vía terrestre',
            style: const TextStyle(color: Color(0xffcce3dc), fontSize: 11.5),
          ),
          const SizedBox(height: 12),
          Row(
            children: activeMunis > 0
                ? [
                    _HeroMiniStat('$activeNodes', 'Destinos'),
                    _HeroMiniStat('$corridors', 'Corredores'),
                    _HeroMiniStat('$tolls', 'Peajes'),
                    _HeroMiniStat(
                      formatCopCompact(stats.tollStats.mean),
                      'Prom. ${vehicleCategoryShort(stats.category)}',
                    ),
                  ]
                : [
                    _HeroMiniStat('$corridors', 'Corredores'),
                    _HeroMiniStat('$tolls', 'Peajes'),
                    _HeroMiniStat(
                      formatCopCompact(stats.tollStats.mean),
                      'Prom. ${vehicleCategoryShort(stats.category)}',
                    ),
                    _HeroMiniStat('${stats.totalQueries}', 'Viajes'),
                  ],
          ),
        ],
      ),
    );
  }
}

class _HeroMiniStat extends StatelessWidget {
  final String value;
  final String label;
  const _HeroMiniStat(this.value, this.label);

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 14,
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xff9ec5ba), fontSize: 10),
          ),
        ],
      ),
    ),
  );
}
