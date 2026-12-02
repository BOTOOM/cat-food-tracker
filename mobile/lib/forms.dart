import 'package:flutter/material.dart';

import 'api_client.dart';
import 'models.dart';
import 'utils.dart';

Future<DateTime?> pickDateTime(BuildContext context, DateTime initial) async {
  final date = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime.now().subtract(const Duration(days: 3650)),
    lastDate: DateTime.now().add(const Duration(days: 1)),
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

Widget sheetScaffold(BuildContext context, String title, List<Widget> children) {
  return Padding(
    padding: EdgeInsets.only(
      left: 20,
      right: 20,
      top: 20,
      bottom: MediaQuery.of(context).viewInsets.bottom + 20,
    ),
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    ),
  );
}

Future<bool> showBowlMeasurementSheet(BuildContext context, ApiClient api, Cat cat) async {
  final totalController = TextEditingController();
  final notesController = TextEditingController();
  DateTime measuredAt = DateTime.now();
  bool saving = false;
  String? errorText;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setSheetState) => sheetScaffold(context, 'Pesar plato de ${cat.name}', [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
          child: Text('Plato vacío: ${formatGrams(cat.bowlWeightG)}. Ingresa el peso total que marca la báscula; la app calcula las pepas reales.'),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: totalController,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Peso total plato + comida (g)',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.scale_outlined),
          ),
        ),
        const SizedBox(height: 12),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.schedule),
          title: const Text('Hora del pesaje'),
          subtitle: Text(formatDateTime(measuredAt)),
          trailing: TextButton(
            onPressed: () async {
              final picked = await pickDateTime(context, measuredAt);
              if (picked != null) setSheetState(() => measuredAt = picked);
            },
            child: const Text('Cambiar'),
          ),
        ),
        TextField(
          controller: notesController,
          decoration: const InputDecoration(labelText: 'Nota (opcional)', border: OutlineInputBorder()),
        ),
        if (errorText != null) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.errorContainer, borderRadius: BorderRadius.circular(12)),
            child: Text(errorText!, style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer)),
          ),
          const SizedBox(height: 12),
        ],
        const SizedBox(height: 4),
        FilledButton.icon(
          onPressed: saving
              ? null
              : () async {
                  final total = double.tryParse(totalController.text.replaceAll(',', '.'));
                  if (total == null || total < 0) {
                    setSheetState(() => errorText = 'Ingresa un peso total válido');
                    return;
                  }
                  if (total < cat.bowlWeightG) {
                    setSheetState(() => errorText = 'El peso total no puede ser menor que el plato vacío (${formatGrams(cat.bowlWeightG)})');
                    return;
                  }
                  setSheetState(() => saving = true);
                  try {
                    await api.createBowlMeasurement(catId: cat.id, measuredAt: measuredAt, totalWeightG: total, notes: notesController.text.trim());
                    if (context.mounted) Navigator.of(context).pop(true);
                  } catch (error) {
                    if (context.mounted) {
                      setSheetState(() => saving = false);
                      setSheetState(() => errorText = 'No se pudo guardar: $error');
                    }
                  }
                },
          icon: const Icon(Icons.save_outlined),
          label: Text(saving ? 'Guardando...' : 'Guardar pesaje'),
        ),
      ]),
    ),
  );
  return saved ?? false;
}

Future<bool> showScheduleSheet(BuildContext context, ApiClient api, Cat cat) async {
  final portionsController = TextEditingController(text: '1');
  final gramsController = TextEditingController(text: '10');
  TimeOfDay timeOfDay = TimeOfDay.now();
  bool saving = false;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setSheetState) => sheetScaffold(context, 'Nueva hora de dispensación', [
        const Text('Configura el homólogo del comedero automático. Cada hora representa cuándo salen porciones.'),
        const SizedBox(height: 16),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.schedule),
          title: const Text('Hora'),
          subtitle: Text(timeOfDay.format(context)),
          trailing: TextButton(
            onPressed: () async {
              final picked = await showTimePicker(context: context, initialTime: timeOfDay);
              if (picked != null) setSheetState(() => timeOfDay = picked);
            },
            child: const Text('Cambiar'),
          ),
        ),
        TextField(
          controller: portionsController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Porciones que salen', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: gramsController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Gramos por porción', hintText: '10', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: saving
              ? null
              : () async {
                  final portions = int.tryParse(portionsController.text);
                  final grams = double.tryParse(gramsController.text.replaceAll(',', '.'));
                  if (portions == null || portions <= 0 || grams == null || grams <= 0) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Revisa porciones y gramos')));
                    return;
                  }
                  setSheetState(() => saving = true);
                  try {
                    final formatted = '${timeOfDay.hour.toString().padLeft(2, '0')}:${timeOfDay.minute.toString().padLeft(2, '0')}';
                    await api.createFeedingSchedule(catId: cat.id, timeOfDay: formatted, portions: portions, portionWeightG: grams);
                    if (context.mounted) Navigator.of(context).pop(true);
                  } catch (error) {
                    if (context.mounted) {
                      setSheetState(() => saving = false);
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo guardar: $error')));
                    }
                  }
                },
          icon: const Icon(Icons.save_outlined),
          label: Text(saving ? 'Guardando...' : 'Guardar horario'),
        ),
      ]),
    ),
  );
  return saved ?? false;
}

Future<bool> showPortionEventSheet(BuildContext context, ApiClient api, Cat cat) async {
  final portionsController = TextEditingController(text: '1');
  final gramsController = TextEditingController(text: '10');
  final notesController = TextEditingController();
  DateTime occurredAt = DateTime.now();
  String source = 'manual';
  bool saving = false;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setSheetState) => sheetScaffold(context, 'Registrar comida adicional', [
        const Text('Úsalo cuando agregues pepas manualmente o el comedero tenga una salida fuera de la programación.'),
        const SizedBox(height: 16),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.schedule),
          title: const Text('Hora'),
          subtitle: Text(formatDateTime(occurredAt)),
          trailing: TextButton(
            onPressed: () async {
              final picked = await pickDateTime(context, occurredAt);
              if (picked != null) setSheetState(() => occurredAt = picked);
            },
            child: const Text('Cambiar'),
          ),
        ),
        DropdownButtonFormField<String>(
          initialValue: source,
          decoration: const InputDecoration(labelText: 'Tipo', border: OutlineInputBorder()),
          items: const [
            DropdownMenuItem(value: 'manual', child: Text('Porción manual')),
            DropdownMenuItem(value: 'refill', child: Text('Relleno del plato')),
            DropdownMenuItem(value: 'adjustment', child: Text('Ajuste')),
          ],
          onChanged: (value) => setSheetState(() => source = value ?? 'manual'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: portionsController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Porciones', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: gramsController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Gramos por porción', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: notesController,
          decoration: const InputDecoration(labelText: 'Nota (opcional)', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: saving
              ? null
              : () async {
                  final portions = int.tryParse(portionsController.text);
                  final grams = double.tryParse(gramsController.text.replaceAll(',', '.'));
                  if (portions == null || portions <= 0 || grams == null || grams <= 0) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Revisa porciones y gramos')));
                    return;
                  }
                  setSheetState(() => saving = true);
                  try {
                    await api.createPortionEvent(
                      catId: cat.id,
                      occurredAt: occurredAt,
                      portions: portions,
                      portionWeightG: grams,
                      source: source,
                      notes: notesController.text.trim(),
                    );
                    if (context.mounted) Navigator.of(context).pop(true);
                  } catch (error) {
                    if (context.mounted) {
                      setSheetState(() => saving = false);
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo guardar: $error')));
                    }
                  }
                },
          icon: const Icon(Icons.save_outlined),
          label: Text(saving ? 'Guardando...' : 'Guardar registro'),
        ),
      ]),
    ),
  );
  return saved ?? false;
}

Future<bool> showCatWeightSheet(BuildContext context, ApiClient api, Cat cat) async {
  final weightController = TextEditingController();
  final notesController = TextEditingController();
  DateTime measuredAt = DateTime.now();
  bool saving = false;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setSheetState) => sheetScaffold(context, 'Pesar a ${cat.name}', [
        TextField(
          controller: weightController,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Peso del gato (kg)',
            hintText: '4.25',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.monitor_weight_outlined),
          ),
        ),
        const SizedBox(height: 12),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.schedule),
          title: const Text('Hora del pesaje'),
          subtitle: Text(formatDateTime(measuredAt)),
          trailing: TextButton(
            onPressed: () async {
              final picked = await pickDateTime(context, measuredAt);
              if (picked != null) setSheetState(() => measuredAt = picked);
            },
            child: const Text('Cambiar'),
          ),
        ),
        TextField(
          controller: notesController,
          decoration: const InputDecoration(labelText: 'Nota (opcional)', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: saving
              ? null
              : () async {
                  final kg = double.tryParse(weightController.text.replaceAll(',', '.'));
                  if (kg == null || kg <= 0) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ingresa un peso válido en kg')));
                    return;
                  }
                  setSheetState(() => saving = true);
                  try {
                    await api.createCatWeight(catId: cat.id, measuredAt: measuredAt, weightG: kg * 1000, notes: notesController.text.trim());
                    if (context.mounted) Navigator.of(context).pop(true);
                  } catch (error) {
                    if (context.mounted) {
                      setSheetState(() => saving = false);
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo guardar: $error')));
                    }
                  }
                },
          icon: const Icon(Icons.save_outlined),
          label: Text(saving ? 'Guardando...' : 'Guardar peso'),
        ),
      ]),
    ),
  );
  return saved ?? false;
}

Future<bool> showIncidentSheet(BuildContext context, ApiClient api, Cat cat) async {
  final titleController = TextEditingController();
  final notesController = TextEditingController();
  DateTime occurredAt = DateTime.now();
  String type = 'vomit';
  bool saving = false;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setSheetState) => sheetScaffold(context, 'Nueva novedad de ${cat.name}', [
        DropdownButtonFormField<String>(
          initialValue: type,
          decoration: const InputDecoration(labelText: 'Tipo de novedad', border: OutlineInputBorder()),
          items: const [
            DropdownMenuItem(value: 'vomit', child: Text('Vómito')),
            DropdownMenuItem(value: 'health', child: Text('Salud')),
            DropdownMenuItem(value: 'appetite', child: Text('Apetito')),
            DropdownMenuItem(value: 'behavior', child: Text('Comportamiento')),
            DropdownMenuItem(value: 'other', child: Text('Otro')),
          ],
          onChanged: (value) => setSheetState(() => type = value ?? 'other'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: titleController,
          decoration: const InputDecoration(labelText: 'Título', hintText: 'Se vomitó', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.schedule),
          title: const Text('Cuándo ocurrió'),
          subtitle: Text(formatDateTime(occurredAt)),
          trailing: TextButton(
            onPressed: () async {
              final picked = await pickDateTime(context, occurredAt);
              if (picked != null) setSheetState(() => occurredAt = picked);
            },
            child: const Text('Cambiar'),
          ),
        ),
        TextField(
          controller: notesController,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Detalle adicional (opcional)', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: saving
              ? null
              : () async {
                  if (titleController.text.trim().isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Escribe un título')));
                    return;
                  }
                  setSheetState(() => saving = true);
                  try {
                    await api.createIncident(
                      catId: cat.id,
                      occurredAt: occurredAt,
                      type: type,
                      title: titleController.text.trim(),
                      notes: notesController.text.trim(),
                    );
                    if (context.mounted) Navigator.of(context).pop(true);
                  } catch (error) {
                    if (context.mounted) {
                      setSheetState(() => saving = false);
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo guardar: $error')));
                    }
                  }
                },
          icon: const Icon(Icons.save_outlined),
          label: Text(saving ? 'Guardando...' : 'Guardar novedad'),
        ),
      ]),
    ),
  );
  return saved ?? false;
}
