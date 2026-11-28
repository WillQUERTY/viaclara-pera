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
  bool fastSpeed = false;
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
    timer = Timer.periodic(
      Duration(milliseconds: fastSpeed ? 140 : 320),
      (_) {
        if (!mounted) return;
        if (currentStep >= totalSteps) {
          _stop();
        } else {
          setState(() => currentStep += 1);
        }
      },
    );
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
    final finalNodeSet = (outcome != null && currentStep >= trace.length)
        ? outcome.nodeIds.toSet()
        : <String>{};

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 28),
      children: [
        // 1. INTERACTIVE ZOOMABLE GRAPH CANVAS WITH CITY LABELS
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: PeraColors.graphBg,
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                child: Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Grafo dirigido · MinHeap Dijkstra',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            'Pellizca para hacer zoom sobre los corredores',
                            style: TextStyle(
                              color: Color(0xff94b4ae),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (outcome != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          criterionLabel(outcome.criterion),
                          style: const TextStyle(
                            color: Color(0xff5eead4),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                height: 330,
                child: Container(
                  color: PeraColors.graphBg,
                  child: ws.nodes.isEmpty
                      ? const Center(
                          child: Text(
                            'Sin nodos en el grafo activo',
                            style: TextStyle(color: Colors.white70),
                          ),
                        )
                      : InteractiveViewer(
                          minScale: 1.0,
                          maxScale: 6.0,
                          child: CustomPaint(
                            painter: _GraphCanvasPainter(
                              nodes: ws.nodes,
                              edges: ws.edges,
                              visitedNodes: visitedNodes,
                              relaxedEdges: relaxedEdges,
                              finalPathEdges: finalEdgeSet,
                              finalPathNodes: finalNodeSet,
                              finalPathOrdered: outcome?.nodeIds ?? const [],
                              currentNodeId: currentNode,
                              originId: cmp?.origin.id,
                              destId: cmp?.destination.id,
                            ),
                            size: Size.infinite,
                          ),
                        ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                child: const Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    _LegendDot(Color(0xff2dd4bf), 'Ruta óptima'),
                    _LegendDot(Color(0xfff59e0b), 'Arista relajada'),
                    _LegendDot(Color(0xff38bdf8), 'Nodo evaluado'),
                    _LegendDot(Color(0xffef4444), 'Tramo cerrado'),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 2. COMPACT DIJKSTRA PLAYBACK DOCK + CONSOLE EVENT LINE
        if (trace.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(
                        'Paso $currentStep de ${trace.length}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: PeraColors.ink,
                          fontSize: 15,
                        ),
                      ),
                      const Spacer(),
                      ChoiceChip(
                        label: Text(fastSpeed ? '2x' : '1x'),
                        selected: fastSpeed,
                        visualDensity: VisualDensity.compact,
                        onSelected: (v) {
                          setState(() => fastSpeed = v);
                          if (playing) {
                            _stop();
                            _togglePlay(trace.length);
                          }
                        },
                      ),
                    ],
                  ),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 4,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 7,
                      ),
                    ),
                    child: Slider(
                      value: currentStep.toDouble(),
                      min: 0,
                      max: trace.length.toDouble(),
                      divisions: trace.length,
                      onChanged: (v) {
                        _stop();
                        setState(() => currentStep = v.round());
                      },
                    ),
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
                        icon: const Icon(Icons.replay_rounded),
                      ),
                      IconButton(
                        tooltip: 'Paso anterior',
                        onPressed: currentStep > 0
                            ? () {
                                _stop();
                                setState(() => currentStep -= 1);
                              }
                            : null,
                        icon: const Icon(Icons.skip_previous_rounded),
                      ),
                      const SizedBox(width: 4),
                      FilledButton.icon(
                        onPressed: () => _togglePlay(trace.length),
                        icon: Icon(
                          playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                        ),
                        label: Text(playing ? 'Pausar' : 'Reproducir'),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Paso siguiente',
                        onPressed: currentStep < trace.length
                            ? () {
                                _stop();
                                setState(() => currentStep += 1);
                              }
                            : null,
                        icon: const Icon(Icons.skip_next_rounded),
                      ),
                    ],
                  ),
                  if (visibleSteps.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: PeraColors.sage,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: PeraColors.border),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: PeraColors.teal,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              visibleSteps.last.kind.toUpperCase(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '#${visibleSteps.last.step} · ${visibleSteps.last.nodeName}'
                              '${visibleSteps.last.edgeId.isNotEmpty ? " (${visibleSteps.last.edgeId})" : ""}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                                color: PeraColors.ink,
                              ),
                            ),
                          ),
                        ],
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

        // 3. LIVE ROAD CLOSURE SIMULATOR (T08)
        if (outcome != null && outcome.edges.isNotEmpty) ...[
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.construction_rounded,
                        size: 18,
                        color: PeraColors.gold,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Simulador de cierre vial (en vivo)',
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
                  const Text(
                    'Desactiva un tramo de esta ruta y C++ recalculará un desvío real al instante.',
                    style: TextStyle(fontSize: 12, color: PeraColors.inkSoft),
                  ),
                  const SizedBox(height: 8),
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
                        return Container(
                          margin: const EdgeInsets.only(top: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: PeraColors.paper,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: PeraColors.border),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${seg.fromName} → ${seg.toName}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                        color: PeraColors.ink,
                                      ),
                                    ),
                                    Text(
                                      '${seg.name} · ${formatKm(seg.distanceM)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: PeraColors.inkSoft,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: PeraColors.danger,
                                  side: const BorderSide(
                                    color: PeraColors.danger,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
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
                                  edgeObj.active ? 'Cerrar' : 'Reabrir',
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        ],

        if (ws.edges.any((e) => !e.active)) ...[
          const SizedBox(height: 10),
          Card(
            color: PeraColors.dangerSoft,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Tramos cerrados actualmente',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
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
                      trailing: FilledButton(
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
        width: 9,
        height: 9,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 5),
      Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: PeraColors.inkSoft,
        ),
      ),
    ],
  );
}

class _GraphCanvasPainter extends CustomPainter {
  final List<CityNode> nodes;
  final List<RoadEdge> edges;
  final Set<String> visitedNodes;
  final Set<String> relaxedEdges;
  final Set<String> finalPathEdges;
  final Set<String> finalPathNodes;
  final List<String> finalPathOrdered;
  final String? currentNodeId;
  final String? originId;
  final String? destId;

  static const _majorLabels = {
    'bogota',
    'medellin',
    'cali',
    'barranquilla',
    'cartagena',
    'valledupar',
    'bucaramanga',
    'pasto',
    'villavicencio',
    'san_andres',
    'leticia',
  };

  _GraphCanvasPainter({
    required this.nodes,
    required this.edges,
    required this.visitedNodes,
    required this.relaxedEdges,
    required this.finalPathEdges,
    required this.finalPathNodes,
    required this.finalPathOrdered,
    required this.currentNodeId,
    required this.originId,
    required this.destId,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (nodes.isEmpty) return;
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
    const padX = 34.0;
    const padY = 26.0;

    Offset project(CityNode n) {
      final nx = ((n.lon - minLon) / lonSpan).clamp(0.0, 1.0);
      final ny = 1.0 - ((n.lat - minLat) / latSpan).clamp(0.0, 1.0);
      return Offset(
        padX + nx * (size.width - 2 * padX),
        padY + ny * (size.height - 2 * padY),
      );
    }

    final posMap = {for (final n in nodes) n.id: project(n)};
    final denseGraph = nodes.length > 80;

    // Limit intermediate path labels on dense multi-hop municipal routes so text stays clean
    final labeledPathNodes = <String>{};
    if (finalPathOrdered.length <= 6) {
      labeledPathNodes.addAll(finalPathOrdered);
    } else {
      labeledPathNodes.add(finalPathOrdered.first);
      labeledPathNodes.add(finalPathOrdered.last);
      final stride = (finalPathOrdered.length / 4).ceil();
      for (int i = stride; i < finalPathOrdered.length - 1; i += stride) {
        labeledPathNodes.add(finalPathOrdered[i]);
      }
    }

    final baseEdgePaint = Paint()
      ..color = Colors.white.withValues(alpha: denseGraph ? 0.16 : 0.14)
      ..strokeWidth = denseGraph ? 0.85 : 1.1;
    final inactivePaint = Paint()
      ..color = const Color(0xffef4444)
      ..strokeWidth = 2.2;
    final relaxedPaint = Paint()
      ..color = const Color(0xfff59e0b).withValues(alpha: 0.85)
      ..strokeWidth = denseGraph ? 1.8 : 2.3;
    final pathPaint = Paint()
      ..color = const Color(0xff2dd4bf)
      ..strokeWidth = 3.6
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
      final isEndpoint = n.id == originId || n.id == destId;
      final isCurrent = n.id == currentNodeId;
      final onFinal = finalPathNodes.contains(n.id);

      if (isEndpoint || isCurrent) {
        canvas.drawCircle(
          p,
          12,
          Paint()
            ..color =
                (isCurrent ? const Color(0xfff59e0b) : const Color(0xff2dd4bf))
                    .withValues(alpha: 0.25),
        );
      }

      Color fill = n.isCapital
          ? Colors.white.withValues(alpha: 0.72)
          : Colors.white.withValues(alpha: denseGraph ? 0.34 : 0.25);
      double radius = n.isCapital ? 3.5 : (denseGraph ? 1.7 : 2.3);
      if (!n.active) {
        fill = const Color(0xffef4444);
      } else if (isEndpoint) {
        fill = const Color(0xff2dd4bf);
        radius = 6.2;
      } else if (isCurrent) {
        fill = const Color(0xfff59e0b);
        radius = 5.6;
      } else if (onFinal) {
        fill = const Color(0xff5eead4);
        radius = denseGraph ? 3.6 : 5.0;
      } else if (visitedNodes.contains(n.id)) {
        fill = const Color(0xff38bdf8);
        radius = denseGraph ? 2.8 : 4.6;
      }
      canvas.drawCircle(p, radius, Paint()..color = fill);
    }

    // Second pass: paint labels in priority order (endpoints -> major capitals -> sampled path stops)
    // with bounding-box collision avoidance so labels never overlap on dense municipal corridors.
    final placedRects = <Rect>[];
    final labelQueue = <CityNode>[];
    for (final n in nodes) {
      if (n.id == originId || n.id == destId) labelQueue.add(n);
    }
    for (final n in nodes) {
      if (_majorLabels.contains(n.id) && n.id != originId && n.id != destId) {
        labelQueue.add(n);
      }
    }
    for (final n in nodes) {
      if (labeledPathNodes.contains(n.id) &&
          n.id != originId &&
          n.id != destId &&
          !_majorLabels.contains(n.id)) {
        labelQueue.add(n);
      }
    }

    for (final n in labelQueue) {
      final p = posMap[n.id]!;
      final isEndpoint = n.id == originId || n.id == destId;
      final onFinal = finalPathNodes.contains(n.id);
      final shortName = n.name.split(',').first.split('(').first.trim();
      final tp = TextPainter(
        text: TextSpan(
          text: shortName,
          style: TextStyle(
            color: isEndpoint
                ? Colors.white
                : (onFinal
                      ? const Color(0xff99f6e4)
                      : Colors.white.withValues(alpha: 0.68)),
            fontSize: isEndpoint ? 10.5 : 8.8,
            fontWeight: isEndpoint || onFinal
                ? FontWeight.w800
                : FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final candidates = <Offset>[];
      if (n.id == 'san_andres') {
        candidates.add(Offset(p.dx - 6, p.dy + 8));
      } else if (n.id == 'barranquilla') {
        candidates.add(Offset(p.dx - tp.width * 0.55, p.dy - tp.height - 10));
      } else if (n.id == 'cartagena' || n.id == 'cali' || n.id == 'medellin') {
        candidates.add(Offset(p.dx - tp.width - 8, p.dy - tp.height / 2));
      }
      // Try right, left, above, below offsets to find a collision-free slot
      candidates.addAll([
        Offset(p.dx + 8, p.dy - tp.height / 2),
        Offset(p.dx - tp.width - 8, p.dy - tp.height / 2),
        Offset(p.dx - tp.width / 2, p.dy - tp.height - 8),
        Offset(p.dx - tp.width / 2, p.dy + 8),
      ]);

      Offset? chosen;
      Rect? chosenRect;
      for (final raw in candidates) {
        final dx = raw.dx.clamp(4.0, size.width - tp.width - 4);
        final dy = raw.dy.clamp(4.0, size.height - tp.height - 4);
        final rect = Rect.fromLTWH(dx, dy, tp.width, tp.height).inflate(2.0);
        final overlaps = placedRects.any((r) => r.overlaps(rect));
        if (!overlaps) {
          chosen = Offset(dx, dy);
          chosenRect = rect;
          break;
        }
      }
      if (chosen == null && isEndpoint) {
        final dx = (p.dx + 8).clamp(4.0, size.width - tp.width - 4);
        final dy = (p.dy - tp.height / 2).clamp(4.0, size.height - tp.height - 4);
        chosen = Offset(dx, dy);
        chosenRect = Rect.fromLTWH(dx, dy, tp.width, tp.height).inflate(2.0);
      }
      if (chosen != null && chosenRect != null) {
        placedRects.add(chosenRect);
        tp.paint(canvas, chosen);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GraphCanvasPainter old) => true;
}
