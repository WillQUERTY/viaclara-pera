import 'package:flutter/material.dart';

import '../../../core/theme/pera_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';

class CityPickerSheet extends StatefulWidget {
  final String title;
  final List<CityNode> locations;
  final String? selectedId;

  const CityPickerSheet({
    super.key,
    required this.title,
    required this.locations,
    required this.selectedId,
  });

  @override
  State<CityPickerSheet> createState() => _CityPickerSheetState();
}

class _CityPickerSheetState extends State<CityPickerSheet> {
  String _query = '';
  String _filterMode = 'all';

  @override
  Widget build(BuildContext context) {
    final q = foldAccents(_query.trim());
    final capCount = widget.locations.where((c) => c.isCapital).length;
    final muniCount = widget.locations.length - capCount;
    final cesarCount = widget.locations
        .where((c) => foldAccents(c.department) == 'cesar')
        .length;

    final filtered = widget.locations.where((c) {
      if (_filterMode == 'capitals' && !c.isCapital) return false;
      if (_filterMode == 'municipalities' && c.isCapital) return false;
      if (_filterMode == 'cesar' && foldAccents(c.department) != 'cesar') {
        return false;
      }
      if (q.isEmpty) return true;
      return foldAccents(c.name).contains(q) ||
          foldAccents(c.department).contains(q) ||
          c.divipolaCode.contains(q);
    }).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      maxChildSize: 0.94,
      builder: (sheetCtx, ctrl) => Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.viewInsetsOf(sheetCtx).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${widget.title} · ${filtered.length} localidades',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: PeraColors.ink,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Buscar municipio, capital, depto o DIVIPOLA...',
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            if (muniCount > 0) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 34,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _FilterPill(
                      label: 'Todos (${widget.locations.length})',
                      selected: _filterMode == 'all',
                      onTap: () => setState(() => _filterMode = 'all'),
                    ),
                    _FilterPill(
                      label: 'Capitales ($capCount)',
                      selected: _filterMode == 'capitals',
                      onTap: () => setState(() => _filterMode = 'capitals'),
                    ),
                    if (cesarCount > 1)
                      _FilterPill(
                        label: 'Cesar ($cesarCount)',
                        selected: _filterMode == 'cesar',
                        onTap: () => setState(() => _filterMode = 'cesar'),
                      ),
                    _FilterPill(
                      label: 'Municipios ($muniCount)',
                      selected: _filterMode == 'municipalities',
                      onTap: () =>
                          setState(() => _filterMode = 'municipalities'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                controller: ctrl,
                itemCount: filtered.length,
                itemBuilder: (_, i) {
                  final c = filtered[i];
                  return ListTile(
                    selected: c.id == widget.selectedId,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    leading: CircleAvatar(
                      radius: 17,
                      backgroundColor: c.isCapital
                          ? PeraColors.tealSoft
                          : PeraColors.sage,
                      child: Icon(
                        c.isCapital
                            ? Icons.location_city_rounded
                            : Icons.place_outlined,
                        size: 17,
                        color: c.isCapital
                            ? PeraColors.teal
                            : PeraColors.inkSoft,
                      ),
                    ),
                    title: Text(
                      c.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${c.department} · ${c.isCapital ? "Capital" : "Municipio"} · ${c.divipolaCode}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: c.roadConnected
                        ? const Icon(
                            Icons.directions_car_outlined,
                            size: 18,
                            color: PeraColors.teal,
                          )
                        : Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: PeraColors.goldSoft,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Text(
                              'Sin vía',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: PeraColors.gold,
                              ),
                            ),
                          ),
                    onTap: () => Navigator.pop(context, c),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 6),
    child: ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 11.5)),
      selected: selected,
      visualDensity: VisualDensity.compact,
      onSelected: (_) => onTap(),
    ),
  );
}
