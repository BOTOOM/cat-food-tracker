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
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(initial),
  );
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

String editableNumber(double value) {
  if (value == value.roundToDouble()) return value.toStringAsFixed(0);
  return value.toString();
}

TimeOfDay parseTimeOfDayInput(String value) {
  final parts = value.split(':');
  return TimeOfDay(
    hour: int.tryParse(parts.isNotEmpty ? parts[0] : '') ?? 0,
    minute: int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0,
  );
}

DateTime? mostRecentScheduledTime(
  List<FeedingSchedule> schedules,
  DateTime now,
) {
  DateTime? latest;
  for (final schedule in schedules) {
    if (!schedule.active) continue;
    final time = parseTimeOfDayInput(schedule.timeOfDay);
    var candidate = DateTime(
      now.year,
      now.month,
      now.day,
      time.hour,
      time.minute,
    );
    if (candidate.isAfter(now)) {
      candidate = DateTime(
        now.year,
        now.month,
        now.day - 1,
        time.hour,
        time.minute,
      );
    }
    if (latest == null || candidate.isAfter(latest)) latest = candidate;
  }
  return latest;
}

bool scheduleVersionAppliesAt(
  FeedingScheduleVersion version,
  DateTime instant,
) {
  return version.active &&
      !version.effectiveFrom.isAfter(instant) &&
      (version.effectiveTo == null || instant.isBefore(version.effectiveTo!));
}

DateTime? mostRecentVersionedScheduledTime(
  List<FeedingScheduleVersion> versions,
  DateTime now,
) {
  DateTime? latest;
  for (final version in versions) {
    final time = parseTimeOfDayInput(version.timeOfDay);
    for (var daysAgo = 0; daysAgo < 8; daysAgo++) {
      final day = DateTime(now.year, now.month, now.day - daysAgo);
      final candidate = DateTime(
        day.year,
        day.month,
        day.day,
        time.hour,
        time.minute,
      );
      if (candidate.isAfter(now) ||
          !scheduleVersionAppliesAt(version, candidate)) {
        continue;
      }
      if (latest == null || candidate.isAfter(latest)) latest = candidate;
      break;
    }
  }
  return latest;
}

Widget sheetScaffold(
  BuildContext context,
  String title,
  List<Widget> children,
) {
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

Future<bool> showBowlMeasurementSheet(
  BuildContext context,
  ApiClient api,
  Cat cat, {
  BowlMeasurement? measurement,
}) async {
  final editing = measurement != null;
  final totalController = TextEditingController(
    text: measurement == null ? '' : editableNumber(measurement.totalWeightG),
  );
  final notesController = TextEditingController(text: measurement?.notes ?? '');
  DateTime measuredAt = measurement?.measuredAt.toLocal() ?? DateTime.now();
  final emptyBowlWeight = measurement?.emptyBowlWeightG ?? cat.bowlWeightG;
  bool saving = false;
  String? errorText;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setSheetState) => sheetScaffold(
        context,
        editing ? 'Editar pesaje de ${cat.name}' : 'Pesar plato de ${cat.name}',
        [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Plato vacío: ${formatGrams(emptyBowlWeight)}. Ingresa el peso total que marca la báscula; la app calcula las pepas reales.',
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: totalController,
            autofocus: !editing,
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
            decoration: const InputDecoration(
              labelText: 'Nota (opcional)',
              border: OutlineInputBorder(),
            ),
          ),
          if (errorText != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                errorText!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: saving
                ? null
                : () async {
                    final total = double.tryParse(
                      totalController.text.replaceAll(',', '.'),
                    );
                    if (total == null || total < 0) {
                      setSheetState(
                        () => errorText = 'Ingresa un peso total válido',
                      );
                      return;
                    }
                    if (total < emptyBowlWeight) {
                      setSheetState(
                        () => errorText =
                            'El peso total no puede ser menor que el plato vacío (${formatGrams(emptyBowlWeight)})',
                      );
                      return;
                    }
                    setSheetState(() => saving = true);
                    try {
                      if (editing) {
                        await api.updateBowlMeasurement(
                          id: measurement.id,
                          measuredAt: measuredAt,
                          totalWeightG: total,
                          notes: notesController.text.trim(),
                        );
                      } else {
                        await api.createBowlMeasurement(
                          catId: cat.id,
                          measuredAt: measuredAt,
                          totalWeightG: total,
                          notes: notesController.text.trim(),
                        );
                      }
                      if (context.mounted) Navigator.of(context).pop(true);
                    } catch (error) {
                      if (context.mounted) {
                        setSheetState(() => saving = false);
                        setSheetState(
                          () => errorText = 'No se pudo guardar: $error',
                        );
                      }
                    }
                  },
            icon: const Icon(Icons.save_outlined),
            label: Text(
              saving
                  ? 'Guardando...'
                  : editing
                  ? 'Guardar cambios'
                  : 'Guardar pesaje',
            ),
          ),
        ],
      ),
    ),
  );
  return saved ?? false;
}

Future<bool> showWetFoodEntrySheet(
  BuildContext context,
  ApiClient api,
  Cat cat,
  List<WetFoodDish> dishes, {
  WetFoodEntry? entry,
}) async {
  final editing = entry != null;
  final availableDishes = [...dishes];
  void ensureOriginalDishAvailable() {
    if (entry != null &&
        !availableDishes.any((dish) => dish.id == entry.dishId)) {
      availableDishes.add(
        WetFoodDish(
          id: entry.dishId,
          name: entry.dishName,
          emptyWeightG: entry.emptyWeightG,
          active: false,
        ),
      );
    }
  }

  ensureOriginalDishAvailable();
  final totalController = TextEditingController(
    text: entry == null ? '' : editableNumber(entry.totalWeightG),
  );
  final notesController = TextEditingController(text: entry?.notes ?? '');
  DateTime measuredAt = entry?.measuredAt.toLocal() ?? DateTime.now();
  int? selectedDishId =
      entry?.dishId ?? (dishes.isEmpty ? null : dishes.first.id);
  bool saving = false;
  String? errorText;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setSheetState) {
        final selectedDish = availableDishes
            .where((dish) => dish.id == selectedDishId)
            .firstOrNull;
        final total = double.tryParse(
          totalController.text.replaceAll(',', '.'),
        );
        final wetWeight = selectedDish == null || total == null
            ? null
            : total - selectedDish.emptyWeightG;
        return sheetScaffold(
          context,
          editing ? 'Editar comida húmeda' : 'Registrar comida húmeda',
          [
            DropdownButtonFormField<int>(
              initialValue: selectedDishId,
              decoration: const InputDecoration(
                labelText: 'Plato usado',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.dinner_dining_outlined),
              ),
              items: [
                for (final dish in availableDishes)
                  DropdownMenuItem(
                    value: dish.id,
                    child: Text(
                      '${dish.name}${dish.active ? '' : ' (eliminado)'} · vacío ${formatGrams(dish.emptyWeightG)}',
                    ),
                  ),
              ],
              onChanged: saving
                  ? null
                  : (value) => setSheetState(() => selectedDishId = value),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: saving
                    ? null
                    : () async {
                        await showWetFoodDishManager(context, api);
                        try {
                          final refreshedDishes = await api.listWetFoodDishes(
                            includeInactive: true,
                          );
                          if (!context.mounted) return;
                          setSheetState(() {
                            availableDishes
                              ..clear()
                              ..addAll(
                                refreshedDishes.where(
                                  (dish) =>
                                      dish.active || dish.id == entry?.dishId,
                                ),
                              );
                            ensureOriginalDishAvailable();
                            if (selectedDishId != null &&
                                !availableDishes.any(
                                  (dish) => dish.id == selectedDishId,
                                )) {
                              selectedDishId = null;
                            }
                          });
                        } catch (error) {
                          if (!context.mounted) return;
                          setSheetState(
                            () => errorText =
                                'No se pudieron actualizar los platos: $error',
                          );
                        }
                      },
                icon: const Icon(Icons.dinner_dining_outlined, size: 18),
                label: const Text('Crear o editar platos'),
              ),
            ),
            const SizedBox(height: 4),
            TextField(
              controller: totalController,
              autofocus: !editing,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setSheetState(() {}),
              decoration: const InputDecoration(
                labelText: 'Peso total plato + comida húmeda (g)',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.scale_outlined),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                wetWeight == null
                    ? 'La app calculará la comida húmeda restando el plato vacío.'
                    : wetWeight < 0
                    ? 'Faltan ${formatGrams(wetWeight.abs())} para llegar al peso del plato.'
                    : 'Comida húmeda calculada: ${formatGrams(wetWeight)}',
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule),
              title: const Text('Hora en que se sirvió'),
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
              decoration: const InputDecoration(
                labelText: 'Nota (opcional)',
                border: OutlineInputBorder(),
              ),
            ),
            if (errorText != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  errorText!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onErrorContainer,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: saving
                  ? null
                  : () async {
                      final dish = availableDishes
                          .where((item) => item.id == selectedDishId)
                          .firstOrNull;
                      final totalValue = double.tryParse(
                        totalController.text.replaceAll(',', '.'),
                      );
                      if (dish == null) {
                        setSheetState(() => errorText = 'Selecciona un plato');
                        return;
                      }
                      if (totalValue == null || totalValue < 0) {
                        setSheetState(
                          () => errorText = 'Ingresa un peso total válido',
                        );
                        return;
                      }
                      if (totalValue < dish.emptyWeightG) {
                        setSheetState(
                          () => errorText =
                              'El total no puede ser menor que el plato vacío (${formatGrams(dish.emptyWeightG)})',
                        );
                        return;
                      }
                      setSheetState(() => saving = true);
                      try {
                        if (editing) {
                          await api.updateWetFoodEntry(
                            id: entry.id,
                            dishId: dish.id,
                            measuredAt: measuredAt,
                            totalWeightG: totalValue,
                            notes: notesController.text.trim(),
                          );
                        } else {
                          await api.createWetFoodEntry(
                            catId: cat.id,
                            dishId: dish.id,
                            measuredAt: measuredAt,
                            totalWeightG: totalValue,
                            notes: notesController.text.trim(),
                          );
                        }
                        if (context.mounted) Navigator.of(context).pop(true);
                      } catch (error) {
                        if (context.mounted) {
                          setSheetState(() => saving = false);
                          setSheetState(
                            () => errorText = 'No se pudo guardar: $error',
                          );
                        }
                      }
                    },
              icon: const Icon(Icons.save_outlined),
              label: Text(
                saving
                    ? 'Guardando...'
                    : editing
                    ? 'Guardar cambios'
                    : 'Guardar comida húmeda',
              ),
            ),
          ],
        );
      },
    ),
  );
  return saved ?? false;
}

Future<bool> showWetFoodDishSheet(
  BuildContext context,
  ApiClient api, {
  WetFoodDish? dish,
}) async {
  final editing = dish != null;
  final nameController = TextEditingController(text: dish?.name ?? '');
  final weightController = TextEditingController(
    text: dish == null ? '' : editableNumber(dish.emptyWeightG),
  );
  bool saving = false;
  String? errorText;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setSheetState) => sheetScaffold(
        context,
        editing ? 'Editar plato' : 'Agregar plato',
        [
          TextField(
            controller: nameController,
            autofocus: !editing,
            decoration: const InputDecoration(
              labelText: 'Nombre del plato',
              hintText: 'Ejemplo: vidrio azul, cerámica blanca',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: weightController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Peso del plato vacío (g)',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.scale_outlined),
            ),
          ),
          if (errorText != null) ...[
            const SizedBox(height: 12),
            Text(
              errorText!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: saving
                ? null
                : () async {
                    final name = nameController.text.trim();
                    final weight = double.tryParse(
                      weightController.text.replaceAll(',', '.'),
                    );
                    if (name.isEmpty) {
                      setSheetState(() => errorText = 'Ingresa el nombre');
                      return;
                    }
                    if (weight == null || weight < 0) {
                      setSheetState(
                        () => errorText = 'Ingresa un peso vacío válido',
                      );
                      return;
                    }
                    setSheetState(() => saving = true);
                    try {
                      if (editing) {
                        await api.updateWetFoodDish(
                          id: dish.id,
                          name: name,
                          emptyWeightG: weight,
                        );
                      } else {
                        await api.createWetFoodDish(
                          name: name,
                          emptyWeightG: weight,
                        );
                      }
                      if (context.mounted) Navigator.of(context).pop(true);
                    } catch (error) {
                      if (context.mounted) {
                        setSheetState(() => saving = false);
                        setSheetState(
                          () => errorText = 'No se pudo guardar: $error',
                        );
                      }
                    }
                  },
            icon: const Icon(Icons.save_outlined),
            label: Text(saving ? 'Guardando...' : 'Guardar plato'),
          ),
        ],
      ),
    ),
  );
  return saved ?? false;
}

Future<void> showWetFoodDishManager(BuildContext context, ApiClient api) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _WetFoodDishManager(api: api),
  );
}

class _WetFoodDishManager extends StatefulWidget {
  final ApiClient api;

  const _WetFoodDishManager({required this.api});

  @override
  State<_WetFoodDishManager> createState() => _WetFoodDishManagerState();
}

class _WetFoodDishManagerState extends State<_WetFoodDishManager> {
  late Future<List<WetFoodDish>> _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _future = widget.api.listWetFoodDishes();
    });
  }

  Future<void> _deleteDish(WetFoodDish dish) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar plato'),
        content: Text(
          '¿Eliminar "${dish.name}"? Los registros históricos conservarán sus datos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.api.deleteWetFoodDish(dish.id);
      _reload();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('No se pudo eliminar: $error')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 8,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * .72,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Platos de comida húmeda',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Agregar plato',
                  onPressed: () async {
                    if (await showWetFoodDishSheet(context, widget.api)) {
                      _reload();
                    }
                  },
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Flexible(
              child: FutureBuilder<List<WetFoodDish>>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(child: Text(snapshot.error.toString()));
                  }
                  final dishes = snapshot.data ?? [];
                  if (dishes.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Todavía no hay platos registrados.'),
                    );
                  }
                  return ListView.builder(
                    shrinkWrap: true,
                    itemCount: dishes.length,
                    itemBuilder: (context, index) {
                      final dish = dishes[index];
                      return Card(
                        child: ListTile(
                          leading: const Icon(Icons.dinner_dining_outlined),
                          title: Text(dish.name),
                          subtitle: Text(
                            'Vacío: ${formatGrams(dish.emptyWeightG)}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Editar',
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () async {
                                  if (await showWetFoodDishSheet(
                                    context,
                                    widget.api,
                                    dish: dish,
                                  )) {
                                    _reload();
                                  }
                                },
                              ),
                              IconButton(
                                tooltip: 'Eliminar',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => _deleteDish(dish),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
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

Future<bool> showScheduleSheet(
  BuildContext context,
  ApiClient api,
  Cat cat, {
  FeedingSchedule? schedule,
}) async {
  final editing = schedule != null;
  final portionsController = TextEditingController(
    text: schedule == null ? '1' : schedule.portions.toString(),
  );
  final gramsController = TextEditingController(
    text: schedule == null ? '10' : editableNumber(schedule.portionWeightG),
  );
  TimeOfDay timeOfDay = schedule == null
      ? TimeOfDay.now()
      : parseTimeOfDayInput(schedule.timeOfDay);
  bool saving = false;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setSheetState) => sheetScaffold(
        context,
        editing ? 'Editar hora de dispensación' : 'Nueva hora de dispensación',
        [
          const Text(
            'Configura el homólogo del comedero automático. Cada hora representa cuándo salen porciones.',
          ),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.schedule),
            title: const Text('Hora'),
            subtitle: Text(timeOfDay.format(context)),
            trailing: TextButton(
              onPressed: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: timeOfDay,
                );
                if (picked != null) setSheetState(() => timeOfDay = picked);
              },
              child: const Text('Cambiar'),
            ),
          ),
          TextField(
            controller: portionsController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Porciones que salen',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: gramsController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Gramos por porción',
              hintText: '10',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: saving
                ? null
                : () async {
                    final portions = int.tryParse(portionsController.text);
                    final grams = double.tryParse(
                      gramsController.text.replaceAll(',', '.'),
                    );
                    if (portions == null ||
                        portions <= 0 ||
                        grams == null ||
                        grams <= 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Revisa porciones y gramos'),
                        ),
                      );
                      return;
                    }
                    setSheetState(() => saving = true);
                    try {
                      final formatted =
                          '${timeOfDay.hour.toString().padLeft(2, '0')}:${timeOfDay.minute.toString().padLeft(2, '0')}';
                      if (editing) {
                        await api.updateFeedingSchedule(
                          id: schedule.id,
                          timeOfDay: formatted,
                          portions: portions,
                          portionWeightG: grams,
                          active: schedule.active,
                        );
                      } else {
                        await api.createFeedingSchedule(
                          catId: cat.id,
                          timeOfDay: formatted,
                          portions: portions,
                          portionWeightG: grams,
                        );
                      }
                      if (context.mounted) Navigator.of(context).pop(true);
                    } catch (error) {
                      if (context.mounted) {
                        setSheetState(() => saving = false);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('No se pudo guardar: $error')),
                        );
                      }
                    }
                  },
            icon: const Icon(Icons.save_outlined),
            label: Text(
              saving
                  ? 'Guardando...'
                  : editing
                  ? 'Guardar cambios'
                  : 'Guardar horario',
            ),
          ),
        ],
      ),
    ),
  );
  return saved ?? false;
}

Future<bool> showPortionEventSheet(
  BuildContext context,
  ApiClient api,
  Cat cat, {
  PortionEvent? event,
  List<FeedingSchedule> schedules = const [],
  List<FeedingScheduleVersion> scheduleVersions = const [],
}) async {
  final editing = event != null;
  final portionsController = TextEditingController(
    text: event == null
        ? '1'
        : event.source == 'missed'
        ? event.portions.abs().toString()
        : event.portions.toString(),
  );
  final gramsController = TextEditingController(
    text: event == null ? '10' : editableNumber(event.portionWeightG),
  );
  final notesController = TextEditingController(text: event?.notes ?? '');
  DateTime occurredAt = event?.occurredAt.toLocal() ?? DateTime.now();
  String source = event?.source ?? 'manual';
  bool timeChanged = false;
  bool saving = false;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setSheetState) {
        final missed = source == 'missed';
        return sheetScaffold(
          context,
          editing ? 'Editar registro de comida' : 'Registrar comida o falla',
          [
            Text(
              missed
                  ? 'Marca una salida programada que no dispensó comida. Usa la hora programada que falló; el cálculo descontará esas porciones esperadas.'
                  : 'Úsalo cuando agregues pepas manualmente, rellenes el plato o el comedero tenga una salida fuera de la programación.',
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule),
              title: Text(missed ? 'Hora programada que falló' : 'Hora'),
              subtitle: Text(formatDateTime(occurredAt)),
              trailing: TextButton(
                onPressed: () async {
                  final picked = await pickDateTime(context, occurredAt);
                  if (picked != null) {
                    setSheetState(() {
                      occurredAt = picked;
                      timeChanged = true;
                    });
                  }
                },
                child: const Text('Cambiar'),
              ),
            ),
            DropdownButtonFormField<String>(
              initialValue: source,
              decoration: const InputDecoration(
                labelText: 'Tipo',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'manual',
                  child: Text('Porción manual'),
                ),
                DropdownMenuItem(
                  value: 'refill',
                  child: Text('Relleno del plato'),
                ),
                DropdownMenuItem(value: 'adjustment', child: Text('Ajuste')),
                DropdownMenuItem(
                  value: 'missed',
                  child: Text('No salió comida del comedero'),
                ),
              ],
              onChanged: (value) => setSheetState(() {
                source = value ?? 'manual';
                if (!editing && !timeChanged) {
                  if (source == 'missed') {
                    occurredAt =
                        mostRecentVersionedScheduledTime(
                          scheduleVersions,
                          DateTime.now(),
                        ) ??
                        mostRecentScheduledTime(schedules, DateTime.now()) ??
                        occurredAt;
                  } else {
                    occurredAt = DateTime.now();
                  }
                }
              }),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: portionsController,
              keyboardType: const TextInputType.numberWithOptions(signed: true),
              decoration: InputDecoration(
                labelText: missed
                    ? 'Porciones esperadas que no salieron'
                    : 'Porciones',
                helperText: missed
                    ? null
                    : 'Ejemplo: -1 porción × 10 g corrige 10 g contados de más',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: gramsController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Gramos por porción',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: notesController,
              decoration: const InputDecoration(
                labelText: 'Nota (opcional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: saving
                  ? null
                  : () async {
                      final portions = int.tryParse(portionsController.text);
                      final grams = double.tryParse(
                        gramsController.text.replaceAll(',', '.'),
                      );
                      if (portions == null ||
                          portions == 0 ||
                          (missed && portions < 0) ||
                          grams == null ||
                          grams <= 0) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Revisa porciones y gramos'),
                          ),
                        );
                        return;
                      }
                      setSheetState(() => saving = true);
                      try {
                        final signedPortions = missed ? -portions : portions;
                        if (editing) {
                          await api.updatePortionEvent(
                            id: event.id,
                            occurredAt: occurredAt,
                            portions: signedPortions,
                            portionWeightG: grams,
                            source: source,
                            notes: notesController.text.trim(),
                          );
                        } else {
                          await api.createPortionEvent(
                            catId: cat.id,
                            occurredAt: occurredAt,
                            portions: signedPortions,
                            portionWeightG: grams,
                            source: source,
                            notes: notesController.text.trim(),
                          );
                        }
                        if (context.mounted) Navigator.of(context).pop(true);
                      } catch (error) {
                        if (context.mounted) {
                          setSheetState(() => saving = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('No se pudo guardar: $error'),
                            ),
                          );
                        }
                      }
                    },
              icon: const Icon(Icons.save_outlined),
              label: Text(
                saving
                    ? 'Guardando...'
                    : editing
                    ? 'Guardar cambios'
                    : 'Guardar registro',
              ),
            ),
          ],
        );
      },
    ),
  );
  return saved ?? false;
}

Future<bool> showCatWeightSheet(
  BuildContext context,
  ApiClient api,
  Cat cat, {
  CatWeight? weight,
}) async {
  final editing = weight != null;
  final weightController = TextEditingController(
    text: weight == null ? '' : editableNumber(weight.weightG / 1000),
  );
  final notesController = TextEditingController(text: weight?.notes ?? '');
  DateTime measuredAt = weight?.measuredAt.toLocal() ?? DateTime.now();
  bool saving = false;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setSheetState) => sheetScaffold(
        context,
        editing ? 'Editar peso de ${cat.name}' : 'Pesar a ${cat.name}',
        [
          TextField(
            controller: weightController,
            autofocus: !editing,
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
            decoration: const InputDecoration(
              labelText: 'Nota (opcional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: saving
                ? null
                : () async {
                    final kg = double.tryParse(
                      weightController.text.replaceAll(',', '.'),
                    );
                    if (kg == null || kg <= 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Ingresa un peso válido en kg'),
                        ),
                      );
                      return;
                    }
                    setSheetState(() => saving = true);
                    try {
                      if (editing) {
                        await api.updateCatWeight(
                          id: weight.id,
                          measuredAt: measuredAt,
                          weightG: kg * 1000,
                          notes: notesController.text.trim(),
                        );
                      } else {
                        await api.createCatWeight(
                          catId: cat.id,
                          measuredAt: measuredAt,
                          weightG: kg * 1000,
                          notes: notesController.text.trim(),
                        );
                      }
                      if (context.mounted) Navigator.of(context).pop(true);
                    } catch (error) {
                      if (context.mounted) {
                        setSheetState(() => saving = false);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('No se pudo guardar: $error')),
                        );
                      }
                    }
                  },
            icon: const Icon(Icons.save_outlined),
            label: Text(
              saving
                  ? 'Guardando...'
                  : editing
                  ? 'Guardar cambios'
                  : 'Guardar peso',
            ),
          ),
        ],
      ),
    ),
  );
  return saved ?? false;
}

Future<DateTime?> pickDate(
  BuildContext context,
  DateTime initial, {
  bool allowFuture = false,
}) {
  final now = DateTime.now();
  return showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(now.year - 10, 1, 1),
    lastDate: allowFuture
        ? DateTime(now.year + 10, 12, 31)
        : DateTime(now.year, now.month, now.day + 1),
  );
}

String healthRecordNameHint(String category) {
  switch (category) {
    case 'vaccine':
      return 'Triple Felina, rabia...';
    case 'surgery':
      return 'Esterilización, cirugía...';
    case 'medication':
      return 'Antibiótico, antinflamatorio...';
    case 'deworming':
      return 'Desparasitante interno/externo';
    default:
      return '';
  }
}

String healthOccurredLabel(String category) {
  switch (category) {
    case 'vaccine':
      return 'Fecha de aplicación';
    case 'surgery':
      return 'Fecha de cirugía';
    case 'medication':
      return 'Fecha de inicio';
    case 'deworming':
      return 'Fecha de desparasitación';
    default:
      return 'Fecha';
  }
}

String healthNextDueLabel(String category) {
  switch (category) {
    case 'vaccine':
      return 'Próxima dosis (opcional)';
    case 'medication':
      return 'Final o próximo control (opcional)';
    case 'deworming':
      return 'Próxima desparasitación (opcional)';
    default:
      return 'Próxima fecha (opcional)';
  }
}

Future<bool> showHealthRecordSheet(
  BuildContext context,
  ApiClient api,
  Cat cat, {
  required String category,
  HealthRecord? record,
}) async {
  final editing = record != null;
  final nameController = TextEditingController(text: record?.name ?? '');
  final dosageController = TextEditingController(text: record?.dosage ?? '');
  final frequencyController = TextEditingController(
    text: record?.frequency ?? '',
  );
  final notesController = TextEditingController(text: record?.notes ?? '');
  final now = DateTime.now();
  DateTime occurredOn =
      record?.occurredOn ?? DateTime(now.year, now.month, now.day);
  DateTime? nextDueOn = record?.nextDueOn;
  bool saving = false;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setSheetState) {
        final isMedication = category == 'medication';
        final showDosage = isMedication || category == 'deworming';
        final showNextDue = category != 'surgery';
        return sheetScaffold(
          context,
          editing
              ? 'Editar ${healthCategoryLabel(category).toLowerCase()}'
              : 'Agregar ${healthCategoryLabel(category).toLowerCase()}',
          [
            TextField(
              controller: nameController,
              decoration: InputDecoration(
                labelText: 'Nombre',
                hintText: healthRecordNameHint(category),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(healthOccurredLabel(category)),
              subtitle: Text(formatDate(occurredOn)),
              trailing: TextButton(
                onPressed: () async {
                  final picked = await pickDate(context, occurredOn);
                  if (picked != null) setSheetState(() => occurredOn = picked);
                },
                child: const Text('Cambiar'),
              ),
            ),
            if (showNextDue)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_repeat_outlined),
                title: Text(healthNextDueLabel(category)),
                subtitle: Text(
                  nextDueOn == null
                      ? 'Sin fecha programada'
                      : formatDate(nextDueOn!),
                ),
                trailing: Wrap(
                  spacing: 4,
                  children: [
                    TextButton(
                      onPressed: () async {
                        final picked = await pickDate(
                          context,
                          nextDueOn ?? occurredOn,
                          allowFuture: true,
                        );
                        if (picked != null) {
                          setSheetState(() => nextDueOn = picked);
                        }
                      },
                      child: const Text('Elegir'),
                    ),
                    if (nextDueOn != null)
                      TextButton(
                        onPressed: () => setSheetState(() => nextDueOn = null),
                        child: const Text('Quitar'),
                      ),
                  ],
                ),
              ),
            if (showDosage) ...[
              TextField(
                controller: dosageController,
                decoration: const InputDecoration(
                  labelText: 'Dosis (opcional)',
                  hintText: 'Ej: 1 tableta',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (isMedication) ...[
              TextField(
                controller: frequencyController,
                decoration: const InputDecoration(
                  labelText: 'Frecuencia (opcional)',
                  hintText: 'Ej: cada 12 horas por 7 días',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: notesController,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Notas (opcional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: saving
                  ? null
                  : () async {
                      if (nameController.text.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Escribe un nombre')),
                        );
                        return;
                      }
                      if (nextDueOn != null &&
                          nextDueOn!.isBefore(occurredOn)) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'La próxima fecha no puede ser anterior a la fecha inicial',
                            ),
                          ),
                        );
                        return;
                      }
                      setSheetState(() => saving = true);
                      try {
                        if (editing) {
                          await api.updateHealthRecord(
                            id: record.id,
                            category: category,
                            name: nameController.text.trim(),
                            occurredOn: occurredOn,
                            nextDueOn: nextDueOn,
                            dosage: dosageController.text.trim(),
                            frequency: frequencyController.text.trim(),
                            notes: notesController.text.trim(),
                          );
                        } else {
                          await api.createHealthRecord(
                            catId: cat.id,
                            category: category,
                            name: nameController.text.trim(),
                            occurredOn: occurredOn,
                            nextDueOn: nextDueOn,
                            dosage: dosageController.text.trim(),
                            frequency: frequencyController.text.trim(),
                            notes: notesController.text.trim(),
                          );
                        }
                        if (context.mounted) Navigator.of(context).pop(true);
                      } catch (error) {
                        if (context.mounted) {
                          setSheetState(() => saving = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('No se pudo guardar: $error'),
                            ),
                          );
                        }
                      }
                    },
              icon: const Icon(Icons.save_outlined),
              label: Text(
                saving
                    ? 'Guardando...'
                    : editing
                    ? 'Guardar cambios'
                    : 'Guardar registro',
              ),
            ),
          ],
        );
      },
    ),
  );
  return saved ?? false;
}

String defaultIncidentTitle(String type) {
  switch (type) {
    case 'vomit':
      return 'Vómito';
    case 'sleep':
      return 'Cambio de lugar para dormir';
    case 'symptom':
      return 'Otro síntoma';
    case 'food':
      return 'Comida';
    case 'health':
      return 'Salud';
    case 'appetite':
      return 'Cambio de apetito';
    case 'behavior':
      return 'Cambio de comportamiento';
    case 'bathroom':
      return 'Baño';
    case 'other':
      return 'Novedad';
    default:
      return '';
  }
}

Future<bool> showIncidentSheet(
  BuildContext context,
  ApiClient api,
  Cat cat, {
  Incident? incident,
  String? initialType,
}) async {
  final editing = incident != null;
  String type = incident?.type ?? initialType ?? 'vomit';
  final titleController = TextEditingController(
    text: incident?.title ?? defaultIncidentTitle(type),
  );
  final notesController = TextEditingController(text: incident?.notes ?? '');
  DateTime occurredAt = incident?.occurredAt.toLocal() ?? DateTime.now();
  bool saving = false;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setSheetState) => sheetScaffold(
        context,
        editing
            ? 'Editar novedad de ${cat.name}'
            : 'Nueva novedad de ${cat.name}',
        [
          DropdownButtonFormField<String>(
            initialValue: type,
            decoration: const InputDecoration(
              labelText: 'Tipo de novedad',
              border: OutlineInputBorder(),
            ),
            items: const [
              DropdownMenuItem(value: 'vomit', child: Text('Vómito')),
              DropdownMenuItem(value: 'sleep', child: Text('Dormir')),
              DropdownMenuItem(value: 'symptom', child: Text('Otro síntoma')),
              DropdownMenuItem(value: 'food', child: Text('Comida')),
              DropdownMenuItem(value: 'health', child: Text('Salud')),
              DropdownMenuItem(value: 'appetite', child: Text('Apetito')),
              DropdownMenuItem(
                value: 'behavior',
                child: Text('Cambio de comportamiento'),
              ),
              DropdownMenuItem(value: 'bathroom', child: Text('Baño')),
              DropdownMenuItem(value: 'other', child: Text('Otro')),
            ],
            onChanged: (value) => setSheetState(() {
              final previousDefault = defaultIncidentTitle(type);
              type = value ?? 'other';
              final nextDefault = defaultIncidentTitle(type);
              if (!editing &&
                  nextDefault.isNotEmpty &&
                  (titleController.text.trim().isEmpty ||
                      titleController.text == previousDefault)) {
                titleController.text = nextDefault;
              }
            }),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: titleController,
            decoration: const InputDecoration(
              labelText: 'Título',
              hintText: 'Se vomitó',
              border: OutlineInputBorder(),
            ),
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
            decoration: const InputDecoration(
              labelText: 'Detalle adicional (opcional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: saving
                ? null
                : () async {
                    if (titleController.text.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Escribe un título')),
                      );
                      return;
                    }
                    setSheetState(() => saving = true);
                    try {
                      if (editing) {
                        await api.updateIncident(
                          id: incident.id,
                          catId: cat.id,
                          occurredAt: occurredAt,
                          type: type,
                          title: titleController.text.trim(),
                          notes: notesController.text.trim(),
                        );
                      } else {
                        await api.createIncident(
                          catId: cat.id,
                          occurredAt: occurredAt,
                          type: type,
                          title: titleController.text.trim(),
                          notes: notesController.text.trim(),
                        );
                      }
                      if (context.mounted) Navigator.of(context).pop(true);
                    } catch (error) {
                      if (context.mounted) {
                        setSheetState(() => saving = false);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('No se pudo guardar: $error')),
                        );
                      }
                    }
                  },
            icon: const Icon(Icons.save_outlined),
            label: Text(
              saving
                  ? 'Guardando...'
                  : editing
                  ? 'Guardar cambios'
                  : 'Guardar novedad',
            ),
          ),
        ],
      ),
    ),
  );
  return saved ?? false;
}
