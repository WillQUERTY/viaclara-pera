import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/pera_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/models.dart';
import '../../state/pera_controller.dart';
import 'widgets/edge_editor_dialog.dart';
import 'widgets/import_json_dialog.dart';
import 'widgets/node_editor_dialog.dart';
import 'widgets/session_overview_section.dart';
import 'widgets/toll_editor_dialog.dart';

class ManagementScreen extends ConsumerStatefulWidget {
  const ManagementScreen({super.key});

  @override
  ConsumerState<ManagementScreen> createState() => _ManagementScreenState();
}

class _ManagementScreenState extends ConsumerState<ManagementScreen> {
  int _subTab = 0; // 0=Sesión, 1=Ciudades, 2=Tramos, 3=Peajes
  String _search = '';

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _confirmSessionMode(String mode, String label) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
        content: Text(
          mode == 'empty'
              ? 'Esto reiniciará el espacio de datos compartido sin datos precargados (nueva revisión).'
              : (mode == 'national_municipal'
                    ? 'Esto cargará la red completa de Colombia (32 capitales + 299 municipios y 135 estaciones reales de peaje) como nueva revisión.'
                    : 'Esto cargará la red base de 32 capitales de Colombia (Parcial 3) como nueva revisión.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final err = await ref
        .read(peraControllerProvider.notifier)
        .initializeSession(mode);
    _snack(err ?? 'Sesión actualizada ($label).');
  }

  Future<void> _exportJson() async {
    try {
      final data = await ref.read(apiProvider).exportDataset();
      final pretty = const JsonEncoder.withIndent('  ').convert(data);
      await Clipboard.setData(ClipboardData(text: pretty));
      _snack(
        'JSON canónico copiado al portapapeles (${(pretty.length / 1024).toStringAsFixed(1)} KB).',
      );
    } catch (e) {
      _snack('Error al exportar: $e');
    }
  }

  Future<void> _openDialog(Widget dialog) async {
    final msg = await showDialog<String>(
      context: context,
      builder: (_) => dialog,
    );
    if (msg != null) _snack(msg);
  }

  @override
  Widget build(BuildContext context) {
    final ws = ref.watch(peraControllerProvider);
    final url = ref.watch(apiUrlProvider);
    final q = foldAccents(_search.trim());

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 28),
      children: [
        const Text(
          'Gestión y persistencia',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: PeraColors.ink,
          ),
        ),
        const SizedBox(height: 10),
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 0, label: Text('Sesión')),
            ButtonSegment(value: 1, label: Text('Ciudades')),
            ButtonSegment(value: 2, label: Text('Tramos')),
            ButtonSegment(value: 3, label: Text('Peajes')),
          ],
          selected: {_subTab},
          onSelectionChanged: (s) => setState(() {
            _subTab = s.first;
            _search = '';
          }),
        ),
        const SizedBox(height: 12),
        if (_subTab == 0)
          SessionOverviewSection(
            health: ws.health,
            serverUrl: url,
            onConfirmSessionMode: _confirmSessionMode,
            onExportJson: _exportJson,
            onImportJson: () => _openDialog(const ImportJsonDialog()),
          )
        else ...[
          Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Buscar registro...',
                  ),
                  onChanged: (v) => setState(() => _search = v),
                ),
              ),
              if (_subTab == 1 || _subTab == 2) ...[
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () => _openDialog(
                    _subTab == 1
                        ? const NodeEditorDialog()
                        : EdgeEditorDialog(nodes: ws.nodes),
                  ),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Nuevo'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          if (_subTab == 1)
            ..._buildNodesList(ws.nodes, q)
          else if (_subTab == 2)
            ..._buildEdgesList(ws.nodes, ws.edges, q)
          else
            ..._buildTollsList(ws.tolls, q),
        ],
      ],
    );
  }

  List<Widget> _buildNodesList(List<CityNode> nodes, String q) => [
    for (final n in nodes
        .where(
          (x) =>
              q.isEmpty ||
              foldAccents(x.name).contains(q) ||
              foldAccents(x.department).contains(q) ||
              x.divipolaCode.contains(q),
        )
        .take(80))
      Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          leading: CircleAvatar(
            radius: 18,
            backgroundColor: n.isCapital
                ? PeraColors.tealSoft
                : PeraColors.sage,
            child: Icon(
              n.isCapital ? Icons.location_city_rounded : Icons.place_outlined,
              size: 18,
              color: n.isCapital ? PeraColors.teal : PeraColors.inkSoft,
            ),
          ),
          title: Text(
            n.name,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          subtitle: Text(
            '${n.department} · ${n.isCapital ? "Capital" : "Municipio"} · ${n.divipolaCode}',
            style: const TextStyle(fontSize: 12),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Switch(
                value: n.active,
                onChanged: (_) async {
                  final err = await ref
                      .read(peraControllerProvider.notifier)
                      .toggleNodeActive(n);
                  if (err != null) _snack(err);
                },
              ),
              PopupMenuButton<String>(
                onSelected: (act) async {
                  if (act == 'edit') {
                    await _openDialog(NodeEditorDialog(existing: n));
                  } else if (act == 'delete') {
                    final err = await ref
                        .read(peraControllerProvider.notifier)
                        .mutate(
                          (rev) => ref
                              .read(apiProvider)
                              .deleteNode(n.id, expectedRevision: rev),
                        );
                    _snack(err ?? 'Nodo ${n.name} eliminado.');
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Editar')),
                  PopupMenuItem(value: 'delete', child: Text('Eliminar')),
                ],
              ),
            ],
          ),
        ),
      ),
  ];

  List<Widget> _buildEdgesList(
    List<CityNode> nodes,
    List<RoadEdge> edges,
    String q,
  ) => [
    for (final e in edges
        .where(
          (x) =>
              q.isEmpty ||
              foldAccents(x.name).contains(q) ||
              foldAccents(x.from).contains(q) ||
              foldAccents(x.to).contains(q),
        )
        .take(80))
      Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          leading: CircleAvatar(
            radius: 18,
            backgroundColor: e.active
                ? PeraColors.tealSoft
                : PeraColors.dangerSoft,
            child: Icon(
              e.active ? Icons.alt_route_rounded : Icons.block_rounded,
              size: 18,
              color: e.active ? PeraColors.teal : PeraColors.danger,
            ),
          ),
          title: Text(
            '${e.from} → ${e.to}',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
          subtitle: Text(
            '${formatKm(e.distanceM)} · ${formatDuration(e.durationS)} · ${e.tolls.length} peajes',
            style: const TextStyle(fontSize: 12),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Switch(
                value: e.active,
                onChanged: (_) async {
                  final err = await ref
                      .read(peraControllerProvider.notifier)
                      .toggleEdgeActive(e);
                  if (err != null) _snack(err);
                },
              ),
              PopupMenuButton<String>(
                onSelected: (act) async {
                  if (act == 'edit') {
                    await _openDialog(EdgeEditorDialog(nodes: nodes, existing: e));
                  } else if (act == 'delete') {
                    final err = await ref
                        .read(peraControllerProvider.notifier)
                        .mutate(
                          (rev) => ref
                              .read(apiProvider)
                              .deleteEdge(e.id, expectedRevision: rev),
                        );
                    _snack(err ?? 'Tramo eliminado.');
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Editar')),
                  PopupMenuItem(value: 'delete', child: Text('Eliminar')),
                ],
              ),
            ],
          ),
        ),
      ),
  ];

  List<Widget> _buildTollsList(List<TollItem> tolls, String q) => [
    for (final t in tolls
        .where(
          (x) =>
              q.isEmpty ||
              foldAccents(x.name).contains(q) ||
              foldAccents(x.department).contains(q),
        )
        .take(80))
      Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          leading: const CircleAvatar(
            radius: 18,
            backgroundColor: PeraColors.goldSoft,
            child: Icon(Icons.toll_rounded, size: 18, color: PeraColors.gold),
          ),
          title: Text(
            t.name,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          subtitle: Text(
            '${t.department} · ${formatCop(t.tariffsCopCent['I'])} (Cat I)',
            style: const TextStyle(fontSize: 12),
          ),
          trailing: PopupMenuButton<String>(
            onSelected: (act) async {
              if (act == 'edit') {
                await _openDialog(TollEditorDialog(toll: t));
              } else if (act == 'delete') {
                final err = await ref
                    .read(peraControllerProvider.notifier)
                    .mutate(
                      (rev) => ref
                          .read(apiProvider)
                          .deleteToll(t.passageId, expectedRevision: rev),
                    );
                _snack(err ?? 'Paso de peaje eliminado.');
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Editar tarifa')),
              PopupMenuItem(value: 'delete', child: Text('Eliminar')),
            ],
          ),
        ),
      ),
  ];
}
