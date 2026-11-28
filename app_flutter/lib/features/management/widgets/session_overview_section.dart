import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/pera_theme.dart';
import '../../../data/models/models.dart';
import '../../../state/pera_controller.dart';

class SessionOverviewSection extends StatelessWidget {
  final HealthInfo? health;
  final String serverUrl;
  final void Function(String mode, String label) onConfirmSessionMode;
  final VoidCallback onExportJson;
  final VoidCallback onImportJson;

  const SessionOverviewSection({
    super.key,
    required this.health,
    required this.serverUrl,
    required this.onConfirmSessionMode,
    required this.onExportJson,
    required this.onImportJson,
  });

  @override
  Widget build(BuildContext context) {
    final h = health;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
              onTap: () => onConfirmSessionMode(
                'national_municipal',
                'Cargar Colombia completa (capitales + municipios)',
              ),
            ),
            _SessionActionCard(
              icon: Icons.account_balance_outlined,
              color: PeraColors.ink,
              title: 'Solo 32 Capitales',
              subtitle: 'Red base Parcial 3 (103 peajes)',
              onTap: () => onConfirmSessionMode(
                'national_default',
                'Cargar red base de 32 capitales',
              ),
            ),
            _SessionActionCard(
              icon: Icons.download_rounded,
              color: PeraColors.ink,
              title: 'Exportar JSON',
              subtitle: 'Copia archivo canónico v1.0',
              onTap: onExportJson,
            ),
            _SessionActionCard(
              icon: Icons.upload_file_rounded,
              color: PeraColors.ink,
              title: 'Importar JSON',
              subtitle: 'Vista previa y commit atómico',
              onTap: onImportJson,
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
              onConfirmSessionMode('empty', 'Iniciar sesión vacía'),
          icon: const Icon(Icons.delete_sweep_rounded, size: 18),
          label: const Text(
            'Iniciar vacío (sin datos precargados)',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 12),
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
              serverUrl,
              style: const TextStyle(fontSize: 12, color: PeraColors.inkMuted),
            ),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                child: _ServerUrlEditor(initialUrl: serverUrl),
              ),
            ],
          ),
        ),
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
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.initialUrl,
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _ctrl,
        decoration: const InputDecoration(
          hintText: 'http://127.0.0.1:8765 o http://192.168.x.x:8765',
        ),
      ),
      const SizedBox(height: 8),
      FilledButton(
        onPressed: () {
          ref.read(apiUrlProvider.notifier).setUrl(_ctrl.text);
          ref.read(peraControllerProvider.notifier).refreshAll();
        },
        child: const Text('Conectar y sincronizar'),
      ),
    ],
  );
}
