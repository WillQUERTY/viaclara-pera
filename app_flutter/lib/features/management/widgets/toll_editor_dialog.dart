import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/pera_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../state/pera_controller.dart';

class TollEditorDialog extends ConsumerStatefulWidget {
  final TollItem toll;
  const TollEditorDialog({super.key, required this.toll});

  @override
  ConsumerState<TollEditorDialog> createState() => _TollEditorDialogState();
}

class _TollEditorDialogState extends ConsumerState<TollEditorDialog> {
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
            decoration: const InputDecoration(labelText: 'Tarifa Cat. I (COP)'),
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
