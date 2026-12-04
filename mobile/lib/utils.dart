import 'package:intl/intl.dart';

import 'models.dart';

final dateTimeFormat = DateFormat('dd/MM/yyyy HH:mm');
final dateFormat = DateFormat('dd/MM/yyyy');
final timeFormat = DateFormat('HH:mm');

String formatDateTime(DateTime value) => dateTimeFormat.format(value.toLocal());
String formatDate(DateTime value) => dateFormat.format(value.toLocal());
String formatGrams(double value) =>
    '${value.toStringAsFixed(value.truncateToDouble() == value ? 0 : 1)} g';
String formatKgFromGrams(double value) =>
    '${(value / 1000).toStringAsFixed(2)} kg';

String sexLabel(String sex) {
  switch (sex) {
    case 'female':
      return 'Hembra';
    case 'male':
      return 'Macho';
    default:
      return 'Sin especificar';
  }
}

String healthCategoryLabel(String category) {
  switch (category) {
    case 'vaccine':
      return 'Vacunas';
    case 'surgery':
      return 'Cirugías';
    case 'medication':
      return 'Medicamentos';
    case 'deworming':
      return 'Desparasitación';
    default:
      return category;
  }
}

String incidentTypeLabel(String type) {
  switch (type) {
    case 'vomit':
      return 'Vómito';
    case 'health':
      return 'Salud';
    case 'behavior':
      return 'Cambio de comportamiento';
    case 'bathroom':
      return 'Baño';
    case 'appetite':
      return 'Apetito';
    case 'sleep':
      return 'Dormir';
    case 'symptom':
      return 'Otro síntoma';
    case 'food':
      return 'Comida';
    default:
      return 'Otro';
  }
}

bool hasDailyEstimate(CatSummary summary) => summary.coverageHours >= 19.2;

String averageConsumptionLabel(CatSummary summary) {
  if (!hasDailyEstimate(summary)) return 'Sin datos';
  return formatGrams(summary.averageDailyConsumptionG);
}

String projectedFoodLabel(CatSummary summary) {
  final projected = summary.projectedFoodWeightTomorrowG;
  if (projected == null) return 'Sin datos';
  if (projected < 0) return '0 g · faltan ${formatGrams(projected.abs())}';
  return formatGrams(projected);
}
