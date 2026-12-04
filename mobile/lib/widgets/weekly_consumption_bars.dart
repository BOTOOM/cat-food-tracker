import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models.dart';
import '../pet_style.dart';
import '../utils.dart';

class WeeklyConsumptionBars extends StatelessWidget {
  final List<DailyConsumption> daily;

  const WeeklyConsumptionBars({super.key, required this.daily});

  String _key(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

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
      final item = byDate[_key(days[index])];
      if (item == null || item.consumedG < 0 || item.measurements == 0) {
        return null;
      }
      return item.consumedG;
    });
    final maxValue = values.whereType<double>().fold<double>(
      0,
      (max, value) => math.max(max, value),
    );
    const labels = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Comida semanal', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        SizedBox(
          height: 158,
          child: Row(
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
                              : formatGrams(values[index]!),
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Container(
                        width: 34,
                        height: values[index] == null
                            ? 5
                            : math.max(
                                12.0,
                                82 * values[index]! / math.max(maxValue, 1),
                              ),
                        decoration: BoxDecoration(
                          color: values[index] == null
                              ? PetColors.sand
                              : index + 1 > today.weekday
                              ? PetColors.sand
                              : PetColors.coral.withValues(
                                  alpha: index + 1 == today.weekday ? 1 : .72,
                                ),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(8),
                          ),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Container(height: 1, color: const Color(0xFFD8C6B4)),
                      const SizedBox(height: 5),
                      Text(
                        labels[index],
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: index + 1 > today.weekday
                              ? PetColors.cocoa.withValues(alpha: .45)
                              : null,
                        ),
                      ),
                      Text(
                        '${days[index].day}',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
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
        ),
      ],
    );
  }
}
