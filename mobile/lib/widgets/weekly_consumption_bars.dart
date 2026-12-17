import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models.dart';
import '../pet_style.dart';
import '../utils.dart';

String _dateKey(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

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

class WeeklyConsumptionBars extends StatelessWidget {
  final List<DailyConsumption> daily;

  const WeeklyConsumptionBars({super.key, required this.daily});

  static const _plotHeight = 112.0;
  static const _barMaxHeight = 78.0;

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
    final values = List<double?>.generate(7, (index) {
      final item = byDate[_dateKey(days[index])];
      if (item == null || item.consumedG < 0 || item.measurements == 0) {
        return null;
      }
      return item.consumedG;
    });
    final estimated = List<bool>.generate(7, (index) {
      final item = byDate[_dateKey(days[index])];
      return values[index] != null && (item?.estimated ?? false);
    });
    final averages = historicalWeekdayAverages(daily, monday);
    final maxValue = [
      ...values.whereType<double>(),
      ...averages.whereType<double>(),
    ].fold<double>(0, math.max);
    const labels = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Comida semanal', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        Row(
          children: [
            const Icon(Icons.show_chart, size: 18, color: PetColors.mint),
            const SizedBox(width: 4),
            Text(
              'Promedio de las últimas 4 semanas',
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: PetColors.cocoa.withValues(alpha: .68)),
            ),
          ],
        ),
        if (estimated.any((item) => item))
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '~ estimado por hueco de medición mayor a 48 h',
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: PetColors.cocoa.withValues(alpha: .58)),
            ),
          ),
        const SizedBox(height: 8),
        SizedBox(
          height: _plotHeight + 52,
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
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                SizedBox(
                                  height: 20,
                                  child: Text(
                                    values[index] == null
                                        ? ''
                                        : '${estimated[index] ? '~' : ''}${formatGrams(values[index]!)}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Container(
                                  width: 34,
                                  height: values[index] == null
                                      ? 5
                                      : _barMaxHeight *
                                            values[index]! /
                                            math.max(maxValue, 1),
                                  decoration: BoxDecoration(
                                    color: values[index] == null
                                        ? PetColors.sand
                                        : index + 1 > today.weekday
                                        ? PetColors.sand
                                        : PetColors.coral.withValues(
                                            alpha: estimated[index]
                                                ? .45
                                                : index + 1 == today.weekday
                                                ? 1
                                                : .72,
                                          ),
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(8),
                                    ),
                                  ),
                                ),
                              ],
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
