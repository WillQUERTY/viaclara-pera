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
  final effCtrl = TextEditingController(text: '12,5');
  final priceCtrl = TextEditingController(text: '4000');
  final formKey = GlobalKey<FormState>();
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
                  strokeWidth: 1.4,
                  color: PeraColors.mapRoad,
                ),
              )
              .toList(),
        )
        .catchError((_) => <Polyline>[]);
  }

  @override
  void dispose() {
    effCtrl.dispose();
    priceCtrl.dispose();
    super.dispose();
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
    if (!formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final eff = parseScaledDecimal(effCtrl.text, 3, 100, 1000000);
    final price = parseScaledDecimal(priceCtrl.text, 2, 1, 10000000);
    if (eff == null || price == null) return;
    await ref
        .read(peraControllerProvider.notifier)
        .compare(
          origin: originId!,
          destination: destId!,
          efficiencyMPerL: eff,
          priceCentPerL: price,
          vehicleCategory: vehicleCategory,
          includeTrace: true,
        );
  }

  Future<void> _pickCity(bool isOrigin, List<CityNode> capitals) async {
    final chosen = await showModalBottomSheet<CityNode>(
      context: context,
      isScrollControlled: true,
      backgroundColor: PeraColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _CityPickerSheet(
        title: isOrigin ? 'Seleccionar origen' : 'Seleccionar destino',
        capitals: capitals,
        selectedId: isOrigin ? originId : destId,
      ),
    );
    if (chosen != null) {
      setState(() {
        if (isOrigin) {
          originId = chosen.id;
        } else {
          destId = chosen.id;
        }
      });
    }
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
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const _PilotCordialidadSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ws = ref.watch(peraControllerProvider);
    final capitals = ws.activeCapitals;
    _syncDefaults(capitals);

    if (!autoTriggered &&
        capitals.length >= 2 &&
        ws.activeComparison == null &&
        !ws.loading) {
      autoTriggered = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _calculate();
      });
    }

    CityNode? findNode(String? id) {
      for (final c in capitals) {
        if (c.id == id) return c;
      }
      return null;
    }

    final originNode = findNode(originId);
    final destNode = findNode(destId);
    final cmp = ws.activeComparison;
    final activeOutcome = cmp?.byCriterion(ws.selectedCriterion);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        // Quick presets + OSM Forensic Pilot launcher
        Row(
          children: [
            const Expanded(
              child: Text(
                'Planificador de rutas',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: PeraColors.ink,
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: _openPilotOsmModal,
              icon: const Icon(Icons.verified_outlined, size: 16),
              label: const Text('Piloto OSM'),
              style: OutlinedButton.styleFrom(
                foregroundColor: PeraColors.teal,
                side: const BorderSide(color: PeraColors.teal),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Empty session state (F01 / T18)
        if (ws.health != null && ws.health!.activeNodes == 0)
          Card(
            color: PeraColors.goldSoft,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Sesión iniciada vacía (sin datos precargados)',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: PeraColors.ink,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Carga la red nacional de 32 capitales o agrega tus propias ciudades y rutas en la pestaña Gestión.',
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => ref
                        .read(peraControllerProvider.notifier)
                        .initializeSession('national_default'),
                    icon: const Icon(Icons.public),
                    label: const Text('Cargar red Colombia (32 capitales)'),
                  ),
                ],
              ),
            ),
          )
        else ...[
          // Quick showcase chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                if (capitals.any((c) => c.id == 'valledupar') &&
                    capitals.any((c) => c.id == 'barranquilla'))
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      label: const Text('Valledupar → Barranquilla'),
                      onPressed: () =>
                          _applyPreset('valledupar', 'barranquilla'),
                    ),
                  ),
                if (capitals.any((c) => c.id == 'cartagena') &&
                    capitals.any((c) => c.id == 'barranquilla'))
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      label: const Text('Cartagena → Barranquilla'),
                      onPressed: () =>
                          _applyPreset('cartagena', 'barranquilla'),
                    ),
                  ),
                if (capitals.any((c) => c.id == 'bogota') &&
                    capitals.any((c) => c.id == 'medellin'))
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      label: const Text('Bogotá → Medellín'),
                      onPressed: () => _applyPreset('bogota', 'medellin'),
                    ),
                  ),
                if (capitals.any((c) => c.id == 'bogota') &&
                    capitals.any((c) => c.id == 'leticia'))
                  ActionChip(
                    label: const Text('Bogotá → Leticia (sin vía)'),
                    onPressed: () => _applyPreset('bogota', 'leticia'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Origin / Destination + Vehicle Profile Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Form(
                key: formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _CitySelectorTile(
                            label: 'Origen',
                            node: originNode,
                            onTap: () => _pickCity(true, capitals),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Invertir origen y destino',
                          onPressed: () {
                            setState(() {
                              final tmp = originId;
                              originId = destId;
                              destId = tmp;
                            });
                          },
                          icon: const Icon(
                            Icons.swap_horiz_rounded,
                            color: PeraColors.teal,
                          ),
                        ),
                        Expanded(
                          child: _CitySelectorTile(
                            label: 'Destino',
                            node: destNode,
                            onTap: () => _pickCity(false, capitals),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: effCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Rendimiento (km/L)',
                              hintText: '12,5',
                            ),
                            validator: (v) =>
                                parseScaledDecimal(v ?? '', 3, 100, 1000000) ==
                                    null
                                ? '0,1 a 1000 km/L'
                                : null,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: priceCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Combustible (COP/L)',
                              hintText: '4000',
                            ),
                            validator: (v) =>
                                parseScaledDecimal(v ?? '', 2, 1, 10000000) ==
                                    null
                                ? '0,01 a 100000'
                                : null,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Text(
                          'Categoría peaje:',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: PeraColors.inkSoft,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            children: [
                              for (final cat in ['I', 'II', 'III', 'IV', 'V'])
                                ChoiceChip(
                                  label: Text(cat),
                                  selected: vehicleCategory == cat,
                                  visualDensity: VisualDensity.compact,
                                  onSelected: (_) =>
                                      setState(() => vehicleCategory = cat),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: ws.loading ? null : _calculate,
                      icon: ws.loading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.alt_route_rounded),
                      label: const Text('Comparar rutas en motor C++'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],

        if (ws.error != null) ...[
          const SizedBox(height: 12),
          Card(
            color: PeraColors.dangerSoft,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const Icon(Icons.wifi_off_rounded, color: PeraColors.danger),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      ws.error!,
                      style: const TextStyle(color: PeraColors.danger),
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
        ],

        if (cmp != null && activeOutcome != null) ...[
          const SizedBox(height: 14),
          if (cmp.isSavedSnapshot)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: PeraColors.goldSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Resultado guardado · Rev. ${cmp.revisionNumber} · ${cmp.calculatedAt.substring(0, 16).replaceAll('T', ' ')} UTC',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: PeraColors.gold,
                ),
              ),
            ),

          // Multi-criterion comparison selector (3 projections + time + total cost)
          Text(
            '${cmp.origin.name} → ${cmp.destination.name}',
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: PeraColors.ink,
            ),
          ),
          Text(
            cmp.distinctRouteCount > 1
                ? 'Se encontraron ${cmp.distinctRouteCount} rutas alternativas según el criterio elegido · Rev. ${cmp.revisionNumber}'
                : (activeOutcome.hasPath
                      ? 'Los criterios activos convergen en el mismo recorrido · Rev. ${cmp.revisionNumber}'
                      : 'Estado: ${statusLabel(activeOutcome.status)} · Rev. ${cmp.revisionNumber}'),
            style: const TextStyle(fontSize: 12, color: PeraColors.inkSoft),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final r in cmp.results)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      selected: ws.selectedCriterion == r.criterion,
                      label: Text(_criterionChipText(r)),
                      onSelected: (_) => ref
                          .read(peraControllerProvider.notifier)
                          .selectCriterion(r.criterion),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),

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
                        const Icon(Icons.info_outline, color: PeraColors.gold),
                        const SizedBox(width: 8),
                        Text(
                          statusLabel(activeOutcome.status),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: PeraColors.ink,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(activeOutcome.message),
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
            // Primary KPI summary card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: PeraColors.ink,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${criterionLabel(activeOutcome.criterion)} · Cat. ${cmp.vehicleCategory}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xffb8d4cb),
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'C++ · ${activeOutcome.settledStates} estados',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    formatCop(activeOutcome.totalCostCent),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _KpiCol('Distancia', formatKm(activeOutcome.distanceM)),
                      _KpiCol('Tiempo', formatDuration(activeOutcome.durationS)),
                      _KpiCol(
                        'Combustible',
                        '${activeOutcome.fuelLiters?.toStringAsFixed(1).replaceAll('.', ',') ?? '-'} L\n${formatCop(activeOutcome.fuelCostCent)}',
                      ),
                      _KpiCol(
                        'Peajes (${activeOutcome.chargedTolls.length})',
                        formatCop(activeOutcome.tollCostCent),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Interactive Offline Map with active & alternative routes
            SizedBox(
              height: 270,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: _RouteMapView(
                  backgroundRoads: nationalRoads,
                  comparison: cmp,
                  activeOutcome: activeOutcome,
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Route Path & Tolls Breakdown
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Recorrido paso a paso',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        color: PeraColors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      activeOutcome.nodeNames.join(' → '),
                      style: const TextStyle(
                        fontSize: 13,
                        color: PeraColors.teal,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Divider(height: 20),
                    for (final seg in activeOutcome.edges)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.linear_scale_rounded,
                              size: 18,
                              color: PeraColors.teal,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${seg.fromName} → ${seg.toName}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                  Text(
                                    '${seg.name} · ${formatKm(seg.distanceM)} · ${formatDuration(seg.durationS)}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: PeraColors.inkSoft,
                                    ),
                                  ),
                                  Text(
                                    'Fuente: ${seg.source}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xff6b7c76),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Tolls list
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Peajes en orden de paso (${activeOutcome.chargedTolls.length})',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        color: PeraColors.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (activeOutcome.chargedTolls.isEmpty)
                      const Text(
                        'Sin cobros de peaje registrados en los tramos seleccionados.',
                        style: TextStyle(color: PeraColors.inkSoft),
                      )
                    else
                      for (final entry in activeOutcome.chargedTolls.indexed)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            radius: 13,
                            backgroundColor: PeraColors.goldSoft,
                            child: Text(
                              '${entry.$1 + 1}',
                              style: const TextStyle(
                                color: PeraColors.gold,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          title: Text(entry.$2.name),
                          subtitle: Text(
                            '${entry.$2.department} · ${entry.$2.source}',
                            style: const TextStyle(fontSize: 11),
                          ),
                          trailing: Text(
                            formatCop(entry.$2.amountCopCent),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: PeraColors.ink,
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ),
          ],
        ],

        // Saved Offline History (R15)
        if (ws.savedHistory.length > 1) ...[
          const SizedBox(height: 16),
          const Text(
            'Consultas guardadas en memoria local',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: PeraColors.inkSoft,
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final item in ws.savedHistory)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: InputChip(
                      label: Text(
                        '${item.origin.name} → ${item.destination.name} (r${item.revisionNumber})',
                        style: const TextStyle(fontSize: 12),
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

  String _criterionChipText(RouteOutcome r) {
    final label = criterionLabel(r.criterion);
    if (!r.hasPath) return '$label · N/D';
    switch (r.criterion) {
      case 'distance':
        return '$label · ${formatKm(r.distanceM)}';
      case 'time':
        return '$label · ${formatDuration(r.durationS)}';
      case 'tolls':
        return '$label · ${formatCop(r.tollCostCent)}';
      case 'fuel':
        return '$label · ${formatCop(r.fuelCostCent)}';
      default:
        return '$label · ${formatCop(r.totalCostCent)}';
    }
  }
}

class _KpiCol extends StatelessWidget {
  final String label;
  final String value;
  const _KpiCol(this.label, this.value);
  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: Color(0xffb8d4cb), fontSize: 11),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class _CitySelectorTile extends StatelessWidget {
  final String label;
  final CityNode? node;
  final VoidCallback onTap;
  const _CitySelectorTile({
    required this.label,
    required this.node,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: PeraColors.sage,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PeraColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: PeraColors.inkSoft),
          ),
          const SizedBox(height: 2),
          Text(
            node?.name ?? 'Seleccionar',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: PeraColors.ink,
              fontSize: 14,
            ),
          ),
          if (node != null && !node!.roadConnected)
            const Text(
              'Sin vía terrestre',
              style: TextStyle(fontSize: 10, color: PeraColors.gold),
            ),
        ],
      ),
    ),
  );
}

class _CityPickerSheet extends StatefulWidget {
  final String title;
  final List<CityNode> capitals;
  final String? selectedId;
  const _CityPickerSheet({
    required this.title,
    required this.capitals,
    required this.selectedId,
  });

  @override
  State<_CityPickerSheet> createState() => _CityPickerSheetState();
}

class _CityPickerSheetState extends State<_CityPickerSheet> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final q = query.trim().toLowerCase();
    final filtered = widget.capitals
        .where(
          (c) =>
              q.isEmpty ||
              c.name.toLowerCase().contains(q) ||
              c.department.toLowerCase().contains(q),
        )
        .toList();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      maxChildSize: 0.92,
      builder: (_, ctrl) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: PeraColors.ink,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Buscar capital o departamento...',
              ),
              onChanged: (v) => setState(() => query = v),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.builder(
                controller: ctrl,
                itemCount: filtered.length,
                itemBuilder: (_, i) {
                  final c = filtered[i];
                  return ListTile(
                    selected: c.id == widget.selectedId,
                    title: Text(c.name),
                    subtitle: Text('${c.department} · DIVIPOLA ${c.divipolaCode}'),
                    trailing: c.roadConnected
                        ? const Icon(
                            Icons.directions_car_outlined,
                            size: 18,
                            color: PeraColors.teal,
                          )
                        : const Chip(
                            label: Text('Sin vía', style: TextStyle(fontSize: 10)),
                            visualDensity: VisualDensity.compact,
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

class _RouteMapView extends StatelessWidget {
  final Future<List<Polyline>> backgroundRoads;
  final RouteComparison comparison;
  final RouteOutcome activeOutcome;

  const _RouteMapView({
    required this.backgroundRoads,
    required this.comparison,
    required this.activeOutcome,
  });

  @override
  Widget build(BuildContext context) {
    final pts = activeOutcome.coordinates.isNotEmpty
        ? activeOutcome.coordinates
        : [
            LatLng(comparison.origin.lat, comparison.origin.lon),
            LatLng(comparison.destination.lat, comparison.destination.lon),
          ];
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth <= 60 || constraints.maxHeight <= 60) {
          return const SizedBox.shrink();
        }
        final fit = CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(pts),
          padding: const EdgeInsets.all(32),
        ).fit(
          MapCamera.initialCamera(
            const MapOptions(),
          ).withNonRotatedSize(constraints.biggest),
        );
        return FutureBuilder<List<Polyline>>(
          future: backgroundRoads,
          builder: (context, bg) => FlutterMap(
            key: ValueKey(
              '${comparison.origin.id}_${comparison.destination.id}_${activeOutcome.criterion}_${comparison.revisionNumber}',
            ),
            options: MapOptions(
              backgroundColor: PeraColors.mapBg,
              initialCenter: fit.center,
              initialZoom: fit.zoom.clamp(4.5, 13.0),
              interactionOptions: const InteractionOptions(
                flags:
                    InteractiveFlag.drag |
                    InteractiveFlag.pinchZoom |
                    InteractiveFlag.doubleTapZoom,
              ),
            ),
            children: [
              if (bg.hasData) PolylineLayer(polylines: bg.requireData),
              // Ghost alternative routes from other criteria
              PolylineLayer(
                polylines: [
                  for (final alt in comparison.results)
                    if (alt.hasPath &&
                        alt.criterion != activeOutcome.criterion &&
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
                      strokeWidth: 4.5,
                      borderColor: Colors.white,
                      borderStrokeWidth: 1.5,
                    ),
                ],
              ),
              MarkerLayer(
                markers: [
                  for (final entry in activeOutcome.chargedTolls.indexed)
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
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                  Marker(
                    point: pts.first,
                    width: 22,
                    height: 22,
                    child: const Icon(
                      Icons.trip_origin,
                      color: PeraColors.ink,
                      size: 20,
                    ),
                  ),
                  Marker(
                    point: pts.last,
                    width: 24,
                    height: 24,
                    child: const Icon(
                      Icons.flag,
                      color: PeraColors.ink,
                      size: 24,
                    ),
                  ),
                ],
              ),
              Align(
                alignment: Alignment.bottomRight,
                child: ColoredBox(
                  color: const Color(0xdfffffff),
                  child: Text(
                    activeOutcome.schematic
                        ? ' Vista esquemática · Red PERA '
                        : ' © OpenStreetMap · ANI · INVÍAS ',
                    style: const TextStyle(fontSize: 10),
                  ),
                ),
              ),
            ],
          ),
        );
      },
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
      padding: const EdgeInsets.all(16),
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
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Total viaje (12,5 km/L · \$ 4.000/L): ${formatCop(p.totalCent)}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Distancia: ${formatKm(p.distanceM)} · Duración: ${formatDuration(p.durationS)} (${p.modelKmh.toStringAsFixed(1)} km/h)',
                          style: const TextStyle(
                            color: Color(0xffccded4),
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          'Combustible: ${p.litres?.toStringAsFixed(2)} L (${formatCop(p.fuelCent)}) · Peajes: ${formatCop(p.tollTotalCent)}',
                          style: const TextStyle(
                            color: Color(0xffccded4),
                            fontSize: 13,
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
                      child: Text('${entry.$1 + 1}'),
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
