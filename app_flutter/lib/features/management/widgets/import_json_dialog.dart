import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/pera_theme.dart';
import '../../../data/models/models.dart';
import '../../../state/pera_controller.dart';

class ImportJsonDialog extends ConsumerStatefulWidget {
  const ImportJsonDialog({super.key});

  @override
  ConsumerState<ImportJsonDialog> createState() => _ImportJsonDialogState();
}

class _ImportJsonDialogState extends ConsumerState<ImportJsonDialog> {
  final _ctrl = TextEditingController();
  ImportPreviewResult? _preview;
  String? _errorMsg;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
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
