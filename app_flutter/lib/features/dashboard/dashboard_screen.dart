import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/pera_theme.dart';
import '../../core/utils/formatters.dart';
import '../../state/pera_controller.dart';
import 'widgets/coverage_hero_card.dart';
import 'widgets/histogram_card.dart';
import 'widgets/ranked_bar_row.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  static String _compactCopRange(String raw) {
    final parts = raw.split('-');
    if (parts.length != 2) return raw;
    final a = double.tryParse(parts[0]);
    final b = double.tryParse(parts[1]);
    if (a == null || b == null) return raw;
    String fmt(double v) =>
        v >= 1000 ? '${(v / 1000).round()}k' : v.toStringAsFixed(0);
    return '${fmt(a)}-${fmt(b)}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ws = ref.watch(peraControllerProvider);
    final stats = ws.stats;
    final tech = ws.technicalMode;

    return RefreshIndicator(
      onRefresh: () => ref.read(peraControllerProvider.notifier).refreshAll(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 28),
        children: [
          if (stats == null)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(40),
                child: CircularProgressIndicator(),
              ),
            )
          else ...[
            CoverageHeroCard(stats: stats, technicalMode: tech),
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            tech
                                ? 'Categoría tarifaria (estadísticas Python)'
                                : 'Tarifas por tipo de vehículo',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: PeraColors.inkSoft,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          tech
                              ? 'Rev. #${stats.revisionNumber}'
                              : 'Cat. ${stats.category}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: PeraColors.teal,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: 'I', label: Text('Auto')),
                          ButtonSegment(value: 'II', label: Text('2E')),
                          ButtonSegment(value: 'III', label: Text('3–4E')),
                          ButtonSegment(value: 'IV', label: Text('5E')),
                          ButtonSegment(value: 'V', label: Text('6+E')),
                        ],
                        selected: {ws.statsCategory},
                        onSelectionChanged: (s) => ref
                            .read(peraControllerProvider.notifier)
                            .refreshStatistics(s.first),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      vehicleCategoryFull(ws.statsCategory),
                      style: const TextStyle(
                        fontSize: 11,
                        color: PeraColors.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            HistogramCard(
              icon: Icons.toll_rounded,
              title:
                  'Tarifas de peajes · ${vehicleCategoryShort(stats.category)}',
              dist: stats.tollStats,
              barColor: PeraColors.gold,
              formatVal: formatCopCompact,
              formatTick: _compactCopRange,
              technicalMode: tech,
              consumerSubtitle:
                  '${stats.tollStats.count} estaciones con tarifa oficial vigente',
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.payments_outlined,
                          size: 18,
                          color: PeraColors.gold,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Corredores con peajes más costosos · ${vehicleCategoryShort(stats.category)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              color: PeraColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tech
                          ? stats.costliestPopulation
                          : 'Rutas con mayor suma de peajes en un solo sentido',
                      style: const TextStyle(
                        fontSize: 11,
                        color: PeraColors.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (stats.costliestCorridors.isEmpty)
                      const Text('Sin corredores con peajes registrados.')
                    else
                      for (final entry in stats.costliestCorridors.indexed)
                        RankedBarRow(
                          rank: entry.$1 + 1,
                          label:
                              '${entry.$2.label} (${entry.$2.tollsCount} peajes)',
                          valueText: formatCopDouble(entry.$2.tollCop),
                          fraction:
                              entry.$2.tollCop /
                              (stats.costliestCorridors.first.tollCop <= 0
                                  ? 1
                                  : stats.costliestCorridors.first.tollCop),
                          color: PeraColors.gold,
                        ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.location_city_rounded,
                          size: 18,
                          color: PeraColors.teal,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Peajes por departamento',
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
                    Text(
                      tech
                          ? stats.deptPopulation
                          : 'Departamentos con mayor número de estaciones activas',
                      style: const TextStyle(
                        fontSize: 11,
                        color: PeraColors.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (stats.tollsByDepartment.isEmpty)
                      const Text('Sin estaciones registradas en esta red.')
                    else
                      for (final entry in stats.tollsByDepartment.indexed)
                        RankedBarRow(
                          rank: entry.$1 + 1,
                          label: entry.$2.label,
                          valueText: '${entry.$2.count}',
                          fraction:
                              entry.$2.count /
                              (stats.tollsByDepartment.first.count == 0
                                  ? 1
                                  : stats.tollsByDepartment.first.count),
                          color: PeraColors.teal,
                        ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            HistogramCard(
              icon: Icons.straighten_rounded,
              title: 'Distancias entre destinos',
              dist: stats.distanceStats,
              barColor: PeraColors.teal,
              formatVal: (v) =>
                  v == null ? 'N/D' : '${v.toStringAsFixed(1)} km',
              formatTick: (lbl) => lbl,
              technicalMode: tech,
              consumerSubtitle:
                  '${stats.distanceStats.count} tramos viales analizados',
            ),
          ],
        ],
      ),
    );
  }
}
