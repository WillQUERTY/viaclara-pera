import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../models/pera_models.dart';
import '../state/pera_state.dart';
import '../theme.dart';

class PlannerScreen extends ConsumerStatefulWidget {
  const PlannerScreen({super.key});

  @override
  ConsumerState<PlannerScreen> createState() => _PlannerScreenState();
}

class _PlannerScreenState extends ConsumerState<PlannerScreen> {
  String? originId;
  String? destId;
  String vehicleCategory = 'I';
  int effMPerL = 12500;
  int priceCentPerL = 400000;
  late final Future<List<Polyline>> nationalRoads;
  bool autoTriggered = false;

  @override
  void initState() {
    super.initState();
    nationalRoads = rootBundle
        .loadString('assets/colombia_network.json')
        .then(
          (raw) => (jsonDecode(raw) as List)
              .map(
                (line) => Polyline(
                  points: (line as List).map((p) => lonLatToPoint(p)).toList(),
                  strokeWidth: 1.35,
                  color: PeraColors.mapRoad,
                ),
              )
              .toList(),
        )
        .catchError((_) => <Polyline>[]);
  }

  void _syncDefaults(List<CityNode> capitals) {
    if (capitals.isEmpty) {
      originId = null;
      destId = null;
      return;
    }
    final ids = capitals.map((c) => c.id).toSet();
    if (originId == null || !ids.contains(originId)) {
      originId = ids.contains('valledupar') ? 'valledupar' : capitals.first.id;
    }
    if (destId == null || !ids.contains(destId)) {
      destId = ids.contains('barranquilla')
          ? 'barranquilla'
          : (capitals.length > 1 ? capitals[1].id : capitals.first.id);
    }
  }

  Future<void> _calculate() async {
    if (originId == null || destId == null) return;
    await ref
        .read(peraControllerProvider.notifier)
        .compare(
          origin: originId!,
          destination: destId!,
          efficiencyMPerL: effMPerL,
          priceCentPerL: priceCentPerL,
          vehicleCategory: vehicleCategory,
          includeTrace: true,
        );
  }

  Future<void> _pickCity(bool isOrigin, List<CityNode> locations) async {
    final chosen = await showModalBottomSheet<CityNode>(
      context: context,
      isScrollControlled: true,
      backgroundColor: PeraColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _CityPickerSheet(
        title: isOrigin ? 'Origen' : 'Destino',
        locations: locations,
        selectedId: isOrigin ? originId : destId,
      ),
    );
    if (!mounted) return;
    if (chosen != null) {
      setState(() {
        if (isOrigin) {
          originId = chosen.id;
        } else {
          destId = chosen.id;
        }
      });
      await _calculate();
    }
  }

  Future<void> _editVehicleSheet() async {
    final updated =
        await showModalBottomSheet<({int effMPerL, int priceCentPerL, String category})>(
          context: context,
          isScrollControlled: true,
          backgroundColor: PeraColors.paper,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          builder: (_) => _VehicleProfileSheet(
            initialEffMPerL: effMPerL,
            initialPriceCentPerL: priceCentPerL,
            initialCategory: vehicleCategory,
          ),
        );
    if (!mounted || updated == null) return;
    setState(() {
      effMPerL = updated.effMPerL;
      priceCentPerL = updated.priceCentPerL;
      vehicleCategory = updated.category;
    });
    await _calculate();
  }

  void _applyPreset(String o, String d) {
    setState(() {
      originId = o;
      destId = d;
    });
    _calculate();
  }

  Future<void> _openPilotOsmModal() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: PeraColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => const _PilotCordialidadSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ws = ref.watch(peraControllerProvider);
    final locations = ws.activeLocations;
    _syncDefaults(locations);

    if (!autoTriggered &&
        locations.length >= 2 &&
        ws.activeComparison == null &&
        !ws.loading) {
      autoTriggered = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _calculate();
      });
    }

    CityNode? findNode(String? id) {
      for (final c in locations) {
        if (c.id == id) return c;
      }
      return null;
    }

    final originNode = findNode(originId);
    final destNode = findNode(destId);
    final cmp = ws.activeComparison;
    final activeOutcome = cmp?.byCriterion(ws.selectedCriterion);

    if (ws.health != null && ws.health!.activeNodes == 0) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: Card(
            color: PeraColors.surface,
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: const BoxDecoration(
                      color: PeraColors.goldSoft,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.explore_off_outlined,
                      size: 32,
                      color: PeraColors.gold,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Sesión iniciada vacía',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: PeraColors.ink,
                      fontSize: 18,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'No se precargó ningún dataset automáticamente. Carga la red completa de Colombia o crea tus propias rutas en Gestión.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: PeraColors.inkSoft, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => ref
                        .read(peraControllerProvider.notifier)
                        .initializeSession('national_municipal'),
                    icon: const Icon(Icons.public),
                    label: const Text('Cargar red Colombia (32 capitales)'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final effLabel = (effMPerL / 1000.0)
        .toStringAsFixed(effMPerL % 1000 == 0 ? 0 : 1)
        .replaceAll('.', ',');

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 28),
      children: [
        // 1. COMPACT ROUTE & VEHICLE HEADER (takes <125px so Map is hero above the fold!)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _CompactCityButton(
                        dotColor: PeraColors.teal,
                        label: 'Origen',
                        node: originNode,
                        onTap: () => _pickCity(true, locations),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: IconButton.filledTonal(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Invertir ciudades',
                        onPressed: () {
                          setState(() {
                            final tmp = originId;
                            originId = destId;
                            destId = tmp;
                          });
                          _calculate();
                        },
                        icon: const Icon(
                          Icons.swap_horiz_rounded,
                          size: 18,
                          color: PeraColors.teal,
                        ),
                      ),
                    ),
                    Expanded(
                      child: _CompactCityButton(
                        dotColor: PeraColors.gold,
                        label: 'Destino',
                        node: destNode,
                        onTap: () => _pickCity(false, locations),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Compact vehicle summary strip -> opens modal sheet to edit
                InkWell(
                  onTap: _editVehicleSheet,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: PeraColors.sage,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.directions_car_rounded,
                          size: 16,
                          color: PeraColors.teal,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Cat. $vehicleCategory · $effLabel km/L · ${formatCop(priceCentPerL)}/L',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: PeraColors.ink,
                            ),
                          ),
                        ),
                        const Text(
                          'Editar',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: PeraColors.teal,
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: PeraColors.teal,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),

        // 2. QUICK PRESET CORRIDORS + PILOTO OSM PILL
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _MiniActionPill(
                icon: Icons.verified_outlined,
                label: 'Piloto OSM',
                accent: true,
                onTap: _openPilotOsmModal,
              ),
              if (locations.any((c) => c.id == 'valledupar') &&
                  locations.any((c) => c.id == 'agustin_codazzi'))
                _MiniActionPill(
                  label: 'Valledupar → Codazzi',
                  selected:
                      originId == 'valledupar' && destId == 'agustin_codazzi',
                  onTap: () => _applyPreset('valledupar', 'agustin_codazzi'),
                ),
              if (locations.any((c) => c.id == 'agustin_codazzi') &&
                  locations.any((c) => c.id == 'barranquilla'))
                _MiniActionPill(
                  label: 'Codazzi → B/quilla',
                  selected:
                      originId == 'agustin_codazzi' && destId == 'barranquilla',
                  onTap: () => _applyPreset('agustin_codazzi', 'barranquilla'),
                ),
              if (locations.any((c) => c.id == 'valledupar') &&
                  locations.any((c) => c.id == 'barranquilla'))
                _MiniActionPill(
                  label: 'Valledupar → B/quilla',
                  selected: originId == 'valledupar' && destId == 'barranquilla',
                  onTap: () => _applyPreset('valledupar', 'barranquilla'),
                ),
              if (locations.any((c) => c.id == 'valledupar') &&
                  locations.any((c) => c.id == 'bucaramanga'))
                _MiniActionPill(
                  label: 'Valledupar → B/manga',
                  selected: originId == 'valledupar' && destId == 'bucaramanga',
                  onTap: () => _applyPreset('valledupar', 'bucaramanga'),
                ),
              if (locations.any((c) => c.id == 'bogota') &&
                  locations.any((c) => c.id == 'buenaventura'))
                _MiniActionPill(
                  label: 'Bogotá → Buenaventura',
                  selected: originId == 'bogota' && destId == 'buenaventura',
                  onTap: () => _applyPreset('bogota', 'buenaventura'),
                ),
              if (locations.any((c) => c.id == 'valledupar') &&
                  locations.any((c) => c.id == 'santa_cruz_de_mompox'))
                _MiniActionPill(
                  label: 'Valledupar → Mompox',
                  selected:
                      originId == 'valledupar' &&
                      destId == 'santa_cruz_de_mompox',
                  onTap: () =>
                      _applyPreset('valledupar', 'santa_cruz_de_mompox'),
                ),
              if (locations.any((c) => c.id == 'bogota') &&
                  locations.any((c) => c.id == 'leticia'))
                _MiniActionPill(
                  label: 'Bogotá → Leticia',
                  selected: originId == 'bogota' && destId == 'leticia',
                  onTap: () => _applyPreset('bogota', 'leticia'),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        if (ws.error != null) ...[
          Card(
            color: PeraColors.dangerSoft,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const Icon(Icons.wifi_off_rounded, color: PeraColors.danger),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      ws.error!,
                      style: const TextStyle(
                        color: PeraColors.danger,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () =>
                        ref.read(peraControllerProvider.notifier).refreshAll(),
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],

        // 3. HERO INTERACTIVE MAP RIGHT ABOVE THE FOLD!
        if (cmp != null && activeOutcome != null) ...[
          if (activeOutcome.hasPath) ...[
            Stack(
              children: [
                SizedBox(
                  height: 270,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(color: PeraColors.border),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: _RouteMapView(
                        backgroundRoads: nationalRoads,
                        comparison: cmp,
                        activeOutcome: activeOutcome,
                      ),
                    ),
                  ),
                ),
                // Top-left floating route badge
                Positioned(
                  top: 10,
                  left: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: PeraColors.ink.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.memory_rounded,
                          size: 13,
                          color: Color(0xff5eead4),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          cmp.distinctRouteCount > 1
                              ? '${cmp.distinctRouteCount} rutas halladas · C++ (${activeOutcome.settledStates} est.)'
                              : 'C++ · ${activeOutcome.settledStates} estados',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (ws.loading)
                  const Positioned(
                    top: 10,
                    right: 10,
                    child: CircleAvatar(
                      radius: 14,
                      backgroundColor: Colors.white,
                      child: SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
          ],

          // 4. CRITERION COMPARISON STRIP (badges alternative routes!)
          SizedBox(
            height: 62,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: cmp.results.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, idx) {
                final r = cmp.results[idx];
                final isSelected = ws.selectedCriterion == r.criterion;
                final primaryEdges =
                    cmp.byCriterion('total_cost')?.edgeIds.join(',') ?? '';
                final isAlternative =
                    r.hasPath &&
                    primaryEdges.isNotEmpty &&
                    r.edgeIds.join(',') != primaryEdges;
                return InkWell(
                  onTap: () => ref
                      .read(peraControllerProvider.notifier)
                      .selectCriterion(r.criterion),
                  borderRadius: BorderRadius.circular(14),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected ? PeraColors.ink : PeraColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected
                            ? PeraColors.ink
                            : (isAlternative
                                  ? PeraColors.gold
                                  : PeraColors.border),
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
                          _criterionMetricText(r),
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
          ),
          const SizedBox(height: 10),

          // 5. HERO TOTAL & METRICS OR HONEST NO_ROUTE BANNER
          if (!activeOutcome.hasPath)
            Card(
              color: PeraColors.goldSoft,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.directions_boat_outlined,
                          color: PeraColors.gold,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${cmp.origin.name} → ${cmp.destination.name} · ${statusLabel(activeOutcome.status)}',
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
                    Text(
                      activeOutcome.message,
                      style: const TextStyle(fontSize: 13),
                    ),
                    for (final w in activeOutcome.warnings)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '• $w',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                  ],
                ),
              ),
            )
          else ...[
            if (cmp.isSavedSnapshot)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: PeraColors.goldSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Resultado guardado · Rev. ${cmp.revisionNumber} · ${cmp.calculatedAt.substring(0, 16).replaceAll('T', ' ')} UTC',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: PeraColors.gold,
                  ),
                ),
              ),

            // Refined dark emerald KPI card
            Container(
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
                              '${criterionLabel(activeOutcome.criterion)} · Cat. ${cmp.vehicleCategory}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xffa7cfc4),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              formatCop(activeOutcome.totalCostCent),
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
                              formatKm(activeOutcome.distanceM),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                              ),
                            ),
                            Text(
                              formatDuration(activeOutcome.durationS),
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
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
                                'Combustible (${activeOutcome.fuelLiters?.toStringAsFixed(1).replaceAll('.', ',') ?? '-'} L)',
                            value: formatCop(activeOutcome.fuelCostCent),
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
                                'Peajes (${activeOutcome.chargedTolls.length} ${activeOutcome.chargedTolls.length == 1 ? "cobro" : "cobros"})',
                            value: formatCop(activeOutcome.tollCostCent),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 6. VERTICAL TIMELINE: SEGMENTS & TOLLS
            Card(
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
                          '${activeOutcome.edges.length} tramos',
                          style: const TextStyle(
                            fontSize: 12,
                            color: PeraColors.inkMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (final entry in activeOutcome.edges.indexed)
                      _TimelineSegmentTile(
                        segment: entry.$2,
                        tolls: activeOutcome.chargedTolls
                            .where((t) => t.edgeId == entry.$2.id)
                            .toList(),
                        isLast: entry.$1 == activeOutcome.edges.length - 1,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ] else if (ws.loading) ...[
          const SizedBox(
            height: 220,
            child: Center(child: CircularProgressIndicator()),
          ),
        ],

        // Saved Offline History (R15)
        if (ws.savedHistory.length > 1) ...[
          const SizedBox(height: 14),
          const Text(
            'Consultas guardadas',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: PeraColors.inkSoft,
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final item in ws.savedHistory)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      label: Text(
                        '${item.origin.name} → ${item.destination.name} (r${item.revisionNumber})',
                        style: const TextStyle(fontSize: 11),
                      ),
                      onPressed: () => ref
                          .read(peraControllerProvider.notifier)
                          .openSavedComparison(item),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  String _criterionMetricText(RouteOutcome r) {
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
}

class _CompactCityButton extends StatelessWidget {
  final Color dotColor;
  final String label;
  final CityNode? node;
  final VoidCallback onTap;
  const _CompactCityButton({
    required this.dotColor,
    required this.label,
    required this.node,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: PeraColors.paper,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PeraColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 10,
                    color: PeraColors.inkMuted,
                  ),
                ),
                Text(
                  node?.name ?? 'Elegir',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: PeraColors.ink,
                    fontSize: 13.5,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 18,
            color: PeraColors.inkMuted,
          ),
        ],
      ),
    ),
  );
}

class _MiniActionPill extends StatelessWidget {
  final IconData? icon;
  final String label;
  final bool accent;
  final bool selected;
  final VoidCallback onTap;

  const _MiniActionPill({
    this.icon,
    required this.label,
    this.accent = false,
    this.selected = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 6),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: accent
              ? PeraColors.tealSoft
              : (selected ? PeraColors.ink : PeraColors.surface),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: accent
                ? PeraColors.teal
                : (selected ? PeraColors.ink : PeraColors.border),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 14,
                color: accent ? PeraColors.teal : PeraColors.ink,
              ),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: accent
                    ? PeraColors.teal
                    : (selected ? Colors.white : PeraColors.ink),
              ),
            ),
          ],
        ),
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

String _foldAccents(String s) => s
    .toLowerCase()
    .replaceAll('á', 'a')
    .replaceAll('é', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll('ú', 'u')
    .replaceAll('ü', 'u')
    .replaceAll('ñ', 'n');

class _CityPickerSheet extends StatefulWidget {
  final String title;
  final List<CityNode> locations;
  final String? selectedId;
  const _CityPickerSheet({
    required this.title,
    required this.locations,
    required this.selectedId,
  });

  @override
  State<_CityPickerSheet> createState() => _CityPickerSheetState();
}

class _CityPickerSheetState extends State<_CityPickerSheet> {
  String query = '';
  String filterMode = 'all'; // all | capitals | cesar | municipalities

  @override
  Widget build(BuildContext context) {
    final q = _foldAccents(query.trim());
    final capCount = widget.locations.where((c) => c.isCapital).length;
    final muniCount = widget.locations.length - capCount;
    final cesarCount = widget.locations
        .where((c) => _foldAccents(c.department) == 'cesar')
        .length;

    final filtered = widget.locations.where((c) {
      if (filterMode == 'capitals' && !c.isCapital) return false;
      if (filterMode == 'municipalities' && c.isCapital) return false;
      if (filterMode == 'cesar' && _foldAccents(c.department) != 'cesar') {
        return false;
      }
      if (q.isEmpty) return true;
      return _foldAccents(c.name).contains(q) ||
          _foldAccents(c.department).contains(q) ||
          c.divipolaCode.contains(q);
    }).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      maxChildSize: 0.94,
      builder: (sheetCtx, ctrl) => Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.viewInsetsOf(sheetCtx).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${widget.title} · ${filtered.length} localidades',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: PeraColors.ink,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Buscar municipio, capital, depto o DIVIPOLA...',
              ),
              onChanged: (v) => setState(() => query = v),
            ),
            if (muniCount > 0) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 34,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _FilterPill(
                      label: 'Todos (${widget.locations.length})',
                      selected: filterMode == 'all',
                      onTap: () => setState(() => filterMode = 'all'),
                    ),
                    _FilterPill(
                      label: 'Capitales ($capCount)',
                      selected: filterMode == 'capitals',
                      onTap: () => setState(() => filterMode = 'capitals'),
                    ),
                    if (cesarCount > 1)
                      _FilterPill(
                        label: 'Cesar ($cesarCount)',
                        selected: filterMode == 'cesar',
                        onTap: () => setState(() => filterMode = 'cesar'),
                      ),
                    _FilterPill(
                      label: 'Municipios ($muniCount)',
                      selected: filterMode == 'municipalities',
                      onTap: () =>
                          setState(() => filterMode = 'municipalities'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                controller: ctrl,
                itemCount: filtered.length,
                itemBuilder: (_, i) {
                  final c = filtered[i];
                  return ListTile(
                    selected: c.id == widget.selectedId,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    leading: CircleAvatar(
                      radius: 17,
                      backgroundColor: c.isCapital
                          ? PeraColors.tealSoft
                          : PeraColors.sage,
                      child: Icon(
                        c.isCapital
                            ? Icons.location_city_rounded
                            : Icons.place_outlined,
                        size: 17,
                        color: c.isCapital
                            ? PeraColors.teal
                            : PeraColors.inkSoft,
                      ),
                    ),
                    title: Text(
                      c.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${c.department} · ${c.isCapital ? "Capital" : "Municipio"} · ${c.divipolaCode}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: c.roadConnected
                        ? const Icon(
                            Icons.directions_car_outlined,
                            size: 18,
                            color: PeraColors.teal,
                          )
                        : Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: PeraColors.goldSoft,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Text(
                              'Sin vía',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: PeraColors.gold,
                              ),
                            ),
                          ),
                    onTap: () => Navigator.pop(context, c),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 6),
    child: ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 11.5)),
      selected: selected,
      visualDensity: VisualDensity.compact,
      onSelected: (_) => onTap(),
    ),
  );
}

class _VehicleProfileSheet extends StatefulWidget {
  final int initialEffMPerL;
  final int initialPriceCentPerL;
  final String initialCategory;

  const _VehicleProfileSheet({
    required this.initialEffMPerL,
    required this.initialPriceCentPerL,
    required this.initialCategory,
  });

  @override
  State<_VehicleProfileSheet> createState() => _VehicleProfileSheetState();
}

class _VehicleProfileSheetState extends State<_VehicleProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _effCtrl;
  late final TextEditingController _priceCtrl;
  late String _category;

  @override
  void initState() {
    super.initState();
    _effCtrl = TextEditingController(
      text: (widget.initialEffMPerL / 1000.0)
          .toStringAsFixed(widget.initialEffMPerL % 1000 == 0 ? 0 : 1)
          .replaceAll('.', ','),
    );
    _priceCtrl = TextEditingController(
      text: (widget.initialPriceCentPerL / 100.0).toStringAsFixed(0),
    );
    _category = widget.initialCategory;
  }

  @override
  void dispose() {
    _effCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          18,
          18,
          18,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Perfil del vehículo y combustible',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: PeraColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'C++ calcula combustible por arista con redondeo entero exacto al centavo.',
                style: TextStyle(fontSize: 12, color: PeraColors.inkSoft),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _effCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Rendimiento (km/L)',
                        hintText: '12,5',
                      ),
                      validator: (v) =>
                          parseScaledDecimal(v ?? '', 3, 100, 1000000) == null
                          ? '0,1 a 1000'
                          : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _priceCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Precio (COP/L)',
                        hintText: '4000',
                      ),
                      validator: (v) =>
                          parseScaledDecimal(v ?? '', 2, 1, 10000000) == null
                          ? '0,01 a 100000'
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'Categoría tarifaria de peaje',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: PeraColors.inkSoft,
                ),
              ),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'I', label: Text('I')),
                  ButtonSegment(value: 'II', label: Text('II')),
                  ButtonSegment(value: 'III', label: Text('III')),
                  ButtonSegment(value: 'IV', label: Text('IV')),
                  ButtonSegment(value: 'V', label: Text('V')),
                ],
                selected: {_category},
                onSelectionChanged: (s) => setState(() => _category = s.first),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () {
                  if (!_formKey.currentState!.validate()) return;
                  final e = parseScaledDecimal(_effCtrl.text, 3, 100, 1000000);
                  final p = parseScaledDecimal(_priceCtrl.text, 2, 1, 10000000);
                  if (e == null || p == null) return;
                  Navigator.pop(context, (
                    effMPerL: e,
                    priceCentPerL: p,
                    category: _category,
                  ));
                },
                icon: const Icon(Icons.check_rounded),
                label: const Text('Aplicar y recalcular'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RouteMapView extends StatefulWidget {
  final Future<List<Polyline>> backgroundRoads;
  final RouteComparison comparison;
  final RouteOutcome activeOutcome;

  const _RouteMapView({
    required this.backgroundRoads,
    required this.comparison,
    required this.activeOutcome,
  });

  @override
  State<_RouteMapView> createState() => _RouteMapViewState();
}

class _RouteMapViewState extends State<_RouteMapView> {
  final _mapController = MapController();
  bool _mapReady = false;

  String get _routeSignature =>
      '${widget.comparison.origin.id}_${widget.comparison.destination.id}_'
      '${widget.activeOutcome.criterion}_${widget.comparison.revisionNumber}';

  List<LatLng> _routePoints() => widget.activeOutcome.coordinates.isNotEmpty
      ? widget.activeOutcome.coordinates
      : [
          LatLng(widget.comparison.origin.lat, widget.comparison.origin.lon),
          LatLng(
            widget.comparison.destination.lat,
            widget.comparison.destination.lon,
          ),
        ];

  void _fitCameraToRoute() {
    if (!_mapReady || !mounted) return;
    final pts = _routePoints();
    if (pts.isEmpty) return;
    final bounds = LatLngBounds.fromPoints(pts);
    if (bounds.southWest == bounds.northEast) {
      _mapController.move(pts.first, 10.0);
    } else {
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.all(36),
          maxZoom: 13.0,
          minZoom: 4.5,
        ),
      );
    }
  }

  @override
  void didUpdateWidget(covariant _RouteMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldSig =
        '${oldWidget.comparison.origin.id}_${oldWidget.comparison.destination.id}_'
        '${oldWidget.activeOutcome.criterion}_${oldWidget.comparison.revisionNumber}';
    if (oldSig != _routeSignature) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitCameraToRoute());
    }
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pts = _routePoints();
    final initialBounds = LatLngBounds.fromPoints(pts);
    final initialCenter = pts.isEmpty
        ? const LatLng(4.6097, -74.0817)
        : initialBounds.center;

    return FutureBuilder<List<Polyline>>(
      future: widget.backgroundRoads,
      builder: (context, bg) => FlutterMap(
        mapController: _mapController,
        options: MapOptions(
          backgroundColor: PeraColors.mapBg,
          initialCenter: initialCenter,
          initialZoom: 6.2,
          initialCameraFit: initialBounds.southWest == initialBounds.northEast
              ? null
              : CameraFit.bounds(
                  bounds: initialBounds,
                  padding: const EdgeInsets.all(36),
                  maxZoom: 13.0,
                  minZoom: 4.5,
                ),
          onMapReady: () {
            _mapReady = true;
            _fitCameraToRoute();
          },
          interactionOptions: const InteractionOptions(
            flags:
                InteractiveFlag.drag |
                InteractiveFlag.pinchZoom |
                InteractiveFlag.doubleTapZoom,
          ),
        ),
        children: [
          if (bg.hasData) PolylineLayer(polylines: bg.requireData),
          PolylineLayer(
            polylines: [
              for (final alt in widget.comparison.results)
                if (alt.hasPath &&
                    alt.criterion != widget.activeOutcome.criterion &&
                    alt.coordinates.length >= 2)
                  Polyline(
                    points: alt.coordinates,
                    color: PeraColors.gold.withValues(alpha: 0.45),
                    strokeWidth: 3.0,
                  ),
              if (pts.length >= 2)
                Polyline(
                  points: pts,
                  color: PeraColors.teal,
                  strokeWidth: 4.8,
                  borderColor: Colors.white,
                  borderStrokeWidth: 1.8,
                ),
            ],
          ),
          MarkerLayer(
            markers: [
              for (final entry in widget.activeOutcome.chargedTolls.indexed)
                if (entry.$2.lat != null && entry.$2.lon != null)
                  Marker(
                    point: LatLng(entry.$2.lat!, entry.$2.lon!),
                    width: 24,
                    height: 24,
                    child: Tooltip(
                      message:
                          '${entry.$2.name} (${formatCop(entry.$2.amountCopCent)})',
                      child: CircleAvatar(
                        backgroundColor: PeraColors.gold,
                        child: Text(
                          '${entry.$1 + 1}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
              Marker(
                point: pts.first,
                width: 24,
                height: 24,
                child: const CircleAvatar(
                  backgroundColor: Colors.white,
                  child: Icon(
                    Icons.trip_origin,
                    color: PeraColors.teal,
                    size: 16,
                  ),
                ),
              ),
              Marker(
                point: pts.last,
                width: 26,
                height: 26,
                child: const CircleAvatar(
                  backgroundColor: PeraColors.ink,
                  child: Icon(Icons.flag, color: Colors.white, size: 15),
                ),
              ),
            ],
          ),
          Align(
            alignment: Alignment.bottomRight,
            child: ColoredBox(
              color: const Color(0xdfffffff),
              child: Text(
                widget.activeOutcome.schematic
                    ? ' Vista esquemática · Red PERA '
                    : ' © OpenStreetMap · ANI · INVÍAS ',
                style: const TextStyle(fontSize: 10),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PilotCordialidadSheet extends ConsumerStatefulWidget {
  const _PilotCordialidadSheet();
  @override
  ConsumerState<_PilotCordialidadSheet> createState() =>
      _PilotCordialidadSheetState();
}

class _PilotCordialidadSheetState
    extends ConsumerState<_PilotCordialidadSheet> {
  String direction = 'ida';
  Future<PilotCordialidadResult>? future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    future = ref
        .read(apiProvider)
        .getPilotCordialidad(
          direction,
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
          selected: {direction},
          onSelectionChanged: (s) => setState(() {
            direction = s.first;
            _load();
          }),
        ),
        const SizedBox(height: 12),
        FutureBuilder<PilotCordialidadResult>(
          future: future,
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
