import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/pera_theme.dart';
import '../../../data/models/models.dart';
import '../../../state/pera_controller.dart';

class NodeEditorDialog extends ConsumerStatefulWidget {
  final CityNode? existing;
  const NodeEditorDialog({super.key, this.existing});

  @override
  ConsumerState<NodeEditorDialog> createState() => _NodeEditorDialogState();
}

class _NodeEditorDialogState extends ConsumerState<NodeEditorDialog> {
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
    _lonCtrl = TextEditingController(
      text: e != null ? e.lon.toString() : '-74.08',
    );
    _latCtrl = TextEditingController(
      text: e != null ? e.lat.toString() : '4.61',
    );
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
            final err = await ref.read(peraControllerProvider.notifier).mutate((
              rev,
            ) async {
              if (existing == null) {
                await ref.read(apiProvider).createNode({
                  'id': _idCtrl.text.trim(),
                  'name': _nameCtrl.text.trim(),
                  'department': _deptCtrl.text.trim(),
                  'divipola_code': '',
                  'kind': 'city',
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
