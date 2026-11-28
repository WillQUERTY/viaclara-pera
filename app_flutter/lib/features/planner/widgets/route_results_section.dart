import 'package:flutter/material.dart';

import '../../../core/theme/pera_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';

class CriterionStrip extends StatelessWidget {
  final RouteComparison comparison;
  final String selectedCriterion;
  final ValueChanged<String> onSelect;

  const CriterionStrip({
    super.key,
    required this.comparison,
    required this.selectedCriterion,
    required this.onSelect,
  });

  String _metricText(RouteOutcome r) {
    if (!r.hasPath) return 'N/D';
    switch (r.criterion) {
      case 'distance':
        return formatKm(r.distanceM);
      case 'time':
        return formatDuration(r.durationS);
      case 'tolls':
        return formatCop(r.tollCostCent);
      case 'fuel':
        return formatCop(r.fuelCostCent);
      default:
        return formatCop(r.totalCostCent);
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryEdges =
        comparison.byCriterion('total_cost')?.edgeIds.join(',') ?? '';
    return SizedBox(
      height: 62,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: comparison.results.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, idx) {
          final r = comparison.results[idx];
          final isSelected = selectedCriterion == r.criterion;
          final isAlternative =
              r.hasPath &&
              primaryEdges.isNotEmpty &&
              r.edgeIds.join(',') != primaryEdges;
          return InkWell(
            onTap: () => onSelect(r.criterion),
            borderRadius: BorderRadius.circular(14),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected ? PeraColors.ink : PeraColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isSelected
                      ? PeraColors.ink
                      : (isAlternative ? PeraColors.gold : PeraColors.border),
                  width: isAlternative && !isSelected ? 1.5 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        criterionLabel(r.criterion),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isSelected
                              ? const Color(0xffb8d4cb)
                              : PeraColors.inkSoft,
                        ),
                      ),
                      if (isAlternative) ...[
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: PeraColors.gold,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'Alterna',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _metricText(r),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: isSelected ? Colors.white : PeraColors.ink,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class NoRouteBanner extends StatelessWidget {
  final RouteComparison comparison;
  final RouteOutcome outcome;
  const NoRouteBanner({
    super.key,
    required this.comparison,
    required this.outcome,
  });

  @override
  Widget build(BuildContext context) => Card(
    color: PeraColors.goldSoft,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.directions_boat_outlined, color: PeraColors.gold),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${comparison.origin.name} → ${comparison.destination.name} · ${statusLabel(outcome.status)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: PeraColors.ink,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(outcome.message, style: const TextStyle(fontSize: 13)),
          for (final w in outcome.warnings)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('• $w', style: const TextStyle(fontSize: 12)),
            ),
        ],
      ),
    ),
  );
}

class RouteKpiHeroCard extends StatelessWidget {
  final RouteComparison comparison;
  final RouteOutcome outcome;
  final VoidCallback? onSimulateDetour;

  const RouteKpiHeroCard({
    super.key,
    required this.comparison,
    required this.outcome,
    this.onSimulateDetour,
  });

  @override
  Widget build(BuildContext context) {
    final tollCount = outcome.chargedTolls.length;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [PeraColors.ink, Color(0xff194945)],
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
                      '${criterionLabel(outcome.criterion)} · ${vehicleCategoryShort(comparison.vehicleCategory)} (Cat. ${comparison.vehicleCategory})',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xffa7cfc4),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatCop(outcome.totalCostCent),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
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
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatKm(outcome.distanceM),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      formatDuration(outcome.durationS),
                      style: const TextStyle(
                        color: Color(0xffb8d4cb),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _InlineMetric(
                    icon: Icons.local_gas_station_rounded,
                    label:
                        'Gasolina (${outcome.fuelLiters?.toStringAsFixed(1).replaceAll('.', ',') ?? '-'} L)',
                    value: formatCop(outcome.fuelCostCent),
                  ),
                ),
                Container(
                  width: 1,
                  height: 28,
                  color: Colors.white.withValues(alpha: 0.16),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _InlineMetric(
                    icon: Icons.toll_rounded,
                    label:
                        'Peajes ($tollCount ${tollCount == 1 ? "cobro" : "cobros"})',
                    value: formatCop(outcome.tollCostCent),
                  ),
                ),
              ],
            ),
          ),
          if (onSimulateDetour != null) ...[
            const SizedBox(height: 10),
            InkWell(
              onTap: onSimulateDetour,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.alt_route_rounded,
                      size: 15,
                      color: Color(0xff5eead4),
                    ),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '¿Cierre en la vía? Simular desvío',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Color(0xffd7efe8),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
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

class RouteTimelineCard extends StatelessWidget {
  final RouteOutcome outcome;
  const RouteTimelineCard({super.key, required this.outcome});

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.timeline_rounded,
                size: 18,
                color: PeraColors.teal,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Itinerario y peajes en orden',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: PeraColors.ink,
                  ),
                ),
              ),
              Text(
                '${outcome.edges.length} tramos',
                style: const TextStyle(
                  fontSize: 12,
                  color: PeraColors.inkMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final entry in outcome.edges.indexed)
            _TimelineSegmentTile(
              segment: entry.$2,
              tolls: outcome.chargedTolls
                  .where((t) => t.edgeId == entry.$2.id)
                  .toList(),
              isLast: entry.$1 == outcome.edges.length - 1,
            ),
        ],
      ),
    ),
  );
}

class _InlineMetric extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _InlineMetric({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 17, color: const Color(0xff5eead4)),
      const SizedBox(width: 8),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xffb8d4cb), fontSize: 10.5),
            ),
            Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _TimelineSegmentTile extends StatelessWidget {
  final RouteSegment segment;
  final List<ChargedToll> tolls;
  final bool isLast;

  const _TimelineSegmentTile({
    required this.segment,
    required this.tolls,
    required this.isLast,
  });

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 22,
          child: Column(
            children: [
              Container(
                width: 10,
                height: 10,
                margin: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(
                  color: PeraColors.teal,
                  shape: BoxShape.circle,
                  border: Border.all(color: PeraColors.tealSoft, width: 2.5),
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    color: PeraColors.border,
                    margin: const EdgeInsets.symmetric(vertical: 3),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${segment.fromName} → ${segment.toName}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                          color: PeraColors.ink,
                        ),
                      ),
                    ),
                    Text(
                      formatKm(segment.distanceM),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                        color: PeraColors.teal,
                      ),
                    ),
                  ],
                ),
                Text(
                  '${segment.name} · ${formatDuration(segment.durationS)}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: PeraColors.inkSoft,
                  ),
                ),
                if (tolls.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    children: [
                      for (final t in tolls)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: PeraColors.goldSoft,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${t.name} · ${formatCop(t.amountCopCent)}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: PeraColors.gold,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
