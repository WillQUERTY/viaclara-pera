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
            CoverageHeroCard(stats: stats),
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
                        const Expanded(
                          child: Text(
                            'Categoría tarifaria (estadísticas Python)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: PeraColors.inkSoft,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Rev. #${stats.revisionNumber}',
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
                          ButtonSegment(value: 'I', label: Text('Cat. I')),
                          ButtonSegment(value: 'II', label: Text('II')),
                          ButtonSegment(value: 'III', label: Text('III')),
                          ButtonSegment(value: 'IV', label: Text('IV')),
                          ButtonSegment(value: 'V', label: Text('V')),
                        ],
                        selected: {ws.statsCategory},
                        onSelectionChanged: (s) => ref
                            .read(peraControllerProvider.notifier)
                            .refreshStatistics(s.first),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            HistogramCard(
              icon: Icons.straighten_rounded,
              title: 'Distribución de distancias por corredor',
              dist: stats.distanceStats,
              barColor: PeraColors.teal,
              formatVal: (v) =>
                  v == null ? 'N/D' : '${v.toStringAsFixed(1)} km',
              formatTick: (lbl) => lbl,
            ),
            const SizedBox(height: 12),
            HistogramCard(
              icon: Icons.toll_rounded,
              title: 'Distribución de tarifas de peajes · Cat. ${stats.category}',
              dist: stats.tollStats,
              barColor: PeraColors.gold,
              formatVal: formatCopCompact,
              formatTick: _compactCopRange,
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
                            'Peajes por departamento / administrador',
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
                      stats.deptPopulation,
                      style: const TextStyle(
                        fontSize: 11,
                        color: PeraColors.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (stats.tollsByDepartment.isEmpty)
                      const Text('Sin estaciones registradas en esta revisión.')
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
                            'Corredores con mayor cobro · Cat. ${stats.category}',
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
                      stats.costliestPopulation,
                      style: const TextStyle(
                        fontSize: 11,
                        color: PeraColors.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (stats.costliestCorridors.isEmpty)
                      const Text('Sin corredores con peajes verificados.')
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
          ],
        ],
      ),
    );
  }
}
