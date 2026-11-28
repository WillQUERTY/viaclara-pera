import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/pera_models.dart';
import '../state/pera_state.dart';
import '../theme.dart';

class ManagementScreen extends ConsumerStatefulWidget {
  const ManagementScreen({super.key});

  @override
  ConsumerState<ManagementScreen> createState() => _ManagementScreenState();
}

class _ManagementScreenState extends ConsumerState<ManagementScreen> {
  int subTab = 0; // 0=Sesión, 1=Ciudades, 2=Tramos, 3=Peajes
  String search = '';

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _confirmSessionMode(String mode, String label) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(label),
        content: Text(
          mode == 'empty'
              ? 'Esto reiniciará el espacio de datos compartido sin datos precargados (nueva revisión).'
              : 'Esto cargará la red nacional de 32 capitales de Colombia como nueva revisión.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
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

  Future<void> _importJsonDialog() async {
    final ctrl = TextEditingController();
    ImportPreviewResult? preview;
    String? errorMsg;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Importar JSON canónico'),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Pega un archivo JSON PERA (schema_version 1.0). Primero se validará en vista previa sin alterar la red activa.',
                    style: TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: ctrl,
                    maxLines: 6,
                    decoration: const InputDecoration(
                      hintText: '{"schema_version":"1.0", ...}',
                    ),
                  ),
                  if (errorMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorMsg!,
                      style: const TextStyle(color: PeraColors.danger, fontSize: 12),
                    ),
                  ],
                  if (preview != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: preview!.valid
                            ? PeraColors.tealSoft
                            : PeraColors.dangerSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            preview!.valid
                                ? 'Vista previa válida · Listo para publicar'
                                : 'Candidato rechazado',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            'Nodos: ${preview!.nodesCount} · Tramos: ${preview!.edgesCount} · Peajes: ${preview!.tollsCount}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          for (final e in preview!.errors)
                            Text('• $e', style: const TextStyle(fontSize: 11)),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cerrar'),
            ),
            if (preview == null || !preview!.valid)
              FilledButton(
                onPressed: () async {
                  try {
                    final parsed = jsonDecode(ctrl.text) as Map<String, dynamic>;
                    final p = await ref.read(apiProvider).previewImport(parsed);
                    setDlg(() {
                      preview = p;
                      errorMsg = null;
                    });
                  } catch (e) {
                    setDlg(() => errorMsg = 'JSON inválido: $e');
                  }
                },
                child: const Text('Validar vista previa'),
              )
            else
              FilledButton(
                onPressed: () async {
                  try {
                    await ref
                        .read(apiProvider)
                        .commitImport(
                          preview!.candidateId,
                          expectedRevision: preview!.baseRevision,
                          idempotencyKey: 'mob-${preview!.candidateId}',
                        );
                    if (ctx.mounted) Navigator.pop(ctx);
                    await ref.read(peraControllerProvider.notifier).refreshAll();
                    _snack('Dataset importado y publicado.');
                  } catch (e) {
                    setDlg(() => errorMsg = e.toString());
                  }
                },
                child: const Text('Confirmar publicación'),
              ),
          ],
        ),
      ),
    );
    ctrl.dispose();
  }

  Future<void> _showNodeDialog({CityNode? existing}) async {
    final idCtrl = TextEditingController(text: existing?.id ?? '');
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final deptCtrl = TextEditingController(text: existing?.department ?? '');
    final lonCtrl = TextEditingController(
      text: existing != null ? existing.lon.toString() : '-74.08',
    );
    final latCtrl = TextEditingController(
      text: existing != null ? existing.lat.toString() : '4.61',
    );
    bool isCap = existing?.isCapital ?? true;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(existing == null ? 'Nueva ciudad / nodo' : 'Editar ${existing.name}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (existing == null)
                  TextField(
                    controller: idCtrl,
                    decoration: const InputDecoration(labelText: 'ID único (ej. aguachica_sur)'),
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nombre'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: deptCtrl,
                  decoration: const InputDecoration(labelText: 'Departamento'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: lonCtrl,
                        decoration: const InputDecoration(labelText: 'Longitud'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: latCtrl,
                        decoration: const InputDecoration(labelText: 'Latitud'),
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Es capital departamental'),
                  value: isCap,
                  onChanged: (v) => setDlg(() => isCap = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () async {
                final lon = double.tryParse(lonCtrl.text.replaceAll(',', '.'));
                final lat = double.tryParse(latCtrl.text.replaceAll(',', '.'));
                if (lon == null || lat == null || nameCtrl.text.trim().isEmpty) {
                  _snack('Revisa nombre y coordenadas válidas.');
                  return;
                }
                final err = await ref.read(peraControllerProvider.notifier).mutate(
                  (rev) async {
                    if (existing == null) {
                      await ref.read(apiProvider).createNode({
                        'id': idCtrl.text.trim(),
                        'name': nameCtrl.text.trim(),
                        'department': deptCtrl.text.trim(),
                        'divipola_code': '',
                        'kind': isCap ? 'city' : 'junction',
                        'lon': lon,
                        'lat': lat,
                        'is_capital': isCap,
                        'active': true,
                        'expected_revision': rev,
                      });
                    } else {
                      await ref.read(apiProvider).updateNode(existing.id, {
                        'name': nameCtrl.text.trim(),
                        'department': deptCtrl.text.trim(),
                        'lon': lon,
                        'lat': lat,
                        'is_capital': isCap,
                        'expected_revision': rev,
                      });
                    }
                  },
                );
                if (ctx.mounted) Navigator.pop(ctx);
                _snack(err ?? 'Ciudad guardada en nueva revisión.');
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showEdgeDialog(List<CityNode> nodes, {RoadEdge? existing}) async {
    final idCtrl = TextEditingController(text: existing?.id ?? '');
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final distCtrl = TextEditingController(
      text: existing != null ? '${existing.distanceM}' : '100000',
    );
    final durCtrl = TextEditingController(
      text: existing?.durationS != null ? '${existing!.durationS}' : '5400',
    );
    String fromId = existing?.from ?? (nodes.isNotEmpty ? nodes.first.id : '');
    String toId = existing?.to ?? (nodes.length > 1 ? nodes[1].id : fromId);

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(existing == null ? 'Nuevo tramo dirigido' : 'Editar ${existing.id}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (existing == null) ...[
                  TextField(
                    controller: idCtrl,
                    decoration: const InputDecoration(labelText: 'ID tramo (ej. val_smr_1)'),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: fromId,
                    decoration: const InputDecoration(labelText: 'Desde'),
                    items: [
                      for (final n in nodes)
                        DropdownMenuItem(value: n.id, child: Text(n.name)),
                    ],
                    onChanged: (v) => setDlg(() => fromId = v ?? fromId),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: toId,
                    decoration: const InputDecoration(labelText: 'Hasta'),
                    items: [
                      for (final n in nodes)
                        DropdownMenuItem(value: n.id, child: Text(n.name)),
                    ],
                    onChanged: (v) => setDlg(() => toId = v ?? toId),
                  ),
                  const SizedBox(height: 8),
                ],
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nombre del corredor'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: distCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Distancia (metros)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: durCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Duración (segundos)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () async {
                final dm = int.tryParse(distCtrl.text.trim());
                final ds = int.tryParse(durCtrl.text.trim());
                if (dm == null || dm <= 0) {
                  _snack('Distancia en metros debe ser positiva.');
                  return;
                }
                final err = await ref.read(peraControllerProvider.notifier).mutate(
                  (rev) async {
                    if (existing == null) {
                      await ref.read(apiProvider).createEdge({
                        'id': idCtrl.text.trim(),
                        'from': fromId,
                        'to': toId,
                        'name': nameCtrl.text.trim(),
                        'corridor_code': 'MANUAL',
                        'source': 'edicion_manual',
                        'distance_m': dm,
                        'duration_s': ds,
                        'toll_coverage': 'verified',
                        'active': true,
                        'expected_revision': rev,
                      });
                    } else {
                      await ref.read(apiProvider).updateEdge(existing.id, {
                        'name': nameCtrl.text.trim(),
                        'distance_m': dm,
                        'duration_s': ds,
                        'expected_revision': rev,
                      });
                    }
                  },
                );
                if (ctx.mounted) Navigator.pop(ctx);
                _snack(err ?? 'Tramo guardado en nueva revisión.');
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showEditTollDialog(TollItem toll) async {
    final nameCtrl = TextEditingController(text: toll.name);
    final cat1Ctrl = TextEditingController(
      text: ((toll.tariffsCopCent['I'] ?? 0) / 100.0).toStringAsFixed(0),
    );
    bool active = toll.active;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Editar peaje · ${toll.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Nombre'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: cat1Ctrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Tarifa Cat. I (COP)'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Peaje activo'),
                value: active,
                onChanged: (v) => setDlg(() => active = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () async {
                final cop = parseScaledDecimal(cat1Ctrl.text, 2, 0, 100000000);
                if (cop == null) {
                  _snack('Tarifa inválida.');
                  return;
                }
                final updatedTariffs = Map<String, int>.from(toll.tariffsCopCent);
                updatedTariffs['I'] = cop;
                final err = await ref.read(peraControllerProvider.notifier).mutate(
                  (rev) => ref.read(apiProvider).upsertToll(toll.edgeId, {
                    'passage_id': toll.passageId,
                    'station_id': toll.stationId,
                    'name': nameCtrl.text.trim(),
                    'department': toll.department,
                    'source': '${toll.source} (editado)',
                    'lon': toll.lon,
                    'lat': toll.lat,
                    'active': active,
                    'tariffs_cop_cent': updatedTariffs,
                    'expected_revision': rev,
                  }),
                );
                if (ctx.mounted) Navigator.pop(ctx);
                _snack(err ?? 'Peaje actualizado.');
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ws = ref.watch(peraControllerProvider);
    final url = ref.watch(apiUrlProvider);
    final q = search.trim().toLowerCase();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        const Text(
          'Gestión y persistencia',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: PeraColors.ink,
          ),
        ),
        const SizedBox(height: 10),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 0, label: Text('Sesión')),
            ButtonSegment(value: 1, label: Text('Ciudades')),
            ButtonSegment(value: 2, label: Text('Tramos')),
            ButtonSegment(value: 3, label: Text('Peajes')),
          ],
          selected: {subTab},
          onSelectionChanged: (s) => setState(() {
            subTab = s.first;
            search = '';
          }),
        ),
        const SizedBox(height: 12),

        if (subTab == 0) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Estado del motor y base SQLite',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: PeraColors.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (ws.health != null) ...[
                    Text('Modo sesión: ${ws.health!.sessionMode}'),
                    Text('Dataset: ${ws.health!.datasetId}'),
                    Text(
                      'Revisión: #${ws.health!.revisionNumber} (${ws.health!.revisionId})',
                    ),
                    Text(
                      'Sincronización RAM ↔ SQLite: ${ws.health!.synchronized ? "OK" : "Desincronizado"}',
                    ),
                    Text('Motor C++: ${ws.health!.engineVersion}'),
                  ] else
                    const Text('Sin conexión con el servidor.'),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: () => _confirmSessionMode(
                          'national_default',
                          'Cargar red Colombia (32 capitales)',
                        ),
                        icon: const Icon(Icons.public),
                        label: const Text('Cargar Colombia'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _confirmSessionMode(
                          'empty',
                          'Iniciar sesión vacía',
                        ),
                        icon: const Icon(Icons.delete_sweep_outlined),
                        label: const Text('Iniciar vacío'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _exportJson,
                        icon: const Icon(Icons.download_outlined),
                        label: const Text('Exportar JSON'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _importJsonDialog,
                        icon: const Icon(Icons.upload_file_outlined),
                        label: const Text('Importar JSON'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: _ServerUrlEditor(initialUrl: url),
            ),
          ),
        ] else ...[
          Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Filtrar...',
                  ),
                  onChanged: (v) => setState(() => search = v),
                ),
              ),
              if (subTab == 1 || subTab == 2) ...[
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () => subTab == 1
                      ? _showNodeDialog()
                      : _showEdgeDialog(ws.nodes),
                  icon: const Icon(Icons.add),
                  label: const Text('Agregar'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          if (subTab == 1)
            for (final n in ws.nodes.where(
              (x) =>
                  q.isEmpty ||
                  x.name.toLowerCase().contains(q) ||
                  x.department.toLowerCase().contains(q),
            ))
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(n.name),
                  subtitle: Text(
                    '${n.department} · ${n.isCapital ? "Capital" : "Empalme"} · (${n.lat.toStringAsFixed(2)}, ${n.lon.toStringAsFixed(2)})',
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
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        onPressed: () => _showNodeDialog(existing: n),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete_outline,
                          size: 20,
                          color: PeraColors.danger,
                        ),
                        onPressed: () async {
                          final err = await ref
                              .read(peraControllerProvider.notifier)
                              .mutate(
                                (rev) => ref
                                    .read(apiProvider)
                                    .deleteNode(n.id, expectedRevision: rev),
                              );
                          _snack(err ?? 'Nodo ${n.name} eliminado.');
                        },
                      ),
                    ],
                  ),
                ),
              )
          else if (subTab == 2)
            for (final e in ws.edges.where(
              (x) =>
                  q.isEmpty ||
                  x.name.toLowerCase().contains(q) ||
                  x.from.toLowerCase().contains(q) ||
                  x.to.toLowerCase().contains(q),
            ))
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text('${e.from} → ${e.to}'),
                  subtitle: Text(
                    '${e.name} · ${formatKm(e.distanceM)} · ${formatDuration(e.durationS)} · ${e.tolls.length} peajes',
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
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        onPressed: () => _showEdgeDialog(ws.nodes, existing: e),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete_outline,
                          size: 20,
                          color: PeraColors.danger,
                        ),
                        onPressed: () async {
                          final err = await ref
                              .read(peraControllerProvider.notifier)
                              .mutate(
                                (rev) => ref
                                    .read(apiProvider)
                                    .deleteEdge(e.id, expectedRevision: rev),
                              );
                          _snack(err ?? 'Tramo eliminado.');
                        },
                      ),
                    ],
                  ),
                ),
              )
          else
            for (final t in ws.tolls
                .where(
                  (x) =>
                      q.isEmpty ||
                      x.name.toLowerCase().contains(q) ||
                      x.department.toLowerCase().contains(q),
                )
                .take(80))
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(t.name),
                  subtitle: Text(
                    '${t.department} · Cat I: ${formatCop(t.tariffsCopCent['I'])} · ${t.edgeId}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        onPressed: () => _showEditTollDialog(t),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete_outline,
                          size: 20,
                          color: PeraColors.danger,
                        ),
                        onPressed: () async {
                          final err = await ref
                              .read(peraControllerProvider.notifier)
                              .mutate(
                                (rev) => ref
                                    .read(apiProvider)
                                    .deleteToll(
                                      t.passageId,
                                      expectedRevision: rev,
                                    ),
                              );
                          _snack(err ?? 'Paso de peaje eliminado.');
                        },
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

class _ServerUrlEditor extends ConsumerStatefulWidget {
  final String initialUrl;
  const _ServerUrlEditor({required this.initialUrl});
  @override
  ConsumerState<_ServerUrlEditor> createState() => _ServerUrlEditorState();
}

class _ServerUrlEditorState extends ConsumerState<_ServerUrlEditor> {
  late final TextEditingController ctrl = TextEditingController(
    text: widget.initialUrl,
  );
  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'Servidor backend Python (FastAPI)',
        style: TextStyle(fontWeight: FontWeight.w700, color: PeraColors.ink),
      ),
      const SizedBox(height: 6),
      TextField(
        controller: ctrl,
        decoration: const InputDecoration(
          hintText: 'http://127.0.0.1:8765 o http://192.168.x.x:8765',
        ),
      ),
      const SizedBox(height: 8),
      FilledButton(
        onPressed: () {
          ref.read(apiUrlProvider.notifier).setUrl(ctrl.text);
          ref.read(peraControllerProvider.notifier).refreshAll();
        },
        child: const Text('Conectar y sincronizar'),
      ),
    ],
  );
}
