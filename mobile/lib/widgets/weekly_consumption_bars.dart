import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models.dart';
import '../pet_style.dart';
import '../utils.dart';

String _dateKey(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

String _compactNumber(double value) =>
    value.toStringAsFixed(value.truncateToDouble() == value ? 0 : 1);

List<double?> historicalWeekdayAverages(
  List<DailyConsumption> daily,
  DateTime currentWeekMonday, {
  int weeks = 4,
}) {
  final byDate = {for (final item in daily) item.date: item};
  return List<double?>.generate(7, (weekdayIndex) {
    var total = 0.0;
    var count = 0;
    for (var week = 1; week <= weeks; week++) {
      final day = DateTime(
        currentWeekMonday.year,
        currentWeekMonday.month,
        currentWeekMonday.day - (7 * week) + weekdayIndex,
      );
      final item = byDate[_dateKey(day)];
      if (item == null || item.consumedG < 0 || item.measurements == 0) {
        continue;
      }
      total += item.consumedG;
      count++;
    }
    return count == 0 ? null : total / count;
  });
}

class _DayConsumption {
  final double dryG;
  final double wetG;
  final bool dryKnown;
  final bool estimated;

  const _DayConsumption({
    required this.dryG,
    required this.wetG,
    required this.dryKnown,
    required this.estimated,
  });

  double get visibleTotal => (dryKnown ? dryG : 0) + wetG;
}

class WeeklyConsumptionBars extends StatelessWidget {
  final List<DailyConsumption> daily;

  const WeeklyConsumptionBars({super.key, required this.daily});

  static const _plotHeight = 112.0;
  static const _barMaxHeight = 78.0;

  void _showDayDetail(
    BuildContext context,
    DateTime day,
    _DayConsumption value,
    double? averageG,
  ) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Detalle del ${formatDate(day)}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 14),
                _ConsumptionDetailRow(
                  label: 'Comida seca',
                  value: value.dryKnown
                      ? formatGrams(value.dryG)
                      : 'Sin medición de pepitas',
                ),
                _ConsumptionDetailRow(
                  label: 'Comida húmeda',
                  value: formatGrams(value.wetG),
                ),
                _ConsumptionDetailRow(
                  label: 'Total conocido',
                  value: formatGrams(value.visibleTotal),
                  emphasize: true,
                ),
                _ConsumptionDetailRow(
                  label: 'Promedio de pepitas',
                  value: averageG == null
                      ? 'Sin datos históricos'
                      : formatGrams(averageG),
                ),
                if (value.estimated) ...[
                  const SizedBox(height: 10),
                  Text(
                    'La parte seca está estimada por un hueco de medición mayor a 48 horas.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final monday = DateTime(
      today.year,
      today.month,
      today.day - (today.weekday - 1),
    );
    final days = List<DateTime>.generate(
      7,
      (index) => DateTime(monday.year, monday.month, monday.day + index),
    );
    final byDate = {for (final item in daily) item.date: item};
    final values = List<_DayConsumption?>.generate(7, (index) {
      final item = byDate[_dateKey(days[index])];
      if (item == null) return null;
      final dryKnown = item.consumedG >= 0 && item.measurements > 0;
      final wet = item.wetConsumedG < 0 ? 0.0 : item.wetConsumedG;
      if (!dryKnown && wet <= 0) return null;
      return _DayConsumption(
        dryG: dryKnown ? item.consumedG : 0,
        wetG: wet,
        dryKnown: dryKnown,
        estimated: item.estimated,
      );
    });
    final averages = historicalWeekdayAverages(daily, monday);
    final maxValue = [
      ...values.map((item) => item?.visibleTotal ?? 0),
      ...averages.whereType<double>(),
    ].fold<double>(0, math.max);
    const labels = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
    final hasEstimated = values.any((item) => item?.estimated ?? false);
    final hasWet = values.any((item) => (item?.wetG ?? 0) > 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Comida semanal', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const _LegendSwatch(color: PetColors.coral, label: 'Seca'),
            const _LegendSwatch(color: PetColors.honey, label: 'Húmeda'),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.show_chart, size: 18, color: PetColors.mint),
                const SizedBox(width: 4),
                Text(
                  'Promedio pepitas 4 semanas',
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: PetColors.cocoa.withValues(alpha: .68)),
                ),
              ],
            ),
          ],
        ),
        if (hasEstimated)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '~ estimado por hueco de medición mayor a 48 h',
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: PetColors.cocoa.withValues(alpha: .58)),
            ),
          ),
        Text(
          'Toca una barra para ver el detalle exacto.',
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: PetColors.cocoa.withValues(alpha: .58)),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: _plotHeight + (hasWet ? 72 : 52),
          child: Column(
            children: [
              SizedBox(
                height: _plotHeight,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (var index = 0; index < 7; index++)
                          Expanded(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: values[index] == null
                                  ? null
                                  : () => _showDayDetail(
                                      context,
                                      days[index],
                                      values[index]!,
                                      averages[index],
                                    ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  SizedBox(
                                    height: 20,
                                    child: Text(
                                      values[index] == null
                                          ? ''
                                          : values[index]!.dryKnown
                                          ? '${values[index]!.estimated ? '~' : ''}${formatGrams(values[index]!.visibleTotal)}'
                                          : 'H ${formatGrams(values[index]!.wetG)}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  _StackedConsumptionBar(
                                    value: values[index],
                                    maxValue: maxValue,
                                    maxHeight: _barMaxHeight,
                                    isToday: index + 1 == today.weekday,
                                    isFuture: index + 1 > today.weekday,
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    IgnorePointer(
                      child: CustomPaint(
                        painter: _AverageLinePainter(
                          averages: averages,
                          maxValue: maxValue,
                          barMaxHeight: _barMaxHeight,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 5),
              Container(height: 1, color: const Color(0xFFD8C6B4)),
              const SizedBox(height: 5),
              Row(
                children: [
                  for (var index = 0; index < 7; index++)
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            labels[index],
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: index + 1 > today.weekday
                                      ? PetColors.cocoa.withValues(alpha: .45)
                                      : null,
                                ),
                          ),
                          Text(
                            '${days[index].day}',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: index + 1 > today.weekday
                                      ? PetColors.cocoa.withValues(alpha: .45)
                                      : PetColors.cocoa.withValues(alpha: .72),
                                ),
                          ),
                          if (hasWet)
                            Text(
                              values[index] == null
                                  ? ''
                                  : 'S${values[index]!.dryKnown ? _compactNumber(values[index]!.dryG) : '—'} H${_compactNumber(values[index]!.wetG)}',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    fontSize: 9,
                                    color: PetColors.cocoa.withValues(
                                      alpha: .62,
                                    ),
                                  ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ConsumptionDetailRow extends StatelessWidget {
  final String label;
  final String value;
  final bool emphasize;

  const _ConsumptionDetailRow({
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  @override
  Widget build(BuildContext context) {
    final textStyle = emphasize
        ? Theme.of(context).textTheme.titleMedium
        : Theme.of(context).textTheme.bodyLarge;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(child: Text(label, style: textStyle)),
          Text(value, style: textStyle),
        ],
      ),
    );
  }
}

class _LegendSwatch extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendSwatch({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 4),
        Text(label, style: Theme.of(context).textTheme.labelMedium),
      ],
    );
  }
}

class _StackedConsumptionBar extends StatelessWidget {
  final _DayConsumption? value;
  final double maxValue;
  final double maxHeight;
  final bool isToday;
  final bool isFuture;

  const _StackedConsumptionBar({
    required this.value,
    required this.maxValue,
    required this.maxHeight,
    required this.isToday,
    required this.isFuture,
  });

  @override
  Widget build(BuildContext context) {
    final item = value;
    if (item == null || isFuture) {
      return Container(
        width: 34,
        height: 5,
        decoration: const BoxDecoration(
          color: PetColors.sand,
          borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
        ),
      );
    }
    final scale = maxHeight / math.max(maxValue, 1);
    final dryHeight = item.dryKnown ? item.dryG * scale : 0.0;
    final wetHeight = item.wetG * scale;
    final dryAlpha = item.estimated
        ? .45
        : isToday
        ? 1.0
        : .72;
    return SizedBox(
      width: 34,
      height: dryHeight + wetHeight,
      child: Column(
        children: [
          if (wetHeight > 0)
            Container(
              height: wetHeight,
              decoration: BoxDecoration(
                color: PetColors.honey.withValues(alpha: .9),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(8),
                ),
              ),
            ),
          if (dryHeight > 0)
            Container(
              height: dryHeight,
              decoration: BoxDecoration(
                color: PetColors.coral.withValues(alpha: dryAlpha),
                borderRadius: wetHeight > 0
                    ? BorderRadius.zero
                    : const BorderRadius.vertical(top: Radius.circular(8)),
              ),
            ),
        ],
      ),
    );
  }
}

class _AverageLinePainter extends CustomPainter {
  final List<double?> averages;
  final double maxValue;
  final double barMaxHeight;

  const _AverageLinePainter({
    required this.averages,
    required this.maxValue,
    required this.barMaxHeight,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (maxValue <= 0) return;
    final linePaint = Paint()
      ..color = PetColors.mint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final dotPaint = Paint()..color = PetColors.mint;
    final baseline = size.height;
    Offset? previous;
    for (var index = 0; index < averages.length; index++) {
      final value = averages[index];
      if (value == null) {
        previous = null;
        continue;
      }
      final point = Offset(
        (index + .5) * size.width / 7,
        baseline - barMaxHeight * value / maxValue,
      );
      if (previous != null) {
        canvas.drawLine(previous, point, linePaint);
      }
      canvas.drawCircle(point, 3.2, dotPaint);
      previous = point;
    }
  }

  @override
  bool shouldRepaint(covariant _AverageLinePainter oldDelegate) =>
      oldDelegate.maxValue != maxValue ||
      oldDelegate.barMaxHeight != barMaxHeight ||
      oldDelegate.averages.length != averages.length ||
      oldDelegate.averages.asMap().entries.any(
        (entry) => entry.value != averages[entry.key],
      );
}
