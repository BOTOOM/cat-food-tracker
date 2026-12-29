import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';

import '../api_client.dart';
import '../forms.dart';
import '../models.dart';
import '../pet_style.dart';
import '../utils.dart';
import '../widgets/weekly_consumption_bars.dart';

class CatDetailScreen extends StatefulWidget {
  final ApiClient api;
  final Cat cat;

  const CatDetailScreen({super.key, required this.api, required this.cat});

  @override
  State<CatDetailScreen> createState() => _CatDetailScreenState();
}

class _CatDetailScreenState extends State<CatDetailScreen> {
  late Future<_DetailData> _dataFuture;
  DateTime _focusedDay = DateTime.now();
  DateTime _selectedDay = DateTime.now();

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _dataFuture = _load();
    });
  }

  Future<_DetailData> _load() async {
    final results = await Future.wait([
      widget.api.catSummary(widget.cat.id, days: 42),
      widget.api.listBowlMeasurements(widget.cat.id),
      widget.api.listFeedingSchedules(widget.cat.id),
      widget.api.listFeedingScheduleVersions(widget.cat.id),
      widget.api.listPortionEvents(widget.cat.id),
      widget.api.listCatWeights(widget.cat.id),
      widget.api.listIncidents(catId: widget.cat.id),
      widget.api.listHealthRecords(widget.cat.id),
      widget.api.listWetFoodEntries(widget.cat.id),
      widget.api.listWetFoodDishes(),
    ]);
    return _DetailData(
      summary: results[0] as CatSummary,
      measurements: results[1] as List<BowlMeasurement>,
      schedules: results[2] as List<FeedingSchedule>,
      scheduleVersions: results[3] as List<FeedingScheduleVersion>,
      portionEvents: results[4] as List<PortionEvent>,
      weights: results[5] as List<CatWeight>,
      incidents: results[6] as List<Incident>,
      healthRecords: results[7] as List<HealthRecord>,
      wetFoodEntries: results[8] as List<WetFoodEntry>,
      wetFoodDishes: results[9] as List<WetFoodDish>,
    );
  }

  Future<void> _run(Future<bool> Function() action) async {
    if (await action()) _reload();
  }

  Future<void> _openWetFoodEntry(
    _DetailData data, {
    WetFoodEntry? entry,
  }) async {
    var dishes = data.wetFoodDishes;
    try {
      dishes = await widget.api.listWetFoodDishes();
    } catch (_) {}
    if (!mounted) return;
    final neededDishSetup = dishes.isEmpty && entry == null;
    if (neededDishSetup) {
      await showWetFoodDishManager(context, widget.api);
      dishes = await widget.api.listWetFoodDishes();
      if (!mounted) return;
      if (dishes.isEmpty) {
        _reload();
        return;
      }
      _reload();
    }
    await _run(
      () => showWetFoodEntrySheet(
        context,
        widget.api,
        widget.cat,
        dishes,
        entry: entry,
      ),
    );
  }

  Future<void> _confirmDelete(
    String label,
    Future<void> Function() delete,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar registro'),
        content: Text('¿Eliminar $label? Esta acción no se puede deshacer.'),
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
      await delete();
      _reload();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('No se pudo eliminar: $error')));
      }
    }
  }

  Future<void> _openQuickIncidentSheet() async {
    final type = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Registrar rápido',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 20,
                runSpacing: 16,
                children: [
                  _QuickIncidentOption(type: 'vomit', label: 'Vómito'),
                  _QuickIncidentOption(
                    type: 'behavior',
                    label: 'Cambio de comportamiento',
                  ),
                  _QuickIncidentOption(type: 'symptom', label: 'Otro síntoma'),
                  _QuickIncidentOption(type: 'bathroom', label: 'Baño'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (type == null || !mounted) return;
    await _run(
      () =>
          showIncidentSheet(context, widget.api, widget.cat, initialType: type),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.cat.name),
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(icon: Icon(Icons.restaurant_outlined), text: 'Comida'),
              Tab(icon: Icon(Icons.schedule_outlined), text: 'Horarios'),
              Tab(icon: Icon(Icons.monitor_weight_outlined), text: 'Peso'),
              Tab(icon: Icon(Icons.event_note_outlined), text: 'Novedades'),
              Tab(icon: Icon(Icons.favorite_outline), text: 'Salud'),
            ],
          ),
        ),
        body: FutureBuilder<_DetailData>(
          future: _dataFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline, size: 48),
                      const SizedBox(height: 12),
                      Text(
                        snapshot.error.toString(),
                        textAlign: TextAlign.center,
                      ),
                      TextButton(
                        onPressed: _reload,
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
                ),
              );
            }
            final data = snapshot.data!;
            return TabBarView(
              children: [
                _FoodTab(
                  cat: widget.cat,
                  data: data,
                  onMeasure: () => _run(
                    () => showBowlMeasurementSheet(
                      context,
                      widget.api,
                      widget.cat,
                    ),
                  ),
                  onPortionEvent: () => _run(
                    () => showPortionEventSheet(
                      context,
                      widget.api,
                      widget.cat,
                      schedules: data.schedules,
                      scheduleVersions: data.scheduleVersions,
                    ),
                  ),
                  onEditMeasurement: (measurement) => _run(
                    () => showBowlMeasurementSheet(
                      context,
                      widget.api,
                      widget.cat,
                      measurement: measurement,
                    ),
                  ),
                  onDeleteMeasurement: (measurement) => _confirmDelete(
                    'el pesaje del ${formatDateTime(measurement.measuredAt)}',
                    () => widget.api.deleteBowlMeasurement(measurement.id),
                  ),
                  onWetMeasure: () => _openWetFoodEntry(data),
                  onManageWetDishes: () async {
                    await showWetFoodDishManager(context, widget.api);
                    if (mounted) _reload();
                  },
                  onEditWetEntry: (entry) =>
                      _openWetFoodEntry(data, entry: entry),
                  onDeleteWetEntry: (entry) => _confirmDelete(
                    'la comida húmeda del ${formatDateTime(entry.measuredAt)}',
                    () => widget.api.deleteWetFoodEntry(entry.id),
                  ),
                ),
                _SchedulesTab(
                  data: data,
                  onAdd: () => _run(
                    () => showScheduleSheet(context, widget.api, widget.cat),
                  ),
                  onEdit: (schedule) => _run(
                    () => showScheduleSheet(
                      context,
                      widget.api,
                      widget.cat,
                      schedule: schedule,
                    ),
                  ),
                  onDelete: (schedule) => _confirmDelete(
                    'el horario de las ${schedule.timeOfDay}',
                    () => widget.api.deleteFeedingSchedule(schedule.id),
                  ),
                  onEditPortionEvent: (event) => _run(
                    () => showPortionEventSheet(
                      context,
                      widget.api,
                      widget.cat,
                      event: event,
                      schedules: data.schedules,
                      scheduleVersions: data.scheduleVersions,
                    ),
                  ),
                  onDeletePortionEvent: (event) => _confirmDelete(
                    'el registro extra del ${formatDateTime(event.occurredAt)}',
                    () => widget.api.deletePortionEvent(event.id),
                  ),
                ),
                _WeightsTab(
                  data: data,
                  onAdd: () => _run(
                    () => showCatWeightSheet(context, widget.api, widget.cat),
                  ),
                  onEdit: (weight) => _run(
                    () => showCatWeightSheet(
                      context,
                      widget.api,
                      widget.cat,
                      weight: weight,
                    ),
                  ),
                  onDelete: (weight) => _confirmDelete(
                    'el peso del ${formatDateTime(weight.measuredAt)}',
                    () => widget.api.deleteCatWeight(weight.id),
                  ),
                ),
                _IncidentsTab(
                  incidents: data.incidents,
                  focusedDay: _focusedDay,
                  selectedDay: _selectedDay,
                  onDaySelected: (selected, focused) => setState(() {
                    _selectedDay = selected;
                    _focusedDay = focused;
                  }),
                  onAdd: _openQuickIncidentSheet,
                  onEdit: (incident) => _run(
                    () => showIncidentSheet(
                      context,
                      widget.api,
                      widget.cat,
                      incident: incident,
                    ),
                  ),
                  onDelete: (incident) => _confirmDelete(
                    'la novedad "${incident.title}"',
                    () => widget.api.deleteIncident(incident.id),
                  ),
                ),
                _HealthTab(
                  records: data.healthRecords,
                  onAdd: (category) => _run(
                    () => showHealthRecordSheet(
                      context,
                      widget.api,
                      widget.cat,
                      category: category,
                    ),
                  ),
                  onEdit: (record) => _run(
                    () => showHealthRecordSheet(
                      context,
                      widget.api,
                      widget.cat,
                      category: record.category,
                      record: record,
                    ),
                  ),
                  onDelete: (record) => _confirmDelete(
                    '${healthCategoryLabel(record.category).toLowerCase()} "${record.name}"',
                    () => widget.api.deleteHealthRecord(record.id),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DetailData {
  final CatSummary summary;
  final List<BowlMeasurement> measurements;
  final List<FeedingSchedule> schedules;
  final List<FeedingScheduleVersion> scheduleVersions;
  final List<PortionEvent> portionEvents;
  final List<CatWeight> weights;
  final List<Incident> incidents;
  final List<HealthRecord> healthRecords;
  final List<WetFoodEntry> wetFoodEntries;
  final List<WetFoodDish> wetFoodDishes;

  _DetailData({
    required this.summary,
    required this.measurements,
    required this.schedules,
    required this.scheduleVersions,
    required this.portionEvents,
    required this.weights,
    required this.incidents,
    required this.healthRecords,
    required this.wetFoodEntries,
    required this.wetFoodDishes,
  });
}

class _FoodTab extends StatelessWidget {
  final Cat cat;
  final _DetailData data;
  final VoidCallback onMeasure;
  final VoidCallback onPortionEvent;
  final VoidCallback onWetMeasure;
  final VoidCallback onManageWetDishes;
  final void Function(BowlMeasurement measurement) onEditMeasurement;
  final void Function(BowlMeasurement measurement) onDeleteMeasurement;
  final void Function(WetFoodEntry entry) onEditWetEntry;
  final void Function(WetFoodEntry entry) onDeleteWetEntry;

  const _FoodTab({
    required this.cat,
    required this.data,
    required this.onMeasure,
    required this.onPortionEvent,
    required this.onWetMeasure,
    required this.onManageWetDishes,
    required this.onEditMeasurement,
    required this.onDeleteMeasurement,
    required this.onEditWetEntry,
    required this.onDeleteWetEntry,
  });

  @override
  Widget build(BuildContext context) {
    final summary = data.summary;
    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Text(
              'Consumo por día',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                child: WeeklyConsumptionBars(daily: summary.daily),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: onMeasure,
                      icon: const Icon(Icons.scale_outlined),
                      label: const Text('Pesar'),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: onWetMeasure,
                      icon: const Icon(Icons.dinner_dining_outlined),
                      label: const Text('Húmeda'),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: onPortionEvent,
                      icon: const Icon(Icons.add),
                      label: const Text('Extra'),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              'Cálculos entre pesajes',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (summary.intervals.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Haz al menos dos pesajes para calcular cuánto comió realmente.',
                  ),
                ),
              )
            else
              ...summary.intervals.reversed.map(
                (interval) => Card(
                  child: ListTile(
                    leading: Icon(
                      interval.anomalous
                          ? Icons.warning_amber_outlined
                          : Icons.check_circle_outline,
                      color: interval.anomalous ? Colors.orange : Colors.green,
                    ),
                    title: Text(
                      '${formatGrams(interval.consumedG)} comidos en ${interval.hours.toStringAsFixed(1)} h',
                    ),
                    subtitle: Text(
                      '${formatDateTime(interval.startMeasuredAt)} → ${formatDateTime(interval.endMeasuredAt)}\nDispensado: ${formatGrams(interval.dispensedG)} · ${interval.scheduledPortions + interval.manualPortions} porciones',
                    ),
                    isThreeLine: true,
                  ),
                ),
              ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Comida húmeda',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                TextButton.icon(
                  onPressed: onManageWetDishes,
                  icon: const Icon(Icons.dinner_dining_outlined, size: 18),
                  label: const Text('Platos'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (data.wetFoodEntries.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    data.wetFoodDishes.isEmpty
                        ? 'Primero registra un plato con su peso vacío; luego podrás pesar la comida húmeda.'
                        : 'Todavía no hay registros de comida húmeda.',
                  ),
                ),
              )
            else
              ...data.wetFoodEntries.map(
                (entry) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.dinner_dining_outlined),
                    title: Text(
                      '${formatGrams(entry.wetFoodWeightG)} de comida húmeda · ${entry.dishName}',
                    ),
                    subtitle: Text(
                      'Total ${formatGrams(entry.totalWeightG)} · plato ${formatGrams(entry.emptyWeightG)}\n${formatDateTime(entry.measuredAt)}${entry.notes.isEmpty ? '' : '\n${entry.notes}'}',
                    ),
                    isThreeLine: true,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Editar',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => onEditWetEntry(entry),
                        ),
                        IconButton(
                          tooltip: 'Eliminar',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => onDeleteWetEntry(entry),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 20),
            Text(
              'Pesajes del plato',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (data.measurements.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Todavía no hay pesajes.'),
                ),
              )
            else
              ...data.measurements.map(
                (measurement) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.scale_outlined),
                    title: Text(
                      'Total ${formatGrams(measurement.totalWeightG)} · comida ${formatGrams(measurement.foodWeightG)}',
                    ),
                    subtitle: Text(
                      '${formatDateTime(measurement.measuredAt)}${measurement.notes.isEmpty ? '' : '\n${measurement.notes}'}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Editar',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => onEditMeasurement(measurement),
                        ),
                        IconButton(
                          tooltip: 'Eliminar',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => onDeleteMeasurement(measurement),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

String portionSourceLabel(String source) {
  switch (source) {
    case 'manual':
      return 'porción manual';
    case 'refill':
      return 'relleno del plato';
    case 'adjustment':
      return 'ajuste';
    case 'missed':
      return 'no salió comida';
    default:
      return source;
  }
}

String portionEventTitle(PortionEvent event) {
  final portions = event.portions.abs();
  final portionLabel = portions == 1 ? 'porción' : 'porciones';
  if (event.source == 'missed') {
    return 'No salieron $portions $portionLabel · se esperaban ${formatGrams(portions * event.portionWeightG)}';
  }
  return '${event.portions} $portionLabel · ${formatGrams(event.portions * event.portionWeightG)}';
}

class _SchedulesTab extends StatelessWidget {
  final _DetailData data;
  final VoidCallback onAdd;
  final void Function(FeedingSchedule schedule) onEdit;
  final void Function(FeedingSchedule schedule) onDelete;
  final void Function(PortionEvent event) onEditPortionEvent;
  final void Function(PortionEvent event) onDeletePortionEvent;

  const _SchedulesTab({
    required this.data,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    required this.onEditPortionEvent,
    required this.onDeletePortionEvent,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        FilledButton.icon(
          onPressed: onAdd,
          icon: const Icon(Icons.add_alarm),
          label: const Text('Agregar horario de dispensación'),
        ),
        const SizedBox(height: 16),
        Text(
          'Programación del comedero',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (data.schedules.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Configura las horas y porciones que salen del comedero.',
              ),
            ),
          )
        else
          ...data.schedules.map(
            (schedule) => Card(
              child: ListTile(
                leading: const Icon(Icons.alarm),
                title: Text(
                  '${schedule.timeOfDay} · ${schedule.portions} ${schedule.portions == 1 ? 'porción' : 'porciones'}',
                ),
                subtitle: Text(
                  '${formatGrams(schedule.portionWeightG)} por porción · total ${formatGrams(schedule.portions * schedule.portionWeightG)}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Editar',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => onEdit(schedule),
                    ),
                    IconButton(
                      tooltip: 'Eliminar',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => onDelete(schedule),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 20),
        Text(
          'Salidas manuales o extra',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (data.portionEvents.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No hay registros adicionales.'),
            ),
          )
        else
          ...data.portionEvents.map(
            (event) => Card(
              child: ListTile(
                leading: Icon(
                  event.source == 'missed'
                      ? Icons.remove_circle_outline
                      : Icons.add_circle_outline,
                  color: event.source == 'missed' ? Colors.orange : null,
                ),
                title: Text(portionEventTitle(event)),
                subtitle: Text(
                  '${formatDateTime(event.occurredAt)} · ${portionSourceLabel(event.source)}${event.notes.isEmpty ? '' : '\n${event.notes}'}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Editar',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => onEditPortionEvent(event),
                    ),
                    IconButton(
                      tooltip: 'Eliminar',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => onDeletePortionEvent(event),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _WeightsTab extends StatelessWidget {
  final _DetailData data;
  final VoidCallback onAdd;
  final void Function(CatWeight weight) onEdit;
  final void Function(CatWeight weight) onDelete;

  const _WeightsTab({
    required this.data,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final ascending = data.weights.reversed.toList();
    final weightValues = ascending
        .map((weight) => weight.weightG / 1000)
        .toList();
    double? minY;
    double? maxY;
    if (weightValues.length >= 2) {
      final minWeight = weightValues.reduce(math.min);
      final maxWeight = weightValues.reduce(math.max);
      final padding = math.max(0.2, (maxWeight - minWeight) * 0.15);
      minY = math.max(0, minWeight - padding);
      maxY = maxWeight + padding;
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        FilledButton.icon(
          onPressed: onAdd,
          icon: const Icon(Icons.monitor_weight_outlined),
          label: const Text('Registrar peso del gato'),
        ),
        const SizedBox(height: 16),
        Text(
          'Evolución del peso',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (ascending.length < 2)
          const Card(
            child: SizedBox(
              height: 150,
              child: Center(
                child: Text('Registra al menos dos pesos para ver la gráfica.'),
              ),
            ),
          )
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 20, 16, 12),
              child: SizedBox(
                height: 190,
                child: LineChart(
                  LineChartData(
                    minY: minY,
                    maxY: maxY,
                    gridData: const FlGridData(show: true),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          interval: 1,
                          getTitlesWidget: (value, meta) {
                            final index = value.toInt();
                            if (index < 0 || index >= ascending.length) {
                              return const SizedBox.shrink();
                            }
                            return Text(
                              formatDate(ascending[index].measuredAt)
                                  .substring(0, 5),
                              style: const TextStyle(fontSize: 10),
                            );
                          },
                        ),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 48,
                          getTitlesWidget: (value, meta) => Text(
                            value.toStringAsFixed(1),
                            style: const TextStyle(fontSize: 10),
                          ),
                        ),
                      ),
                    ),
                    lineBarsData: [
                      LineChartBarData(
                        spots: [
                          for (var i = 0; i < ascending.length; i++)
                            FlSpot(i.toDouble(), ascending[i].weightG / 1000),
                        ],
                        isCurved: true,
                        barWidth: 3,
                        color: Theme.of(context).colorScheme.primary,
                        dotData: const FlDotData(show: true),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 16),
        ...data.weights.map(
          (weight) => Card(
            child: ListTile(
              leading: const Icon(Icons.monitor_weight_outlined),
              title: Text(formatKgFromGrams(weight.weightG)),
              subtitle: Text(
                '${formatDateTime(weight.measuredAt)}${weight.notes.isEmpty ? '' : '\n${weight.notes}'}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Editar',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => onEdit(weight),
                  ),
                  IconButton(
                    tooltip: 'Eliminar',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => onDelete(weight),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

IconData healthCategoryIcon(String category) {
  switch (category) {
    case 'vaccine':
      return Icons.vaccines_outlined;
    case 'surgery':
      return Icons.medical_services_outlined;
    case 'medication':
      return Icons.medication_outlined;
    case 'deworming':
      return Icons.shield_outlined;
    default:
      return Icons.favorite_outline;
  }
}

String healthRecordDetail(HealthRecord record) {
  final detail = StringBuffer(formatDate(record.occurredOn));
  if (record.nextDueOn != null) {
    detail.write('\npróxima: ${formatDate(record.nextDueOn!)}');
  }
  if (record.dosage.isNotEmpty) detail.write(' · dosis: ${record.dosage}');
  if (record.frequency.isNotEmpty) detail.write(' · ${record.frequency}');
  if (record.notes.isNotEmpty) detail.write('\n${record.notes}');
  return detail.toString();
}

class _HealthTab extends StatelessWidget {
  final List<HealthRecord> records;
  final void Function(String category) onAdd;
  final void Function(HealthRecord record) onEdit;
  final void Function(HealthRecord record) onDelete;

  const _HealthTab({
    required this.records,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });

  static const categories = ['vaccine', 'surgery', 'medication', 'deworming'];

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Histórico de salud',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 14),
        for (final category in categories) ...[
          _HealthSection(
            category: category,
            records: records
                .where((record) => record.category == category)
                .toList(),
            onAdd: () => onAdd(category),
            onEdit: onEdit,
            onDelete: onDelete,
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _HealthSection extends StatelessWidget {
  final String category;
  final List<HealthRecord> records;
  final VoidCallback onAdd;
  final void Function(HealthRecord record) onEdit;
  final void Function(HealthRecord record) onDelete;

  const _HealthSection({
    required this.category,
    required this.records,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: PetColors.sand,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: category == 'vaccine',
          tilePadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
          leading: Icon(
            healthCategoryIcon(category),
            color: PetColors.coralDark,
            size: 30,
          ),
          title: Text(
            healthCategoryLabel(category),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          children: [
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: records.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Todavía no hay registros en esta sección.'),
                    )
                  : Column(
                      children: [
                        for (final record in records)
                          ListTile(
                            title: Text(record.name),
                            subtitle: Text(healthRecordDetail(record)),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Editar',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.edit_outlined),
                                  onPressed: () => onEdit(record),
                                ),
                                IconButton(
                                  tooltip: 'Eliminar',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () => onDelete(record),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.center,
              child: OutlinedButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add),
                label: const Text('Agregar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

IconData incidentTypeIcon(String type) {
  switch (type) {
    case 'vomit':
      return Icons.sick_outlined;
    case 'sleep':
      return Icons.bedtime_outlined;
    case 'symptom':
      return Icons.medical_information_outlined;
    case 'food':
      return Icons.restaurant_outlined;
    case 'appetite':
      return Icons.restaurant_menu_outlined;
    case 'behavior':
      return Icons.psychology_alt_outlined;
    case 'bathroom':
      return Icons.wc_outlined;
    case 'health':
      return Icons.favorite_outline;
    default:
      return Icons.event_note_outlined;
  }
}

Color incidentTypeColor(String type) {
  switch (type) {
    case 'vomit':
      return const Color(0xFFA5C86A);
    case 'sleep':
      return const Color(0xFF79B7D8);
    case 'symptom':
      return const Color(0xFFE58593);
    case 'food':
      return const Color(0xFFF0C977);
    case 'behavior':
      return const Color(0xFF9B7BC8);
    case 'bathroom':
      return const Color(0xFFB88968);
    case 'health':
      return PetColors.coral;
    default:
      return PetColors.mint;
  }
}

class _QuickIncidentOption extends StatelessWidget {
  final String type;
  final String label;

  const _QuickIncidentOption({required this.type, required this.label});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => Navigator.of(context).pop(type),
      child: SizedBox(
        width: 132,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 27,
              backgroundColor: incidentTypeColor(type),
              child: Icon(
                incidentTypeIcon(type),
                color: Colors.white,
                size: 30,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _IncidentIcon extends StatelessWidget {
  final String type;

  const _IncidentIcon({required this.type});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: incidentTypeColor(type),
        shape: BoxShape.circle,
      ),
      child: Icon(incidentTypeIcon(type), color: Colors.white, size: 24),
    );
  }
}

class _IncidentsTab extends StatelessWidget {
  final List<Incident> incidents;
  final DateTime focusedDay;
  final DateTime selectedDay;
  final void Function(DateTime selected, DateTime focused) onDaySelected;
  final VoidCallback onAdd;
  final void Function(Incident incident) onEdit;
  final void Function(Incident incident) onDelete;

  const _IncidentsTab({
    required this.incidents,
    required this.focusedDay,
    required this.selectedDay,
    required this.onDaySelected,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final sorted = [...incidents]
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
          children: [
            Container(
              decoration: BoxDecoration(
                color: PetColors.sand,
                borderRadius: BorderRadius.circular(24),
              ),
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                    child: Text(
                      'Calendario',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  TableCalendar<Incident>(
                    firstDay: DateTime.now().subtract(
                      const Duration(days: 365 * 5),
                    ),
                    lastDay: DateTime.now().add(const Duration(days: 365)),
                    focusedDay: focusedDay,
                    locale: 'es',
                    selectedDayPredicate: (day) => _sameDay(day, selectedDay),
                    onDaySelected: onDaySelected,
                    startingDayOfWeek: StartingDayOfWeek.monday,
                    rowHeight: 58,
                    eventLoader: (day) => incidents
                        .where(
                          (incident) =>
                              _sameDay(incident.occurredAt.toLocal(), day),
                        )
                        .toList(),
                    calendarBuilders: CalendarBuilders<Incident>(
                      markerBuilder: (context, day, events) {
                        if (events.isEmpty) return null;
                        final visible = events.take(2).toList();
                        return Positioned(
                          left: 0,
                          right: 0,
                          bottom: 2,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (final incident in visible)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 1,
                                  ),
                                  child: Container(
                                    width: 17,
                                    height: 17,
                                    decoration: BoxDecoration(
                                      color: incidentTypeColor(incident.type),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 1,
                                      ),
                                    ),
                                    child: Icon(
                                      incidentTypeIcon(incident.type),
                                      color: Colors.white,
                                      size: 11,
                                    ),
                                  ),
                                ),
                              if (events.length > 2)
                                Text(
                                  '+${events.length - 2}',
                                  style: const TextStyle(fontSize: 9),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                    calendarStyle: const CalendarStyle(
                      markerSize: 0,
                      todayDecoration: BoxDecoration(
                        color: PetColors.mint,
                        shape: BoxShape.circle,
                      ),
                      selectedDecoration: BoxDecoration(
                        color: PetColors.coral,
                        shape: BoxShape.circle,
                      ),
                    ),
                    headerStyle: const HeaderStyle(
                      formatButtonVisible: false,
                      titleCentered: true,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                color: PetColors.sand,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  initiallyExpanded: true,
                  tilePadding: const EdgeInsets.symmetric(horizontal: 18),
                  childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
                  title: Text(
                    'Histórico',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  children: [
                    if (sorted.isEmpty)
                      const Card(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('Todavía no hay novedades.'),
                        ),
                      )
                    else
                      for (final incident in sorted)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(15),
                            ),
                            child: ListTile(
                              leading: _IncidentIcon(type: incident.type),
                              title: Text(incident.title),
                              subtitle: Text(
                                '${incidentTypeLabel(incident.type)} · ${formatDateTime(incident.occurredAt)}${incident.notes.isEmpty ? '' : '\n${incident.notes}'}',
                              ),
                              isThreeLine: incident.notes.isNotEmpty,
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Editar',
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.edit_outlined),
                                    onPressed: () => onEdit(incident),
                                  ),
                                  IconButton(
                                    tooltip: 'Eliminar',
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.delete_outline),
                                    onPressed: () => onDelete(incident),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    Align(
                      alignment: Alignment.center,
                      child: OutlinedButton.icon(
                        onPressed: onAdd,
                        icon: const Icon(Icons.add),
                        label: const Text('Agregar'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        Positioned(
          right: 16,
          bottom: 18,
          child: FloatingActionButton(
            heroTag: 'incident-add',
            tooltip: 'Agregar novedad',
            onPressed: onAdd,
            child: const Icon(Icons.add),
          ),
        ),
      ],
    );
  }
}
