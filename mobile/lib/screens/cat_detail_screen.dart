import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';

import '../api_client.dart';
import '../forms.dart';
import '../models.dart';
import '../pet_style.dart';
import '../utils.dart';
import 'home_screen.dart';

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
      widget.api.catSummary(widget.cat.id),
      widget.api.listBowlMeasurements(widget.cat.id),
      widget.api.listFeedingSchedules(widget.cat.id),
      widget.api.listPortionEvents(widget.cat.id),
      widget.api.listCatWeights(widget.cat.id),
      widget.api.listIncidents(catId: widget.cat.id),
      widget.api.listHealthRecords(widget.cat.id),
    ]);
    return _DetailData(
      summary: results[0] as CatSummary,
      measurements: results[1] as List<BowlMeasurement>,
      schedules: results[2] as List<FeedingSchedule>,
      portionEvents: results[3] as List<PortionEvent>,
      weights: results[4] as List<CatWeight>,
      incidents: results[5] as List<Incident>,
      healthRecords: results[6] as List<HealthRecord>,
    );
  }

  Future<void> _run(Future<bool> Function() action) async {
    if (await action()) _reload();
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
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Registrar rápido',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _QuickIncidentOption(type: 'vomit', label: 'Vómito'),
                _QuickIncidentOption(type: 'sleep', label: 'Dormir'),
                _QuickIncidentOption(type: 'symptom', label: 'Otro síntoma'),
                _QuickIncidentOption(type: 'food', label: 'Comida'),
              ],
            ),
          ],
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
  final List<PortionEvent> portionEvents;
  final List<CatWeight> weights;
  final List<Incident> incidents;
  final List<HealthRecord> healthRecords;

  _DetailData({
    required this.summary,
    required this.measurements,
    required this.schedules,
    required this.portionEvents,
    required this.weights,
    required this.incidents,
    required this.healthRecords,
  });
}

class _FoodTab extends StatelessWidget {
  final Cat cat;
  final _DetailData data;
  final VoidCallback onMeasure;
  final VoidCallback onPortionEvent;
  final void Function(BowlMeasurement measurement) onEditMeasurement;
  final void Function(BowlMeasurement measurement) onDeleteMeasurement;

  const _FoodTab({
    required this.cat,
    required this.data,
    required this.onMeasure,
    required this.onPortionEvent,
    required this.onEditMeasurement,
    required this.onDeleteMeasurement,
  });

  @override
  Widget build(BuildContext context) {
    final summary = data.summary;
    final latest = summary.latestMeasurement;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            MetricChip(
              label: 'Comida actual',
              value: latest == null
                  ? 'Sin pesaje'
                  : formatGrams(latest.foodWeightG),
              icon: Icons.restaurant_outlined,
            ),
            MetricChip(
              label: 'Promedio diario',
              value: averageConsumptionLabel(summary),
              icon: Icons.insights_outlined,
            ),
            MetricChip(
              label: 'Programado/día',
              value: formatGrams(summary.scheduledGramsPerDay),
              icon: Icons.schedule_outlined,
            ),
            MetricChip(
              label: 'Pronóstico mañana',
              value: projectedFoodLabel(summary),
              icon: Icons.online_prediction_outlined,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: onMeasure,
                icon: const Icon(Icons.scale_outlined),
                label: const Text('Pesar plato'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: onPortionEvent,
                icon: const Icon(Icons.add_circle_outline),
                label: const Text('Comida extra'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Text('Consumo por día', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        ConsumptionChart(daily: summary.daily),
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
    );
  }
}

class ConsumptionChart extends StatelessWidget {
  final List<DailyConsumption> daily;
  const ConsumptionChart({super.key, required this.daily});

  @override
  Widget build(BuildContext context) {
    if (daily.isEmpty) {
      return const _ConsumptionChartEmpty();
    }
    final byDate = {for (final item in daily) item.date: item};
    final first = DateTime.tryParse(daily.first.date);
    final last = DateTime.tryParse(daily.last.date);
    if (first == null || last == null || last.isBefore(first)) {
      return const _ConsumptionChartEmpty();
    }
    final rows = <DailyConsumption?>[];
    for (
      var day = first;
      !day.isAfter(last);
      day = DateTime(day.year, day.month, day.day + 1)
    ) {
      final key =
          '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
      rows.add(byDate[key]);
    }
    bool valid(DailyConsumption? item) =>
        item != null &&
        item.consumedG >= 0 &&
        item.consumedG.isFinite &&
        item.measurements > 0;
    final validCount = rows.where(valid).length;
    if (validCount < 2) {
      return const _ConsumptionChartEmpty();
    }
    final spots = [
      for (var i = 0; i < rows.length; i++)
        valid(rows[i])
            ? FlSpot(i.toDouble(), rows[i]!.consumedG)
            : FlSpot.nullSpot,
    ];
    final maxValue = rows
        .where(valid)
        .map((item) => item!.consumedG)
        .reduce(math.max);
    final maxY = math.max(1.0, maxValue * 1.2);
    final bottomInterval = rows.length > 14 ? 2.0 : 1.0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 20, 16, 12),
        child: SizedBox(
          height: 190,
          child: LineChart(
            LineChartData(
              minY: 0,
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
                    interval: bottomInterval,
                    getTitlesWidget: (value, meta) {
                      final index = value.toInt();
                      if (index < 0 || index >= rows.length || index % 2 != 0) {
                        return const SizedBox.shrink();
                      }
                      final date = DateTime(
                        first.year,
                        first.month,
                        first.day + index,
                      );
                      return Text(
                        '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}',
                        style: const TextStyle(fontSize: 10),
                      );
                    },
                  ),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 42,
                    getTitlesWidget: (value, meta) => Text(
                      '${value.toInt()}g',
                      style: const TextStyle(fontSize: 10),
                    ),
                  ),
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: spots,
                  isCurved: true,
                  color: Theme.of(context).colorScheme.primary,
                  barWidth: 3,
                  dotData: const FlDotData(show: true),
                  belowBarData: BarAreaData(
                    show: true,
                    color: Theme.of(context).colorScheme.primary
                        .withValues(alpha: 0.14),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ConsumptionChartEmpty extends StatelessWidget {
  const _ConsumptionChartEmpty();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: SizedBox(
        height: 160,
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'La gráfica aparecerá cuando haya suficientes pesajes.',
            ),
          ),
        ),
      ),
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
  return '$portions $portionLabel · ${formatGrams(portions * event.portionWeightG)}';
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
  final parts = <String>[
    formatDate(record.occurredOn),
    if (record.nextDueOn != null) 'próxima: ${formatDate(record.nextDueOn!)}',
    if (record.dosage.isNotEmpty) 'dosis: ${record.dosage}',
    if (record.frequency.isNotEmpty) record.frequency,
    if (record.notes.isNotEmpty) record.notes,
  ];
  return parts.join(' · ');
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
      return Icons.pets_outlined;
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
        width: 72,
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
    return ListView(
      padding: const EdgeInsets.all(16),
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
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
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
    );
  }
}
