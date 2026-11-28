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

  Future<void> _importJsonDialog() async {
    final msg = await showDialog<String>(
      context: context,
      builder: (_) => const _ImportJsonDialog(),
    );
    if (msg != null) _snack(msg);
  }

  Future<void> _showNodeDialog({CityNode? existing}) async {
    final msg = await showDialog<String>(
      context: context,
      builder: (_) => _NodeEditorDialog(existing: existing),
    );
    if (msg != null) _snack(msg);
  }

  Future<void> _showEdgeDialog(
    List<CityNode> nodes, {
    RoadEdge? existing,
  }) async {
    final msg = await showDialog<String>(
      context: context,
      builder: (_) => _EdgeEditorDialog(nodes: nodes, existing: existing),
    );
    if (msg != null) _snack(msg);
  }

  Future<void> _showEditTollDialog(TollItem toll) async {
    final msg = await showDialog<String>(
      context: context,
      builder: (_) => _TollEditorDialog(toll: toll),
    );
    if (msg != null) _snack(msg);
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
            childAspectRatio: 1.48,
            children: [
              _SessionActionCard(
                icon: Icons.public_rounded,
                color: PeraColors.teal,
                title: 'Colombia Completa',
                subtitle: '32 capitales + 299 municipios',
                onTap: () => _confirmSessionMode(
                  'national_municipal',
                  'Cargar Colombia completa (capitales + municipios)',
                ),
              ),
              _SessionActionCard(
                icon: Icons.account_balance_outlined,
                color: PeraColors.ink,
                title: 'Solo 32 Capitales',
                subtitle: 'Red base Parcial 3 (103 peajes)',
                onTap: () => _confirmSessionMode(
                  'national_default',
                  'Cargar red base de 32 capitales',
                ),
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
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: PeraColors.gold,
              side: BorderSide(color: PeraColors.gold.withValues(alpha: 0.45)),
              backgroundColor: PeraColors.surface,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
            ),
            onPressed: () =>
                _confirmSessionMode('empty', 'Iniciar sesión vacía'),
            icon: const Icon(Icons.delete_sweep_rounded, size: 18),
            label: const Text(
              'Iniciar vacío (sin datos precargados)',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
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
          if (subTab == 1) ...[
            for (final n in ws.nodes
                .where(
                  (x) =>
                      q.isEmpty ||
                      x.name.toLowerCase().contains(q) ||
                      x.department.toLowerCase().contains(q) ||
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
                      n.isCapital
                          ? Icons.location_city_rounded
                          : Icons.place_outlined,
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
              ),
          ] else if (subTab == 2) ...[
            for (final e in ws.edges
                .where(
                  (x) =>
                      q.isEmpty ||
                      x.name.toLowerCase().contains(q) ||
                      x.from.toLowerCase().contains(q) ||
                      x.to.toLowerCase().contains(q),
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
              ),
          ] else ...[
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

class _ImportJsonDialog extends ConsumerStatefulWidget {
  const _ImportJsonDialog();

  @override
  ConsumerState<_ImportJsonDialog> createState() => _ImportJsonDialogState();
}

class _ImportJsonDialogState extends ConsumerState<_ImportJsonDialog> {
  final _ctrl = TextEditingController();
  ImportPreviewResult? _preview;
  String? _errorMsg;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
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
                controller: _ctrl,
                maxLines: 6,
                decoration: const InputDecoration(
                  hintText: '{"schema_version":"1.0", ...}',
                ),
              ),
              if (_errorMsg != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorMsg!,
                  style: const TextStyle(color: PeraColors.danger, fontSize: 12),
                ),
              ],
              if (_preview != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _preview!.valid
                        ? PeraColors.tealSoft
                        : PeraColors.dangerSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _preview!.valid
                            ? 'Vista previa válida · Listo para publicar'
                            : 'Candidato rechazado',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        'Nodos: ${_preview!.nodesCount} · Tramos: ${_preview!.edgesCount} · Peajes: ${_preview!.tollsCount}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      for (final e in _preview!.errors)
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
          onPressed: () => Navigator.pop(context),
          child: const Text('Cerrar'),
        ),
        if (_preview == null || !_preview!.valid)
          FilledButton(
            onPressed: () async {
              try {
                final parsed = jsonDecode(_ctrl.text) as Map<String, dynamic>;
                final p = await ref.read(apiProvider).previewImport(parsed);
                if (!mounted) return;
                setState(() {
                  _preview = p;
                  _errorMsg = null;
                });
              } catch (e) {
                if (!mounted) return;
                setState(() => _errorMsg = 'JSON inválido: $e');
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
                      _preview!.candidateId,
                      expectedRevision: _preview!.baseRevision,
                      idempotencyKey: 'mob-${_preview!.candidateId}',
                    );
                await ref.read(peraControllerProvider.notifier).refreshAll();
                if (!context.mounted) return;
                Navigator.pop(context, 'Dataset importado y publicado.');
              } catch (e) {
                if (!mounted) return;
                setState(() => _errorMsg = e.toString());
              }
            },
            child: const Text('Confirmar publicación'),
          ),
      ],
    );
  }
}

class _NodeEditorDialog extends ConsumerStatefulWidget {
  final CityNode? existing;
  const _NodeEditorDialog({this.existing});

  @override
  ConsumerState<_NodeEditorDialog> createState() => _NodeEditorDialogState();
}

class _NodeEditorDialogState extends ConsumerState<_NodeEditorDialog> {
  late final TextEditingController _idCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _deptCtrl;
  late final TextEditingController _lonCtrl;
  late final TextEditingController _latCtrl;
  late bool _isCap;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _idCtrl = TextEditingController(text: e?.id ?? '');
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _deptCtrl = TextEditingController(text: e?.department ?? '');
    _lonCtrl = TextEditingController(text: e != null ? e.lon.toString() : '-74.08');
    _latCtrl = TextEditingController(text: e != null ? e.lat.toString() : '4.61');
    _isCap = e?.isCapital ?? true;
  }

  @override
  void dispose() {
    _idCtrl.dispose();
    _nameCtrl.dispose();
    _deptCtrl.dispose();
    _lonCtrl.dispose();
    _latCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    return AlertDialog(
      title: Text(
        existing == null ? 'Nueva ciudad / nodo' : 'Editar ${existing.name}',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (existing == null)
              TextField(
                controller: _idCtrl,
                decoration: const InputDecoration(
                  labelText: 'ID único (ej. aguachica_sur)',
                ),
              ),
            const SizedBox(height: 8),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'Nombre'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _deptCtrl,
              decoration: const InputDecoration(labelText: 'Departamento'),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _lonCtrl,
                    decoration: const InputDecoration(labelText: 'Longitud'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _latCtrl,
                    decoration: const InputDecoration(labelText: 'Latitud'),
                  ),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Es capital departamental'),
              value: _isCap,
              onChanged: (v) => setState(() => _isCap = v),
            ),
            if (_errorMsg != null)
              Text(
                _errorMsg!,
                style: const TextStyle(color: PeraColors.danger, fontSize: 12),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () async {
            final lon = double.tryParse(_lonCtrl.text.replaceAll(',', '.'));
            final lat = double.tryParse(_latCtrl.text.replaceAll(',', '.'));
            if (lon == null || lat == null || _nameCtrl.text.trim().isEmpty) {
              setState(() => _errorMsg = 'Revisa nombre y coordenadas válidas.');
              return;
            }
            final err = await ref
                .read(peraControllerProvider.notifier)
                .mutate((rev) async {
                  if (existing == null) {
                    await ref.read(apiProvider).createNode({
                      'id': _idCtrl.text.trim(),
                      'name': _nameCtrl.text.trim(),
                      'department': _deptCtrl.text.trim(),
                      'divipola_code': '',
                      'kind': _isCap ? 'city' : 'junction',
                      'lon': lon,
                      'lat': lat,
                      'is_capital': _isCap,
                      'active': true,
                      'expected_revision': rev,
                    });
                  } else {
                    await ref.read(apiProvider).updateNode(existing.id, {
                      'name': _nameCtrl.text.trim(),
                      'department': _deptCtrl.text.trim(),
                      'lon': lon,
                      'lat': lat,
                      'is_capital': _isCap,
                      'expected_revision': rev,
                    });
                  }
                });
            if (!context.mounted) return;
            Navigator.pop(context, err ?? 'Ciudad guardada en nueva revisión.');
          },
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

class _EdgeEditorDialog extends ConsumerStatefulWidget {
  final List<CityNode> nodes;
  final RoadEdge? existing;
  const _EdgeEditorDialog({required this.nodes, this.existing});

  @override
  ConsumerState<_EdgeEditorDialog> createState() => _EdgeEditorDialogState();
}

class _EdgeEditorDialogState extends ConsumerState<_EdgeEditorDialog> {
  late final TextEditingController _idCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _distCtrl;
  late final TextEditingController _durCtrl;
  late String _fromId;
  late String _toId;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _idCtrl = TextEditingController(text: e?.id ?? '');
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _distCtrl = TextEditingController(text: e != null ? '${e.distanceM}' : '100000');
    _durCtrl = TextEditingController(
      text: e?.durationS != null ? '${e!.durationS}' : '5400',
    );
    _fromId = e?.from ?? (widget.nodes.isNotEmpty ? widget.nodes.first.id : '');
    _toId =
        e?.to ?? (widget.nodes.length > 1 ? widget.nodes[1].id : _fromId);
  }

  @override
  void dispose() {
    _idCtrl.dispose();
    _nameCtrl.dispose();
    _distCtrl.dispose();
    _durCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    return AlertDialog(
      title: Text(
        existing == null ? 'Nuevo tramo dirigido' : 'Editar ${existing.id}',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (existing == null) ...[
              TextField(
                controller: _idCtrl,
                decoration: const InputDecoration(
                  labelText: 'ID tramo (ej. val_smr_1)',
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _fromId,
                decoration: const InputDecoration(labelText: 'Desde'),
                items: [
                  for (final n in widget.nodes)
                    DropdownMenuItem(value: n.id, child: Text(n.name)),
                ],
                onChanged: (v) => setState(() => _fromId = v ?? _fromId),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _toId,
                decoration: const InputDecoration(labelText: 'Hasta'),
                items: [
                  for (final n in widget.nodes)
                    DropdownMenuItem(value: n.id, child: Text(n.name)),
                ],
                onChanged: (v) => setState(() => _toId = v ?? _toId),
              ),
              const SizedBox(height: 8),
            ],
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Nombre del corredor',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _distCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Distancia (metros)',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _durCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Duración (segundos)',
              ),
            ),
            if (_errorMsg != null) ...[
              const SizedBox(height: 8),
              Text(
                _errorMsg!,
                style: const TextStyle(color: PeraColors.danger, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () async {
            final dm = int.tryParse(_distCtrl.text.trim());
            final ds = int.tryParse(_durCtrl.text.trim());
            if (dm == null || dm <= 0) {
              setState(
                () => _errorMsg = 'Distancia en metros debe ser positiva.',
              );
              return;
            }
            final err = await ref
                .read(peraControllerProvider.notifier)
                .mutate((rev) async {
                  if (existing == null) {
                    await ref.read(apiProvider).createEdge({
                      'id': _idCtrl.text.trim(),
                      'from': _fromId,
                      'to': _toId,
                      'name': _nameCtrl.text.trim(),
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
                      'name': _nameCtrl.text.trim(),
                      'distance_m': dm,
                      'duration_s': ds,
                      'expected_revision': rev,
                    });
                  }
                });
            if (!context.mounted) return;
            Navigator.pop(context, err ?? 'Tramo guardado en nueva revisión.');
          },
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

class _TollEditorDialog extends ConsumerStatefulWidget {
  final TollItem toll;
  const _TollEditorDialog({required this.toll});

  @override
  ConsumerState<_TollEditorDialog> createState() => _TollEditorDialogState();
}

class _TollEditorDialogState extends ConsumerState<_TollEditorDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _cat1Ctrl;
  late bool _active;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.toll.name);
    _cat1Ctrl = TextEditingController(
      text: ((widget.toll.tariffsCopCent['I'] ?? 0) / 100.0).toStringAsFixed(0),
    );
    _active = widget.toll.active;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _cat1Ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final toll = widget.toll;
    return AlertDialog(
      title: Text('Editar peaje · ${toll.name}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(labelText: 'Nombre'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _cat1Ctrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Tarifa Cat. I (COP)',
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Peaje activo'),
            value: _active,
            onChanged: (v) => setState(() => _active = v),
          ),
          if (_errorMsg != null)
            Text(
              _errorMsg!,
              style: const TextStyle(color: PeraColors.danger, fontSize: 12),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () async {
            final cop = parseScaledDecimal(_cat1Ctrl.text, 2, 0, 100000000);
            if (cop == null) {
              setState(() => _errorMsg = 'Tarifa inválida.');
              return;
            }
            final updatedTariffs = Map<String, int>.from(toll.tariffsCopCent);
            updatedTariffs['I'] = cop;
            final err = await ref
                .read(peraControllerProvider.notifier)
                .mutate(
                  (rev) => ref.read(apiProvider).upsertToll(toll.edgeId, {
                    'passage_id': toll.passageId,
                    'station_id': toll.stationId,
                    'name': _nameCtrl.text.trim(),
                    'department': toll.department,
                    'source': '${toll.source} (editado)',
                    'lon': toll.lon,
                    'lat': toll.lat,
                    'active': _active,
                    'tariffs_cop_cent': updatedTariffs,
                    'expected_revision': rev,
                  }),
                );
            if (!context.mounted) return;
            Navigator.pop(context, err ?? 'Peaje actualizado.');
          },
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
