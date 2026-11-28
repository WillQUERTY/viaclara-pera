import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/pera_models.dart';
import '../state/pera_state.dart';
import '../theme.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ws = ref.watch(peraControllerProvider);
    final stats = ws.stats;

    return RefreshIndicator(
      onRefresh: () => ref.read(peraControllerProvider.notifier).refreshAll(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Dashboard estadístico',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: PeraColors.ink,
                      ),
                    ),
                    Text(
                      'Estadísticas descriptivas calculadas en Python sobre la revisión activa',
                      style: TextStyle(fontSize: 12, color: PeraColors.inkSoft),
                    ),
                  ],
                ),
              ),
              DropdownButton<String>(
                value: ws.statsCategory,
                items: [
                  for (final c in const ['I', 'II', 'III', 'IV', 'V'])
                    DropdownMenuItem(value: c, child: Text('Cat. $c')),
                ],
                onChanged: (v) {
                  if (v != null) {
                    ref
                        .read(peraControllerProvider.notifier)
                        .refreshStatistics(v);
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (stats == null)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: CircularProgressIndicator(),
              ),
            )
          else ...[
            // Top KPI grid
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1.9,
              children: [
                _StatCard(
                  'Capitales conectadas',
                  '${stats.networkSummary['road_connected_capitals'] ?? 0} / ${stats.networkSummary['active_capitals'] ?? 0}',
                  '${stats.networkSummary['unconnected_capitals'] ?? 0} sin vía terrestre',
                ),
                _StatCard(
                  'Corredores activos',
                  '${stats.networkSummary['unique_corridors'] ?? 0}',
                  '${stats.networkSummary['active_edges'] ?? 0} aristas dirigidas',
                ),
                _StatCard(
                  'Peajes únicos reales',
                  '${stats.networkSummary['unique_toll_stations'] ?? 0}',
                  'Media Cat. ${stats.category}: ${formatCopDouble(stats.tollStats.mean)}',
                ),
                _StatCard(
                  'Consultas registradas',
                  '${stats.totalQueries}',
                  'Rev. ${stats.revisionNumber} · ${stats.networkSummary['weakly_connected_components'] ?? 0} comp.',
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Histogram 1: Corridor Distances (km)
            _HistogramCard(
              title: 'Histograma de distancias por corredor (km)',
              dist: stats.distanceStats,
              barColor: PeraColors.teal,
              summaryLine:
                  'Min: ${stats.distanceStats.min?.toStringAsFixed(1) ?? '-'} km · '
                  'Media: ${stats.distanceStats.mean?.toStringAsFixed(1) ?? '-'} km · '
                  'Mediana: ${stats.distanceStats.median?.toStringAsFixed(1) ?? '-'} km · '
                  'Max: ${stats.distanceStats.max?.toStringAsFixed(1) ?? '-'} km',
            ),
            const SizedBox(height: 14),

            // Histogram 2: Toll Tariffs (COP)
            _HistogramCard(
              title: 'Histograma de tarifas de peajes · Cat. ${stats.category} (COP)',
              dist: stats.tollStats,
              barColor: PeraColors.gold,
              summaryLine:
                  'Min: ${formatCopDouble(stats.tollStats.min)} · '
                  'Media: ${formatCopDouble(stats.tollStats.mean)} · '
                  'Mediana: ${formatCopDouble(stats.tollStats.median)} · '
                  'Max: ${formatCopDouble(stats.tollStats.max)}',
            ),
            const SizedBox(height: 14),

            // Bar chart 1: Tolls by Department
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Diagrama de barras · Peajes por departamento (Top 10)',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: PeraColors.ink,
                      ),
                    ),
                    Text(
                      stats.deptPopulation,
                      style: const TextStyle(
                        fontSize: 11,
                        color: PeraColors.inkSoft,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (stats.tollsByDepartment.isEmpty)
                      const Text('Sin datos de peajes en la revisión actual.')
                    else
                      for (final item in stats.tollsByDepartment)
                        _HorizontalBarRow(
                          label: item.label,
                          valueText: '${item.count}',
                          fraction:
                              item.count /
                              (stats.tollsByDepartment.first.count == 0
                                  ? 1
                                  : stats.tollsByDepartment.first.count),
                          color: PeraColors.teal,
                        ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Bar chart 2: Costliest Corridors in Tolls
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Corredores con mayor cobro de peajes · Cat. ${stats.category}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: PeraColors.ink,
                      ),
                    ),
                    Text(
                      stats.costliestPopulation,
                      style: const TextStyle(
                        fontSize: 11,
                        color: PeraColors.inkSoft,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (stats.costliestCorridors.isEmpty)
                      const Text('Sin corredores con peajes verificados.')
                    else
                      for (final c in stats.costliestCorridors)
                        _HorizontalBarRow(
                          label: '${c.label} (${c.tollsCount} peajes)',
                          valueText: formatCopDouble(c.tollCop),
                          fraction:
                              c.tollCop /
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

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final String sub;
  const _StatCard(this.label, this.value, this.sub);

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: PeraColors.inkSoft),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: PeraColors.ink,
            ),
          ),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: PeraColors.teal),
          ),
        ],
      ),
    ),
  );
}

class _HistogramCard extends StatelessWidget {
  final String title;
  final MetricDistribution dist;
  final Color barColor;
  final String summaryLine;

  const _HistogramCard({
    required this.title,
    required this.dist,
    required this.barColor,
    required this.summaryLine,
  });

  @override
  Widget build(BuildContext context) {
    final maxY = dist.histogram.fold<double>(
      1,
      (prev, b) => b.count > prev ? b.count.toDouble() : prev,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: PeraColors.ink,
              ),
            ),
            Text(
              '${dist.population} · n=${dist.count} · excluidos null=${dist.excludedNull} · unidad: ${dist.unit}',
              style: const TextStyle(fontSize: 11, color: PeraColors.inkSoft),
            ),
            const SizedBox(height: 6),
            Text(
              summaryLine,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: PeraColors.ink,
              ),
            ),
            const SizedBox(height: 14),
            if (dist.histogram.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('Sin observaciones en la revisión activa.'),
              )
            else
              SizedBox(
                height: 170,
                child: BarChart(
                  BarChartData(
                    maxY: maxY + 1,
                    borderData: FlBorderData(show: false),
                    gridData: const FlGridData(
                      show: true,
                      drawVerticalLine: false,
                    ),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 28,
                          interval: (maxY / 3).ceilToDouble().clamp(1, 100),
                          getTitlesWidget: (v, _) => Text(
                            v.toInt().toString(),
                            style: const TextStyle(fontSize: 10),
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 28,
                          getTitlesWidget: (v, _) {
                            final i = v.toInt();
                            if (i < 0 || i >= dist.histogram.length) {
                              return const SizedBox.shrink();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                dist.histogram[i].label,
                                style: const TextStyle(fontSize: 9),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    barGroups: [
                      for (final entry in dist.histogram.indexed)
                        BarChartGroupData(
                          x: entry.$1,
                          barRods: [
                            BarChartRodData(
                              toY: entry.$2.count.toDouble(),
                              color: barColor,
                              width: 22,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(6),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HorizontalBarRow extends StatelessWidget {
  final String label;
  final String valueText;
  final double fraction;
  final Color color;

  const _HorizontalBarRow({
    required this.label,
    required this.valueText,
    required this.fraction,
    required this.color,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              valueText,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: PeraColors.ink,
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: fraction.clamp(0.0, 1.0),
            minHeight: 8,
            backgroundColor: PeraColors.sage,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      ],
    ),
  );
}
