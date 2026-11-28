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
            // 1. HERO NATIONAL COVERAGE CARD
            _CoverageHeroCard(stats: stats),
            const SizedBox(height: 10),

            // 2. CATEGORY SEGMENTED FILTER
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

            // 3. HISTOGRAM 1: CORRIDOR DISTANCES (km)
            _HistogramCard(
              icon: Icons.straighten_rounded,
              title: 'Distribución de distancias por corredor',
              dist: stats.distanceStats,
              barColor: PeraColors.teal,
              formatVal: (v) =>
                  v == null ? 'N/D' : '${v.toStringAsFixed(1)} km',
              formatTick: (lbl) => lbl,
            ),
            const SizedBox(height: 12),

            // 4. HISTOGRAM 2: TOLL TARIFFS (COP)
            _HistogramCard(
              icon: Icons.toll_rounded,
              title: 'Distribución de tarifas de peajes · Cat. ${stats.category}',
              dist: stats.tollStats,
              barColor: PeraColors.gold,
              formatVal: formatCopCompact,
              formatTick: _compactCopRange,
            ),
            const SizedBox(height: 12),

            // 5. RANKED BAR CHART 1: TOLLS BY DEPARTMENT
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
                        _RankedBarRow(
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

            // 6. RANKED BAR CHART 2: COSTLIEST CORRIDORS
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
                        _RankedBarRow(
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
}

class _CoverageHeroCard extends StatelessWidget {
  final DashboardStats stats;
  const _CoverageHeroCard({required this.stats});

  @override
  Widget build(BuildContext context) {
    final activeNodes = (stats.networkSummary['active_nodes'] as num?)?.toInt() ?? 0;
    final activeCaps = (stats.networkSummary['active_capitals'] as num?)?.toInt() ?? 0;
    final activeMunis =
        (stats.networkSummary['active_municipalities'] as num?)?.toInt() ??
        (activeNodes > activeCaps ? activeNodes - activeCaps : 0);
    final depts = (stats.networkSummary['departments_covered'] as num?)?.toInt() ?? 0;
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
                    const Text(
                      'Dashboard estadístico',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      activeMunis > 0
                          ? '$activeNodes localidades en $depts deptos · Cálculo descriptivo Python'
                          : 'Cálculo descriptivo en Python · Red vial nacional',
                      style: const TextStyle(
                        color: Color(0xffa7cfc4),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
                : '$connectedCaps de $activeCaps capitales conectadas por carretera · $unconnected insulares/sin vía terrestre',
            style: const TextStyle(color: Color(0xffcce3dc), fontSize: 11.5),
          ),
          const SizedBox(height: 12),
          Row(
            children: activeMunis > 0
                ? [
                    _HeroMiniStat('$activeNodes', 'Localidades'),
                    _HeroMiniStat('$corridors', 'Corredores'),
                    _HeroMiniStat('$tolls', 'Peajes reales'),
                    _HeroMiniStat(
                      formatCopCompact(stats.tollStats.mean),
                      'Media Cat. ${stats.category}',
                    ),
                  ]
                : [
                    _HeroMiniStat('$corridors', 'Corredores'),
                    _HeroMiniStat('$tolls', 'Peajes reales'),
                    _HeroMiniStat(
                      formatCopCompact(stats.tollStats.mean),
                      'Media Cat. ${stats.category}',
                    ),
                    _HeroMiniStat('${stats.totalQueries}', 'Consultas'),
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

class _HistogramCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final MetricDistribution dist;
  final Color barColor;
  final String Function(double?) formatVal;
  final String Function(String) formatTick;

  const _HistogramCard({
    required this.icon,
    required this.title,
    required this.dist,
    required this.barColor,
    required this.formatVal,
    required this.formatTick,
  });

  @override
  Widget build(BuildContext context) {
    final rawMax = dist.histogram.fold<double>(
      1,
      (prev, b) => b.count > prev ? b.count.toDouble() : prev,
    );
    final step = (rawMax / 3).ceilToDouble().clamp(1.0, 100.0);
    final maxY = ((rawMax / step).ceil() * step).toDouble();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: barColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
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
              '${dist.population} · n=${dist.count} · excluidos null=${dist.excludedNull}',
              style: const TextStyle(fontSize: 11, color: PeraColors.inkMuted),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _StatPill('Mín', formatVal(dist.min)),
                _StatPill('Media', formatVal(dist.mean)),
                _StatPill('Mediana', formatVal(dist.median)),
                _StatPill('Máx', formatVal(dist.max)),
              ],
            ),
            const SizedBox(height: 14),
            if (dist.histogram.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('Sin observaciones en la revisión activa.'),
              )
            else
              SizedBox(
                height: 168,
                child: BarChart(
                  BarChartData(
                    maxY: maxY,
                    borderData: FlBorderData(show: false),
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      horizontalInterval: step,
                      getDrawingHorizontalLine: (_) => const FlLine(
                        color: PeraColors.border,
                        strokeWidth: 0.8,
                        dashArray: [4, 4],
                      ),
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
                          interval: step,
                          getTitlesWidget: (v, _) => Text(
                            v.toInt().toString(),
                            style: const TextStyle(
                              fontSize: 10,
                              color: PeraColors.inkMuted,
                            ),
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 26,
                          getTitlesWidget: (v, _) {
                            final i = v.toInt();
                            if (i < 0 || i >= dist.histogram.length) {
                              return const SizedBox.shrink();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: Text(
                                formatTick(dist.histogram[i].label),
                                style: const TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w600,
                                  color: PeraColors.inkSoft,
                                ),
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
                              width: 24,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(7),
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

class _StatPill extends StatelessWidget {
  final String label;
  final String value;
  const _StatPill(this.label, this.value);

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: PeraColors.sage,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 10, color: PeraColors.inkMuted),
          ),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: PeraColors.ink,
            ),
          ),
        ],
      ),
    ),
  );
}

class _RankedBarRow extends StatelessWidget {
  final int rank;
  final String label;
  final String valueText;
  final double fraction;
  final Color color;

  const _RankedBarRow({
    required this.rank,
    required this.label,
    required this.valueText,
    required this.fraction,
    required this.color,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: rank <= 3
                ? color.withValues(alpha: 0.16)
                : PeraColors.sage,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            '$rank',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: rank <= 3 ? color : PeraColors.inkSoft,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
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
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: PeraColors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    valueText,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: PeraColors.ink,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: fraction.clamp(0.0, 1.0),
                  minHeight: 7,
                  backgroundColor: PeraColors.sage,
                  valueColor: AlwaysStoppedAnimation(color),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
