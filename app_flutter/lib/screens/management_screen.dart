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
                      style: const TextStyle(
                        color: PeraColors.danger,
                        fontSize: 12,
                      ),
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
                    final parsed =
                        jsonDecode(ctrl.text) as Map<String, dynamic>;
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
                    await ref
                        .read(peraControllerProvider.notifier)
                        .refreshAll();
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
          title: Text(
            existing == null ? 'Nueva ciudad / nodo' : 'Editar ${existing.name}',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (existing == null)
                  TextField(
                    controller: idCtrl,
                    decoration: const InputDecoration(
                      labelText: 'ID único (ej. aguachica_sur)',
                    ),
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
                final err = await ref
                    .read(peraControllerProvider.notifier)
                    .mutate((rev) async {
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
                    });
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

  Future<void> _showEdgeDialog(
    List<CityNode> nodes, {
    RoadEdge? existing,
  }) async {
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
          title: Text(
            existing == null ? 'Nuevo tramo dirigido' : 'Editar ${existing.id}',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (existing == null) ...[
                  TextField(
                    controller: idCtrl,
                    decoration: const InputDecoration(
                      labelText: 'ID tramo (ej. val_smr_1)',
                    ),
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
                  decoration: const InputDecoration(
                    labelText: 'Nombre del corredor',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: distCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Distancia (metros)',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: durCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Duración (segundos)',
                  ),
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
                final err = await ref
                    .read(peraControllerProvider.notifier)
                    .mutate((rev) async {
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
                    });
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
                decoration: const InputDecoration(
                  labelText: 'Tarifa Cat. I (COP)',
                ),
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
                final updatedTariffs = Map<String, int>.from(
                  toll.tariffsCopCent,
                );
                updatedTariffs['I'] = cop;
                final err = await ref
                    .read(peraControllerProvider.notifier)
                    .mutate(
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
    final h = ws.health;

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
          selected: {subTab},
          onSelectionChanged: (s) => setState(() {
            subTab = s.first;
            search = '';
          }),
        ),
        const SizedBox(height: 12),

        if (subTab == 0) ...[
          // 1. LIVE HEALTH HERO CARD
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
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: h?.synchronized == true
                            ? const Color(0xff2dd4bf)
                            : PeraColors.gold,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        h == null
                            ? 'Backend desconectado'
                            : (h.synchronized
                                  ? 'RAM ↔ SQLite sincronizados'
                                  : 'Revisión pendiente'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    if (h != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          'Rev. #${h.revisionNumber}',
                          style: const TextStyle(
                            color: Color(0xff5eead4),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                if (h != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Dataset: ${h.datasetId} · Motor ${h.engineVersion}',
                    style: const TextStyle(
                      color: Color(0xffb8d4cb),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _HealthBadge('${h.activeNodes}', 'Nodos'),
                      _HealthBadge('${h.activeEdges}', 'Tramos'),
                      _HealthBadge('${h.uniqueTollStations}', 'Peajes'),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 2. 2x2 SESSION & PERSISTENCE ACTION GRID
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 1.5,
            children: [
              _SessionActionCard(
                icon: Icons.public_rounded,
                color: PeraColors.teal,
                title: 'Cargar Colombia',
                subtitle: '32 capitales y 103 peajes reales',
                onTap: () => _confirmSessionMode(
                  'national_default',
                  'Cargar red Colombia (32 capitales)',
                ),
              ),
              _SessionActionCard(
                icon: Icons.delete_sweep_rounded,
                color: PeraColors.gold,
                title: 'Iniciar vacío',
                subtitle: 'Sesión limpia sin datos precargados',
                onTap: () =>
                    _confirmSessionMode('empty', 'Iniciar sesión vacía'),
              ),
              _SessionActionCard(
                icon: Icons.download_rounded,
                color: PeraColors.ink,
                title: 'Exportar JSON',
                subtitle: 'Copia archivo canónico v1.0',
                onTap: _exportJson,
              ),
              _SessionActionCard(
                icon: Icons.upload_file_rounded,
                color: PeraColors.ink,
                title: 'Importar JSON',
                subtitle: 'Vista previa y commit atómico',
                onTap: _importJsonDialog,
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 3. COMPACT COLLAPSIBLE SERVER CONNECTION CARD
          Card(
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              leading: const Icon(Icons.dns_outlined, color: PeraColors.teal),
              title: const Text(
                'Conexión backend Python',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: PeraColors.ink,
                ),
              ),
              subtitle: Text(
                url,
                style: const TextStyle(
                  fontSize: 12,
                  color: PeraColors.inkMuted,
                ),
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  child: _ServerUrlEditor(initialUrl: url),
                ),
              ],
            ),
          ),
        ] else ...[
          Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Buscar registro...',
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
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Nuevo'),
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
                  leading: CircleAvatar(
                    radius: 18,
                    backgroundColor: n.isCapital
                        ? PeraColors.tealSoft
                        : PeraColors.sage,
                    child: Icon(
                      n.isCapital
                          ? Icons.location_city_rounded
                          : Icons.call_split_rounded,
                      size: 18,
                      color: n.isCapital ? PeraColors.teal : PeraColors.inkSoft,
                    ),
                  ),
                  title: Text(
                    n.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: Text(
                    '${n.department} · ${n.isCapital ? "Capital" : "Empalme"}',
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
                            await _showNodeDialog(existing: n);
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
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Eliminar'),
                          ),
                        ],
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
                  leading: CircleAvatar(
                    radius: 18,
                    backgroundColor: e.active
                        ? PeraColors.tealSoft
                        : PeraColors.dangerSoft,
                    child: Icon(
                      e.active
                          ? Icons.alt_route_rounded
                          : Icons.block_rounded,
                      size: 18,
                      color: e.active ? PeraColors.teal : PeraColors.danger,
                    ),
                  ),
                  title: Text(
                    '${e.from} → ${e.to}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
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
                            await _showEdgeDialog(ws.nodes, existing: e);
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
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Eliminar'),
                          ),
                        ],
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
                  leading: const CircleAvatar(
                    radius: 18,
                    backgroundColor: PeraColors.goldSoft,
                    child: Icon(
                      Icons.toll_rounded,
                      size: 18,
                      color: PeraColors.gold,
                    ),
                  ),
                  title: Text(
                    t.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: Text(
                    '${t.department} · ${formatCop(t.tariffsCopCent['I'])} (Cat I)',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (act) async {
                      if (act == 'edit') {
                        await _showEditTollDialog(t);
                      } else if (act == 'delete') {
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
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'edit',
                        child: Text('Editar tarifa'),
                      ),
                      PopupMenuItem(value: 'delete', child: Text('Eliminar')),
                    ],
                  ),
                ),
              ),
        ],
      ],
    );
  }
}

class _HealthBadge extends StatelessWidget {
  final String value;
  final String label;
  const _HealthBadge(this.value, this.label);

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
          Text(
            label,
            style: const TextStyle(color: Color(0xffa7cfc4), fontSize: 10.5),
          ),
        ],
      ),
    ),
  );
}

class _SessionActionCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _SessionActionCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: color),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13.5,
                color: PeraColors.ink,
              ),
            ),
            Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: PeraColors.inkMuted),
            ),
          ],
        ),
      ),
    ),
  );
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
