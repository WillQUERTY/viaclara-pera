import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/pera_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/models.dart';
import '../../state/pera_controller.dart';
import 'widgets/dijkstra_playback_card.dart';
import 'widgets/graph_canvas_painter.dart';
import 'widgets/road_closure_simulator.dart';

class GraphExplorerScreen extends ConsumerStatefulWidget {
  const GraphExplorerScreen({super.key});

  @override
  ConsumerState<GraphExplorerScreen> createState() =>
      _GraphExplorerScreenState();
}

class _GraphExplorerScreenState extends ConsumerState<GraphExplorerScreen> {
  int _currentStep = 0;
  Timer? _timer;
  bool _playing = false;
  bool _fastSpeed = false;
  String? _lastTraceSignature;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
    if (mounted) setState(() => _playing = false);
  }

  void _togglePlay(int totalSteps) {
    if (totalSteps == 0) return;
    if (_playing) {
      _stop();
      return;
    }
    if (_currentStep >= totalSteps) {
      setState(() => _currentStep = 0);
    }
    setState(() => _playing = true);
    _timer = Timer.periodic(
      Duration(milliseconds: _fastSpeed ? 140 : 320),
      (_) {
        if (!mounted) return;
        if (_currentStep >= totalSteps) {
          _stop();
        } else {
          setState(() => _currentStep += 1);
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
    if (sig != _lastTraceSignature) {
      _lastTraceSignature = sig;
      _timer?.cancel();
      _playing = false;
      _currentStep = trace.length;
    }

    final visibleSteps = trace.take(_currentStep).toList();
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

    final finalEdgeSet = (outcome != null && _currentStep >= trace.length)
        ? outcome.edgeIds.toSet()
        : <String>{};
    final finalNodeSet = (outcome != null && _currentStep >= trace.length)
        ? outcome.nodeIds.toSet()
        : <String>{};
    final closedEdges = ws.edges.where((e) => !e.active).toList();
    final nodeNames = {for (final n in ws.nodes) n.id: n.name};

    final playbackCard = DijkstraPlaybackCard(
      currentStep: _currentStep,
      totalSteps: trace.length,
      playing: _playing,
      fastSpeed: _fastSpeed,
      latestStep: visibleSteps.isEmpty ? null : visibleSteps.last,
      onSpeedChanged: (v) {
        setState(() => _fastSpeed = v);
        if (_playing) {
          _stop();
          _togglePlay(trace.length);
        }
      },
      onSeek: (step) {
        _stop();
        setState(() => _currentStep = step);
      },
      onReset: () {
        _stop();
        setState(() => _currentStep = 0);
      },
      onPrev: _currentStep > 0
          ? () {
              _stop();
              setState(() => _currentStep -= 1);
            }
          : null,
      onTogglePlay: () => _togglePlay(trace.length),
      onNext: _currentStep < trace.length
          ? () {
              _stop();
              setState(() => _currentStep += 1);
            }
          : null,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 28),
      children: [
        if (closedEdges.isNotEmpty) ...[
          ClosedEdgesCard(closedEdges: closedEdges, nodeNames: nodeNames),
          const SizedBox(height: 10),
        ],
        if (outcome != null && outcome.edges.isNotEmpty) ...[
          RoadClosureSimulatorCard(
            outcome: outcome,
            allEdges: ws.edges,
            technicalMode: ws.technicalMode,
            onViewOnMap: () => ref.read(tabIndexProvider.notifier).setTab(0),
          ),
          const SizedBox(height: 10),
        ] else ...[
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'Calcula un viaje en la pestaña Viaje para simular cierres viales y ver rutas alternas al instante.',
                style: TextStyle(fontSize: 13, color: PeraColors.inkSoft),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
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
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ws.technicalMode
                                ? 'Grafo dirigido · MinHeap Dijkstra'
                                : 'Red vial de Colombia',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          const Text(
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
                height: 310,
                child: Container(
                  color: PeraColors.graphBg,
                  child: ws.nodes.isEmpty
                      ? const Center(
                          child: Text(
                            'Sin destinos activos en la red vial',
                            style: TextStyle(color: Colors.white70),
                          ),
                        )
                      : InteractiveViewer(
                          minScale: 1.0,
                          maxScale: 6.0,
                          child: CustomPaint(
                            painter: GraphCanvasPainter(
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
                child: Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: ws.technicalMode
                      ? const [
                          _LegendDot(Color(0xff2dd4bf), 'Ruta óptima'),
                          _LegendDot(Color(0xfff59e0b), 'Arista relajada'),
                          _LegendDot(Color(0xff38bdf8), 'Nodo evaluado'),
                          _LegendDot(Color(0xffef4444), 'Tramo cerrado'),
                        ]
                      : const [
                          _LegendDot(Color(0xff2dd4bf), 'Ruta elegida'),
                          _LegendDot(Color(0xfff59e0b), 'Alternativas'),
                          _LegendDot(Color(0xff38bdf8), 'Destinos evaluados'),
                          _LegendDot(Color(0xffef4444), 'Vía cerrada'),
                        ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (trace.isNotEmpty)
          ws.technicalMode
              ? playbackCard
              : Card(
                  clipBehavior: Clip.antiAlias,
                  child: ExpansionTile(
                    leading: const Icon(
                      Icons.science_outlined,
                      color: PeraColors.teal,
                    ),
                    title: const Text(
                      'Exploración paso a paso (Dijkstra)',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: PeraColors.ink,
                      ),
                    ),
                    subtitle: Text(
                      'Modo técnico · ${trace.length} pasos del algoritmo MinHeap',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: PeraColors.inkMuted,
                      ),
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
                        child: playbackCard,
                      ),
                    ],
                  ),
                ),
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
