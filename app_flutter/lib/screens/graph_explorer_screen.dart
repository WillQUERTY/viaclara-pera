import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/pera_models.dart';
import '../state/pera_state.dart';
import '../theme.dart';

class GraphExplorerScreen extends ConsumerStatefulWidget {
  const GraphExplorerScreen({super.key});

  @override
  ConsumerState<GraphExplorerScreen> createState() =>
      _GraphExplorerScreenState();
}

class _GraphExplorerScreenState extends ConsumerState<GraphExplorerScreen> {
  int currentStep = 0;
  Timer? timer;
  bool playing = false;
  String? lastTraceSignature;

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  void _stop() {
    timer?.cancel();
    timer = null;
    if (mounted) setState(() => playing = false);
  }

  void _togglePlay(int totalSteps) {
    if (totalSteps == 0) return;
    if (playing) {
      _stop();
      return;
    }
    if (currentStep >= totalSteps) {
      setState(() => currentStep = 0);
    }
    setState(() => playing = true);
    timer = Timer.periodic(const Duration(milliseconds: 280), (_) {
      if (!mounted) return;
      if (currentStep >= totalSteps) {
        _stop();
      } else {
        setState(() => currentStep += 1);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ws = ref.watch(peraControllerProvider);
    final cmp = ws.activeComparison;
    final outcome = cmp?.byCriterion(ws.selectedCriterion);
    final trace = outcome?.trace ?? const <TraceStep>[];

    final sig =
        '${cmp?.origin.id}_${cmp?.destination.id}_${outcome?.criterion}_${cmp?.revisionNumber}_${trace.length}';
    if (sig != lastTraceSignature) {
      lastTraceSignature = sig;
      timer?.cancel();
      playing = false;
      currentStep = trace.length;
    }

    final visibleSteps = trace.take(currentStep).toList();
    final visitedNodes = <String>{};
    final relaxedEdges = <String>{};
    String? currentNode;
    for (final ev in visibleSteps) {
      if (ev.kind == 'pop' || ev.kind == 'goal') {
        visitedNodes.add(ev.nodeId);
        currentNode = ev.nodeId;
      }
      if (ev.edgeId.isNotEmpty) {
        relaxedEdges.add(ev.edgeId);
      }
    }

    final finalEdgeSet = (outcome != null && currentStep >= trace.length)
        ? outcome.edgeIds.toSet()
        : <String>{};

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        const Text(
          'Grafo y traza Dijkstra (C++)',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: PeraColors.ink,
          ),
        ),
        Text(
          'Visualización real de la lista de adyacencia y el orden de exploración del MinHeap C++',
          style: const TextStyle(fontSize: 12, color: PeraColors.inkSoft),
        ),
        const SizedBox(height: 12),

        // Graph Canvas Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 320,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      color: const Color(0xff102624),
                      child: ws.nodes.isEmpty
                          ? const Center(
                              child: Text(
                                'Sin nodos en el grafo activo',
                                style: TextStyle(color: Colors.white70),
                              ),
                            )
                          : CustomPaint(
                              painter: _GraphCanvasPainter(
                                nodes: ws.nodes,
                                edges: ws.edges,
                                visitedNodes: visitedNodes,
                                relaxedEdges: relaxedEdges,
                                finalPathEdges: finalEdgeSet,
                                currentNodeId: currentNode,
                                originId: cmp?.origin.id,
                                destId: cmp?.destination.id,
                              ),
                              size: Size.infinite,
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                const Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    _LegendDot(Color(0xff2dd4bf), 'Ruta óptima'),
                    _LegendDot(Color(0xfff59e0b), 'Arista relajada'),
                    _LegendDot(Color(0xff38bdf8), 'Nodo evaluado'),
                    _LegendDot(Color(0xffef4444), 'Tramo desactivado'),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Trace Player Controls
        if (trace.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Paso $currentStep de ${trace.length} (${criterionLabel(outcome!.criterion)})',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: PeraColors.ink,
                          ),
                        ),
                      ),
                      if (outcome.traceTruncated)
                        const Chip(
                          label: Text('Recortada', style: TextStyle(fontSize: 10)),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                  Slider(
                    value: currentStep.toDouble(),
                    min: 0,
                    max: trace.length.toDouble(),
                    divisions: trace.length,
                    onChanged: (v) {
                      _stop();
                      setState(() => currentStep = v.round());
                    },
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        tooltip: 'Reiniciar',
                        onPressed: () {
                          _stop();
                          setState(() => currentStep = 0);
                        },
                        icon: const Icon(Icons.replay),
                      ),
                      IconButton(
                        tooltip: 'Paso anterior',
                        onPressed: currentStep > 0
                            ? () {
                                _stop();
                                setState(() => currentStep -= 1);
                              }
                            : null,
                        icon: const Icon(Icons.skip_previous),
                      ),
                      FilledButton.icon(
                        onPressed: () => _togglePlay(trace.length),
                        icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                        label: Text(playing ? 'Pausar' : 'Reproducir'),
                      ),
                      IconButton(
                        tooltip: 'Paso siguiente',
                        onPressed: currentStep < trace.length
                            ? () {
                                _stop();
                                setState(() => currentStep += 1);
                              }
                            : null,
                        icon: const Icon(Icons.skip_next),
                      ),
                    ],
                  ),
                  if (visibleSteps.isNotEmpty) ...[
                    const Divider(),
                    Text(
                      'Evento actual: #${visibleSteps.last.step} · ${visibleSteps.last.kind.toUpperCase()} · '
                      '${visibleSteps.last.nodeName}'
                      '${visibleSteps.last.edgeId.isNotEmpty ? " vía ${visibleSteps.last.edgeId}" : ""}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: PeraColors.teal,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          )
        else
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'Calcula una ruta en la pestaña Rutas para reproducir aquí la exploración paso a paso de Dijkstra.',
              ),
            ),
          ),

        // Live Road Closure Simulator (T08 demonstration!)
        if (outcome != null && outcome.edges.isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Simulador de cierre vial (escenario)',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: PeraColors.ink,
                    ),
                  ),
                  const Text(
                    'Desactiva un tramo de la ruta actual y observa cómo C++ recalcula una alternativa real en la siguiente revisión.',
                    style: TextStyle(fontSize: 12, color: PeraColors.inkSoft),
                  ),
                  const SizedBox(height: 10),
                  for (final seg in outcome.edges)
                    Builder(
                      builder: (context) {
                        final edgeObj = ws.edges.firstWhere(
                          (e) => e.id == seg.id,
                          orElse: () => RoadEdge(
                            id: seg.id,
                            from: seg.from,
                            to: seg.to,
                            name: seg.name,
                            corridorCode: seg.corridorCode,
                            source: seg.source,
                            distanceM: seg.distanceM,
                            durationS: seg.durationS,
                            tollCoverage: seg.tollCoverage,
                            unsupportedCostRule: false,
                            active: true,
                            tolls: const [],
                          ),
                        );
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text('${seg.fromName} → ${seg.toName}'),
                          subtitle: Text(
                            '${seg.name} · ${formatKm(seg.distanceM)}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: OutlinedButton(
                            onPressed: () async {
                              final err = await ref
                                  .read(peraControllerProvider.notifier)
                                  .toggleEdgeActive(
                                    edgeObj,
                                    recalculate: true,
                                  );
                              if (err != null && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(err)),
                                );
                              }
                            },
                            child: Text(
                              edgeObj.active ? 'Cerrar tramo' : 'Reabrir',
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        ],

        // Disabled edges quick recovery
        if (ws.edges.any((e) => !e.active)) ...[
          const SizedBox(height: 12),
          Card(
            color: PeraColors.dangerSoft,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Tramos cerrados en escenario actual',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: PeraColors.danger,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final e in ws.edges.where((e) => !e.active))
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(e.name),
                      subtitle: Text('${e.from} → ${e.to}'),
                      trailing: TextButton(
                        onPressed: () => ref
                            .read(peraControllerProvider.notifier)
                            .toggleEdgeActive(e, recalculate: true),
                        child: const Text('Reactivar'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot(this.color, this.label);
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 5),
      Text(label, style: const TextStyle(fontSize: 11, color: PeraColors.inkSoft)),
    ],
  );
}

class _GraphCanvasPainter extends CustomPainter {
  final List<CityNode> nodes;
  final List<RoadEdge> edges;
  final Set<String> visitedNodes;
  final Set<String> relaxedEdges;
  final Set<String> finalPathEdges;
  final String? currentNodeId;
  final String? originId;
  final String? destId;

  _GraphCanvasPainter({
    required this.nodes,
    required this.edges,
    required this.visitedNodes,
    required this.relaxedEdges,
    required this.finalPathEdges,
    required this.currentNodeId,
    required this.originId,
    required this.destId,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (nodes.isEmpty) return;
    // Focus projection on mainland nodes (excluding distant islands from squishing the graph if mainland exists)
    final mainland = nodes.where((n) => n.lon > -79.5 && n.lat > -2.0).toList();
    final refNodes = mainland.length >= 2 ? mainland : nodes;
    double minLon = refNodes.first.lon, maxLon = refNodes.first.lon;
    double minLat = refNodes.first.lat, maxLat = refNodes.first.lat;
    for (final n in refNodes) {
      minLon = math.min(minLon, n.lon);
      maxLon = math.max(maxLon, n.lon);
      minLat = math.min(minLat, n.lat);
      maxLat = math.max(maxLat, n.lat);
    }
    final lonSpan = math.max(0.5, maxLon - minLon);
    final latSpan = math.max(0.5, maxLat - minLat);
    const pad = 26.0;

    Offset project(CityNode n) {
      final nx = ((n.lon - minLon) / lonSpan).clamp(0.0, 1.0);
      final ny = 1.0 - ((n.lat - minLat) / latSpan).clamp(0.0, 1.0);
      return Offset(
        pad + nx * (size.width - 2 * pad),
        pad + ny * (size.height - 2 * pad),
      );
    }

    final posMap = {for (final n in nodes) n.id: project(n)};

    final baseEdgePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.16)
      ..strokeWidth = 1.2;
    final inactivePaint = Paint()
      ..color = const Color(0xffef4444)
      ..strokeWidth = 2.0;
    final relaxedPaint = Paint()
      ..color = const Color(0xfff59e0b).withValues(alpha: 0.85)
      ..strokeWidth = 2.4;
    final pathPaint = Paint()
      ..color = const Color(0xff2dd4bf)
      ..strokeWidth = 3.8
      ..strokeCap = StrokeCap.round;

    for (final e in edges) {
      final a = posMap[e.from];
      final b = posMap[e.to];
      if (a == null || b == null) continue;
      if (!e.active) {
        canvas.drawLine(a, b, inactivePaint);
      } else if (finalPathEdges.contains(e.id)) {
        canvas.drawLine(a, b, pathPaint);
      } else if (relaxedEdges.contains(e.id)) {
        canvas.drawLine(a, b, relaxedPaint);
      } else {
        canvas.drawLine(a, b, baseEdgePaint);
      }
    }

    for (final n in nodes) {
      final p = posMap[n.id]!;
      Color fill = n.isCapital
          ? Colors.white.withValues(alpha: 0.55)
          : Colors.white.withValues(alpha: 0.25);
      double radius = n.isCapital ? 4.2 : 2.6;
      if (!n.active) {
        fill = const Color(0xffef4444);
      } else if (n.id == originId || n.id == destId) {
        fill = const Color(0xff2dd4bf);
        radius = 7.0;
      } else if (n.id == currentNodeId) {
        fill = const Color(0xfff59e0b);
        radius = 6.5;
      } else if (visitedNodes.contains(n.id)) {
        fill = const Color(0xff38bdf8);
        radius = 5.0;
      }
      canvas.drawCircle(p, radius, Paint()..color = fill);
    }
  }

  @override
  bool shouldRepaint(covariant _GraphCanvasPainter old) => true;
}
