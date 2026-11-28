import 'package:flutter/material.dart';

import '../../../core/theme/pera_theme.dart';
import '../../../core/utils/formatters.dart';

typedef VehicleProfileResult = ({
  int effMPerL,
  int priceCentPerL,
  String category,
});

class VehicleProfileSheet extends StatefulWidget {
  final int initialEffMPerL;
  final int initialPriceCentPerL;
  final String initialCategory;

  const VehicleProfileSheet({
    super.key,
    required this.initialEffMPerL,
    required this.initialPriceCentPerL,
    required this.initialCategory,
  });

  @override
  State<VehicleProfileSheet> createState() => _VehicleProfileSheetState();
}

class _VehicleProfileSheetState extends State<VehicleProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _effCtrl;
  late final TextEditingController _priceCtrl;
  late String _category;

  @override
  void initState() {
    super.initState();
    _effCtrl = TextEditingController(
      text: (widget.initialEffMPerL / 1000.0)
          .toStringAsFixed(widget.initialEffMPerL % 1000 == 0 ? 0 : 1)
          .replaceAll('.', ','),
    );
    _priceCtrl = TextEditingController(
      text: (widget.initialPriceCentPerL / 100.0).toStringAsFixed(0),
    );
    _category = widget.initialCategory;
  }

  @override
  void dispose() {
    _effCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          18,
          18,
          18,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Perfil del vehículo y combustible',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: PeraColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'C++ calcula combustible por arista con redondeo entero exacto al centavo.',
                style: TextStyle(fontSize: 12, color: PeraColors.inkSoft),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _effCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Rendimiento (km/L)',
                        hintText: '12,5',
                      ),
                      validator: (v) =>
                          parseScaledDecimal(v ?? '', 3, 100, 1000000) == null
                          ? '0,1 a 1000'
                          : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _priceCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Precio (COP/L)',
                        hintText: '4000',
                      ),
                      validator: (v) =>
                          parseScaledDecimal(v ?? '', 2, 1, 10000000) == null
                          ? '0,01 a 100000'
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'Categoría tarifaria de peaje',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: PeraColors.inkSoft,
                ),
              ),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'I', label: Text('I')),
                  ButtonSegment(value: 'II', label: Text('II')),
                  ButtonSegment(value: 'III', label: Text('III')),
                  ButtonSegment(value: 'IV', label: Text('IV')),
                  ButtonSegment(value: 'V', label: Text('V')),
                ],
                selected: {_category},
                onSelectionChanged: (s) => setState(() => _category = s.first),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () {
                  if (!_formKey.currentState!.validate()) return;
                  final e = parseScaledDecimal(_effCtrl.text, 3, 100, 1000000);
                  final p = parseScaledDecimal(_priceCtrl.text, 2, 1, 10000000);
                  if (e == null || p == null) return;
                  Navigator.pop<VehicleProfileResult>(context, (
                    effMPerL: e,
                    priceCentPerL: p,
                    category: _category,
                  ));
                },
                icon: const Icon(Icons.check_rounded),
                label: const Text('Aplicar y recalcular'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
