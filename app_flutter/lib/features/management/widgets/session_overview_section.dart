import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/pera_theme.dart';
import '../../../data/models/models.dart';
import '../../../state/pera_controller.dart';

class SessionOverviewSection extends StatelessWidget {
  final HealthInfo? health;
  final String serverUrl;
  final bool technicalMode;
  final bool useMapTiles;
  final ValueChanged<bool> onTechnicalModeChanged;
  final VoidCallback onToggleMapTiles;
  final VoidCallback onOpenPilotOsm;
  final void Function(String mode, String label) onConfirmSessionMode;
  final VoidCallback onExportJson;
  final VoidCallback onImportJson;

  const SessionOverviewSection({
    super.key,
    required this.health,
    required this.serverUrl,
    required this.technicalMode,
    required this.useMapTiles,
    required this.onTechnicalModeChanged,
    required this.onToggleMapTiles,
    required this.onOpenPilotOsm,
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
        // 1. Hero status & coverage card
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
                      color: h?.synchronized == true && (h?.activeNodes ?? 0) > 0
                          ? const Color(0xff2dd4bf)
                          : PeraColors.gold,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      h == null
                          ? 'Sin conexión con el servidor'
                          : (technicalMode
                                ? (h.synchronized
                                      ? 'RAM ↔ SQLite sincronizados'
                                      : 'Revisión pendiente')
                                : (h.activeNodes == 0
                                      ? 'Sin red vial cargada'
                                      : 'Red vial de Colombia activa')),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  if (h != null && technicalMode)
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
                  technicalMode
                      ? 'Dataset: ${h.datasetId} · Motor ${h.engineVersion}'
                      : (h.activeMunicipalities > 0
                            ? 'Capitales, municipios y tarifas oficiales ANI / INVÍAS'
                            : (h.activeNodes > 0
                                  ? '32 capitales departamentales · Tarifas ANI / INVÍAS'
                                  : 'Carga una red debajo para comenzar a planear viajes')),
                  style: const TextStyle(
                    color: Color(0xffb8d4cb),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _HealthBadge('${h.activeNodes}', 'Destinos'),
                    _HealthBadge('${h.activeEdges}', 'Tramos'),
                    _HealthBadge('${h.uniqueTollStations}', 'Peajes'),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Map display preference
        Card(
          child: SwitchListTile(
            secondary: Icon(
              useMapTiles ? Icons.map_rounded : Icons.layers_outlined,
              color: PeraColors.teal,
            ),
            title: const Text(
              'Mapa detallado en línea',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: PeraColors.ink,
              ),
            ),
            subtitle: const Text(
              'Muestra calles, ciudades y relieve real. Desactívalo para usar el mapa vectorial sin conexión.',
              style: TextStyle(fontSize: 11.5, color: PeraColors.inkSoft),
            ),
            value: useMapTiles,
            onChanged: (_) => onToggleMapTiles(),
          ),
        ),
        const SizedBox(height: 10),

        // 3. Coverage & backups grid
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
                'Cargar Colombia completa',
              ),
            ),
            _SessionActionCard(
              icon: Icons.account_balance_outlined,
              color: PeraColors.ink,
              title: 'Principales Capitales',
              subtitle: '32 capitales y 103 peajes',
              onTap: () => onConfirmSessionMode(
                'national_default',
                'Cargar 32 capitales de Colombia',
              ),
            ),
            _SessionActionCard(
              icon: Icons.download_rounded,
              color: PeraColors.ink,
              title: 'Exportar respaldo',
              subtitle: 'Copia tus datos en JSON',
              onTap: onExportJson,
            ),
            _SessionActionCard(
              icon: Icons.upload_file_rounded,
              color: PeraColors.ink,
              title: 'Importar archivo',
              subtitle: 'Carga un respaldo JSON',
              onTap: onImportJson,
            ),
          ],
        ),
        const SizedBox(height: 12),

        // 4. Discreet Technical Mode (PERA · Parcial 3) drawer
        Card(
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            initiallyExpanded: technicalMode,
            leading: Icon(
              Icons.science_outlined,
              color: technicalMode ? PeraColors.teal : PeraColors.inkMuted,
            ),
            title: const Text(
              'Modo Técnico · PERA (Parcial 3)',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14,
                color: PeraColors.ink,
              ),
            ),
            subtitle: Text(
              technicalMode
                  ? 'Activo · Dijkstra paso a paso, Piloto OSM y diagnósticos'
                  : 'Herramientas académicas, trazas C++20 y conexión',
              style: const TextStyle(fontSize: 11.5, color: PeraColors.inkMuted),
            ),
            children: [
              SwitchListTile(
                dense: true,
                title: const Text(
                  'Mostrar controles técnicos en toda la app',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: PeraColors.ink,
                  ),
                ),
                subtitle: const Text(
                  'Activa indicadores C++20, revisiones SQLite, Piloto OSM y reproducción Dijkstra abierta.',
                  style: TextStyle(fontSize: 11.5),
                ),
                value: technicalMode,
                onChanged: onTechnicalModeChanged,
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (h != null) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: PeraColors.sage,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Motor: ${h.engineVersion} · Rev. #${h.revisionNumber}\n'
                          'Dataset: ${h.datasetId}\n'
                          'RAM ↔ SQLite: ${h.synchronized ? "Sincronizado" : "Pendiente"} · '
                          '${h.roadConnectedCapitals}/${h.activeCapitals} capitales conectadas',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: PeraColors.inkSoft,
                            height: 1.4,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    OutlinedButton.icon(
                      onPressed: onOpenPilotOsm,
                      icon: const Icon(Icons.verified_outlined, size: 18),
                      label: const Text(
                        'Piloto OSM Forense · La Cordialidad',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: PeraColors.gold,
                        side: BorderSide(
                          color: PeraColors.gold.withValues(alpha: 0.45),
                        ),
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
                    const Text(
                      'Servidor local / LAN',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: PeraColors.inkSoft,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _ServerUrlEditor(initialUrl: serverUrl),
                  ],
                ),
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
          hintText: 'http://155.133.22.12:8765 o http://127.0.0.1:8765',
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
