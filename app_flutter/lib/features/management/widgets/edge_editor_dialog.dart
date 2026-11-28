import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/pera_theme.dart';
import '../../../data/models/models.dart';
import '../../../state/pera_controller.dart';

class EdgeEditorDialog extends ConsumerStatefulWidget {
  final List<CityNode> nodes;
  final RoadEdge? existing;
  const EdgeEditorDialog({super.key, required this.nodes, this.existing});

  @override
  ConsumerState<EdgeEditorDialog> createState() => _EdgeEditorDialogState();
}

class _EdgeEditorDialogState extends ConsumerState<EdgeEditorDialog> {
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
    _distCtrl = TextEditingController(
      text: e != null ? '${e.distanceM}' : '100000',
    );
    _durCtrl = TextEditingController(
      text: e?.durationS != null ? '${e!.durationS}' : '5400',
    );
    _fromId = e?.from ?? (widget.nodes.isNotEmpty ? widget.nodes.first.id : '');
    _toId = e?.to ?? (widget.nodes.length > 1 ? widget.nodes[1].id : _fromId);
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
              decoration: const InputDecoration(labelText: 'Distancia (metros)'),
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
            final err = await ref.read(peraControllerProvider.notifier).mutate((
              rev,
            ) async {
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
