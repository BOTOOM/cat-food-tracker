import 'package:cat_food_tracker/models.dart';
import 'package:cat_food_tracker/screens/settings_screen.dart';
import 'package:cat_food_tracker/settings_store.dart';
import 'package:cat_food_tracker/widgets/weekly_consumption_bars.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cat model parses API payload', () {
    final cat = Cat.fromJson({
      'id': 1,
      'name': 'Jack',
      'sex': 'male',
      'breed': 'Tabby',
      'color': 'gris',
      'microchip': '',
      'birth_date': '2022-01-01T00:00:00Z',
      'bowl_weight_g': 114,
      'notes': '',
    });

    expect(cat.name, 'Jack');
    expect(cat.bowlWeightG, 114);
    expect(cat.birthDate, isNotNull);
  });

  test('summary parses daily consumption', () {
    final summary = CatSummary.fromJson({
      'latest_measurement': null,
      'scheduled_portions_per_day': 2,
      'scheduled_grams_per_day': 20,
      'average_daily_consumption_g': 18.5,
      'projected_food_weight_tomorrow_g': 95,
      'intervals': [],
      'daily': [
        {
          'date': '2026-12-02',
          'consumed_g': 18.5,
          'wet_consumed_g': 12,
          'total_consumed_g': 30.5,
          'dispensed_g': 20,
          'portions': 2,
          'measurements': 2,
          'estimated': true,
        },
      ],
    });

    expect(summary.scheduledPortionsPerDay, 2);
    expect(summary.daily.single.consumedG, 18.5);
    expect(summary.daily.single.wetConsumedG, 12);
    expect(summary.daily.single.totalConsumedG, 30.5);
    expect(summary.daily.single.estimated, isTrue);
  });

  test(
    'historical weekday averages use four prior weeks and ignore unknowns',
    () {
      const monday = '2026-12-07';
      DailyConsumption item(
        String date,
        double consumed,
        int measurements, {
        double wet = 0,
      }) => DailyConsumption(
        date: date,
        consumedG: consumed,
        wetConsumedG: wet,
        dispensedG: consumed,
        portions: 1,
        measurements: measurements,
      );

      final averages = historicalWeekdayAverages([
        item('2026-11-09', 40, 1),
        item('2026-11-16', 50, 1),
        item('2026-11-23', 999, 0, wet: 30),
        item('2026-11-30', 60, 1),
        item(monday, 80, 1),
      ], DateTime(2026, 12, 7));

      expect(averages[0], 50);
      expect(averages.sublist(1), everyElement(isNull));
    },
  );

  testWidgets('settings rejects cleartext HTTP backend URLs', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SettingsScreen(
          settings: AppSettings(baseUrl: '', token: ''),
        ),
      ),
    );

    await tester.enterText(
      find.byType(TextField).first,
      'http://192.168.1.10:8080',
    );
    await tester.tap(find.text('Guardar configuración'));
    await tester.pump();

    expect(find.textContaining('URL HTTPS válida'), findsOneWidget);
  });

  test('health record parses date-only fields without timezone shift', () {
    final record = HealthRecord.fromJson({
      'id': 1,
      'cat_id': 1,
      'category': 'vaccine',
      'name': 'Rabia',
      'occurred_on': '2026-10-15T00:00:00Z',
      'next_due_on': '2027-10-15T00:00:00Z',
      'dosage': '',
      'frequency': '',
      'notes': '',
    });

    expect(record.occurredOn.year, 2026);
    expect(record.occurredOn.month, 10);
    expect(record.occurredOn.day, 15);
    expect(record.nextDueOn?.day, 15);
  });

  testWidgets('weekly consumption bars handle empty and repeated values', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: WeeklyConsumptionBars(daily: [])),
      ),
    );
    expect(find.text('Comida semanal'), findsOneWidget);

    final now = DateTime.now();
    final monday = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));
    String key(DateTime value) =>
        '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WeeklyConsumptionBars(
            daily: [
              DailyConsumption(
                date: key(monday),
                consumedG: 20,
                dispensedG: 20,
                portions: 2,
                measurements: 1,
              ),
              DailyConsumption(
                date: key(monday.add(const Duration(days: 1))),
                consumedG: 20,
                dispensedG: 20,
                portions: 2,
                measurements: 1,
                wetConsumedG: 10,
                estimated: true,
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('20 g'), findsOneWidget);
    expect(find.text('~30 g'), findsOneWidget);
    expect(find.text('S20 H10'), findsOneWidget);
    expect(find.textContaining('estimado por hueco'), findsOneWidget);
    expect(find.text('${monday.day}'), findsWidgets);

    await tester.tap(find.text('20 g'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Detalle del'), findsOneWidget);
    expect(find.text('Comida seca'), findsOneWidget);
    expect(find.text('Comida húmeda'), findsOneWidget);
    expect(find.text('Total conocido'), findsOneWidget);
    expect(find.text('Promedio de pepitas'), findsOneWidget);
  });
}
