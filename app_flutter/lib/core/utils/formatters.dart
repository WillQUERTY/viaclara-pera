String formatCop(int? cents) {
  if (cents == null) return 'N/D';
  final neg = cents < 0;
  final abs = neg ? -cents : cents;
  final pesos = abs ~/ 100;
  final rem = abs % 100;
  final grouped = pesos.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]}.',
  );
  final dec = rem == 0 ? '' : ',${rem.toString().padLeft(2, '0')}';
  return '${neg ? '-' : ''}\$ $grouped$dec';
}

String formatCopCompact(double? pesos) {
  if (pesos == null) return 'N/D';
  if (pesos >= 1000) {
    final k = pesos / 1000.0;
    final txt = k == k.roundToDouble()
        ? k.toStringAsFixed(0)
        : k.toStringAsFixed(1).replaceAll('.', ',');
    return '\$$txt k';
  }
  return '\$${pesos.toStringAsFixed(0)}';
}

String formatCopDouble(double? pesos) {
  if (pesos == null) return 'N/D';
  return formatCop((pesos * 100).round());
}

String formatKm(int metres) =>
    '${(metres / 1000.0).toStringAsFixed(1).replaceAll('.', ',')} km';

String formatDuration(int? seconds) {
  if (seconds == null) return 'N/D';
  final mins = (seconds / 60).round();
  final h = mins ~/ 60;
  final m = mins % 60;
  if (h == 0) return '$m min';
  return '$h h $m min';
}

int? parseScaledDecimal(String raw, int digits, int low, int high) {
  final parts = raw.trim().replaceAll(',', '.').split('.');
  if (parts.length > 2 ||
      parts.any((p) => !RegExp(r'^[0-9]+$').hasMatch(p)) ||
      (parts.length == 2 && parts.last.length > digits)) {
    return null;
  }
  final value = int.tryParse(
    parts.first + (parts.length == 2 ? parts.last : '').padRight(digits, '0'),
  );
  return value != null && value >= low && value <= high ? value : null;
}

String foldAccents(String s) => s
    .toLowerCase()
    .replaceAll('á', 'a')
    .replaceAll('é', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll('ú', 'u')
    .replaceAll('ü', 'u')
    .replaceAll('ñ', 'n');

String criterionLabel(String key) {
  switch (key) {
    case 'distance':
      return 'Más corta';
    case 'time':
      return 'Más rápida';
    case 'total_cost':
      return 'Más económica';
    case 'fuel':
      return 'Menor gasolina';
    case 'tolls':
      return 'Menos peajes';
    default:
      return key;
  }
}

String vehicleCategoryShort(String cat) {
  switch (cat) {
    case 'I':
      return 'Auto';
    case 'II':
      return 'Bus / 2E';
    case 'III':
      return '3–4 Ejes';
    case 'IV':
      return '5 Ejes';
    case 'V':
      return '6+ Ejes';
    default:
      return 'Cat. $cat';
  }
}

String vehicleCategoryFull(String cat) {
  switch (cat) {
    case 'I':
      return 'Automóvil / Campero (Cat. I)';
    case 'II':
      return 'Bus / Camión 2 ejes (Cat. II)';
    case 'III':
      return 'Camión 3 y 4 ejes (Cat. III)';
    case 'IV':
      return 'Camión 5 ejes (Cat. IV)';
    case 'V':
      return 'Tractocamión 6+ ejes (Cat. V)';
    default:
      return 'Categoría $cat';
  }
}

String statusLabel(String status) {
  switch (status) {
    case 'ok':
      return 'Cobertura completa';
    case 'partial':
      return 'Datos parciales';
    case 'no_route':
      return 'Sin ruta terrestre';
    case 'insufficient_data':
      return 'Datos insuficientes';
    case 'unsupported_cost_rule':
      return 'Regla especial no soportada';
    default:
      return status;
  }
}
