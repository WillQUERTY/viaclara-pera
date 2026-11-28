import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/pera_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/models.dart';
import '../../state/pera_controller.dart';
import 'widgets/city_picker_sheet.dart';
import 'widgets/pilot_cordialidad_sheet.dart';
import 'widgets/route_map_view.dart';
import 'widgets/route_results_section.dart';
import 'widgets/vehicle_profile_sheet.dart';

class PlannerScreen extends ConsumerStatefulWidget {
  const PlannerScreen({super.key});

  @override
  ConsumerState<PlannerScreen> createState() => _PlannerScreenState();
}

class _PlannerScreenState extends ConsumerState<PlannerScreen> {
  late final Future<List<Polyline>> _nationalRoads;

  @override
  void initState() {
    super.initState();
    _nationalRoads = rootBundle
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

  Future<void> _pickCity(
    bool isOrigin,
    List<CityNode> locations,
    TripConfig trip,
  ) async {
    final chosen = await showModalBottomSheet<CityNode>(
      context: context,
      isScrollControlled: true,
      backgroundColor: PeraColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => CityPickerSheet(
        title: isOrigin ? 'Origen' : 'Destino',
        locations: locations,
        selectedId: isOrigin ? trip.originId : trip.destId,
      ),
    );
    if (!mounted || chosen == null) return;
    await ref
        .read(peraControllerProvider.notifier)
        .setEndpoints(
          originId: isOrigin ? chosen.id : null,
          destId: isOrigin ? null : chosen.id,
        );
  }

  Future<void> _editVehicleSheet(TripConfig trip) async {
    final updated = await showModalBottomSheet<VehicleProfileResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: PeraColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => VehicleProfileSheet(
        initialEffMPerL: trip.efficiencyMPerL,
        initialPriceCentPerL: trip.priceCentPerL,
        initialCategory: trip.vehicleCategory,
      ),
    );
    if (!mounted || updated == null) return;
    await ref
        .read(peraControllerProvider.notifier)
        .updateVehicleProfile(
          efficiencyMPerL: updated.effMPerL,
          priceCentPerL: updated.priceCentPerL,
          vehicleCategory: updated.category,
        );
  }

  Future<void> _openPilotOsmModal() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: PeraColors.paper,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => const PilotCordialidadSheet(),
  );

  @override
  Widget build(BuildContext context) {
    final ws = ref.watch(peraControllerProvider);
    final ctrl = ref.read(peraControllerProvider.notifier);
    final locations = ws.activeLocations;
    final trip = ws.trip;
    final originNode = ws.findActiveNode(trip.originId);
    final destNode = ws.findActiveNode(trip.destId);
    final cmp = ws.activeComparison;
    final activeOutcome = cmp?.byCriterion(ws.selectedCriterion);

    if (ws.health != null && ws.health!.activeNodes == 0) {
      return _EmptySessionCard(
        onLoadColombia: () => ctrl.initializeSession('national_municipal'),
      );
    }

    final effLabel = (trip.efficiencyMPerL / 1000.0)
        .toStringAsFixed(trip.efficiencyMPerL % 1000 == 0 ? 0 : 1)
        .replaceAll('.', ',');

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 28),
      children: [
        // 1. Compact route & vehicle selector card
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
                        onTap: () => _pickCity(true, locations, trip),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: IconButton.filledTonal(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Invertir ciudades',
                        onPressed: ctrl.swapEndpoints,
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
                        onTap: () => _pickCity(false, locations, trip),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                InkWell(
                  onTap: () => _editVehicleSheet(trip),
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
                            '${vehicleCategoryShort(trip.vehicleCategory)} (Cat. ${trip.vehicleCategory}) · $effLabel km/L · ${formatCop(trip.priceCentPerL)}/L',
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

        // 2. Popular Colombia routes strip (technical pilot only appears when Technical Mode is ON)
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              if (ws.technicalMode)
                _MiniActionPill(
                  icon: Icons.verified_outlined,
                  label: 'Piloto OSM',
                  accent: true,
                  onTap: _openPilotOsmModal,
                ),
              for (final p in _presets)
                if (locations.any((c) => c.id == p.from) &&
                    locations.any((c) => c.id == p.to))
                  _MiniActionPill(
                    label: p.label,
                    selected: trip.originId == p.from && trip.destId == p.to,
                    onTap: () =>
                        ctrl.setEndpoints(originId: p.from, destId: p.to),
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
                    onPressed: ctrl.refreshAll,
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],

        // 3. Interactive map + comparison strip + KPI card + vertical timeline
        if (cmp != null && activeOutcome != null) ...[
          if (activeOutcome.hasPath) ...[
            Stack(
              children: [
                SizedBox(
                  height: 295,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(color: PeraColors.border),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: RouteMapView(
                        backgroundRoads: _nationalRoads,
                        comparison: cmp,
                        activeOutcome: activeOutcome,
                        useMapTiles: ws.useMapTiles,
                        onToggleMapTiles: ctrl.toggleMapTiles,
                      ),
                    ),
                  ),
                ),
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
                        Icon(
                          ws.technicalMode
                              ? Icons.memory_rounded
                              : Icons.route_rounded,
                          size: 13,
                          color: const Color(0xff5eead4),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          ws.technicalMode
                              ? (cmp.distinctRouteCount > 1
                                    ? '${cmp.distinctRouteCount} rutas · C++ (${activeOutcome.settledStates} est.)'
                                    : 'C++ · ${activeOutcome.settledStates} estados')
                              : (cmp.distinctRouteCount > 1
                                    ? '${cmp.distinctRouteCount} opciones de ruta'
                                    : 'Ruta óptima'),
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
                    bottom: 10,
                    left: 10,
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
          CriterionStrip(
            comparison: cmp,
            selectedCriterion: ws.selectedCriterion,
            onSelect: ctrl.selectCriterion,
          ),
          const SizedBox(height: 10),
          if (!activeOutcome.hasPath)
            NoRouteBanner(comparison: cmp, outcome: activeOutcome)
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
                  ws.technicalMode
                      ? 'Resultado guardado · Rev. ${cmp.revisionNumber} · ${cmp.calculatedAt.substring(0, 16).replaceAll('T', ' ')} UTC'
                      : 'Viaje reciente · ${cmp.origin.name} → ${cmp.destination.name}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: PeraColors.gold,
                  ),
                ),
              ),
            RouteKpiHeroCard(
              comparison: cmp,
              outcome: activeOutcome,
              onSimulateDetour: () =>
                  ref.read(tabIndexProvider.notifier).setTab(1),
            ),
            const SizedBox(height: 12),
            RouteTimelineCard(outcome: activeOutcome),
          ],
        ] else if (ws.loading) ...[
          const SizedBox(
            height: 220,
            child: Center(child: CircularProgressIndicator()),
          ),
        ],

        if (ws.savedHistory.length > 1) ...[
          const SizedBox(height: 14),
          const Text(
            'Viajes recientes',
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
                        ws.technicalMode
                            ? '${item.origin.name} → ${item.destination.name} (r${item.revisionNumber})'
                            : '${item.origin.name} → ${item.destination.name}',
                        style: const TextStyle(fontSize: 11),
                      ),
                      onPressed: () => ctrl.openSavedComparison(item),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  static const _presets = [
    (from: 'valledupar', to: 'agustin_codazzi', label: 'Valledupar → Codazzi'),
    (from: 'agustin_codazzi', to: 'barranquilla', label: 'Codazzi → B/quilla'),
    (from: 'valledupar', to: 'barranquilla', label: 'Valledupar → B/quilla'),
    (from: 'valledupar', to: 'bucaramanga', label: 'Valledupar → B/manga'),
    (from: 'bogota', to: 'buenaventura', label: 'Bogotá → Buenaventura'),
    (
      from: 'valledupar',
      to: 'santa_cruz_de_mompox',
      label: 'Valledupar → Mompox',
    ),
    (from: 'bogota', to: 'leticia', label: 'Bogotá → Leticia'),
  ];
}

class _EmptySessionCard extends StatelessWidget {
  final VoidCallback onLoadColombia;
  const _EmptySessionCard({required this.onLoadColombia});

  @override
  Widget build(BuildContext context) => Padding(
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
                'No se precargó ningún mapa automáticamente. Carga la red vial de Colombia o configura tus destinos en Ajustes.',
                textAlign: TextAlign.center,
                style: TextStyle(color: PeraColors.inkSoft, fontSize: 13),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onLoadColombia,
                icon: const Icon(Icons.public),
                label: const Text('Cargar red de Colombia'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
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
