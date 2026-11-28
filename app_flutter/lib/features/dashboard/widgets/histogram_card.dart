import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/pera_theme.dart';
import '../../../data/models/models.dart';

class HistogramCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final MetricDistribution dist;
  final Color barColor;
  final String Function(double?) formatVal;
  final String Function(String) formatTick;
  final bool technicalMode;
  final String? consumerSubtitle;

  const HistogramCard({
    super.key,
    required this.icon,
    required this.title,
    required this.dist,
    required this.barColor,
    required this.formatVal,
    required this.formatTick,
    this.technicalMode = false,
    this.consumerSubtitle,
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
              technicalMode
                  ? '${dist.population} · n=${dist.count} · excluidos null=${dist.excludedNull}'
                  : (consumerSubtitle ?? '${dist.count} registros analizados'),
              style: const TextStyle(fontSize: 11, color: PeraColors.inkMuted),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _StatPill('Mín', formatVal(dist.min)),
                _StatPill('Promedio', formatVal(dist.mean)),
                _StatPill('Mediana', formatVal(dist.median)),
                _StatPill('Máx', formatVal(dist.max)),
              ],
            ),
            const SizedBox(height: 14),
            if (dist.histogram.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('Sin observaciones en la red activa.'),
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
