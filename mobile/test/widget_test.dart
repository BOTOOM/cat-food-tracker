import 'package:cat_food_tracker/models.dart';
import 'package:cat_food_tracker/screens/cat_detail_screen.dart';
import 'package:cat_food_tracker/screens/settings_screen.dart';
import 'package:cat_food_tracker/settings_store.dart';
import 'package:fl_chart/fl_chart.dart';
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
          'dispensed_g': 20,
          'portions': 2,
          'measurements': 2,
        },
      ],
    });

    expect(summary.scheduledPortionsPerDay, 2);
    expect(summary.daily.single.consumedG, 18.5);
  });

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

  testWidgets('consumption chart handles zero and repeated values', (
    tester,
  ) async {
    DailyConsumption day(String date, double consumed) => DailyConsumption(
      date: date,
      consumedG: consumed,
      dispensedG: 0,
      portions: 0,
      measurements: 1,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConsumptionChart(
            daily: [day('2026-12-01', 0), day('2026-12-02', 0)],
          ),
        ),
      ),
    );
    expect(find.byType(LineChart), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConsumptionChart(
            daily: [day('2026-12-01', 25), day('2026-12-02', 25)],
          ),
        ),
      ),
    );
    expect(find.byType(LineChart), findsOneWidget);
  });

  testWidgets('consumption chart keeps empty state for single valid point', (
    tester,
  ) async {
    final rows = [
      DailyConsumption(
        date: '2026-12-01',
        consumedG: -5,
        dispensedG: 0,
        portions: 0,
        measurements: 1,
      ),
      DailyConsumption(
        date: '2026-12-02',
        consumedG: 12,
        dispensedG: 0,
        portions: 0,
        measurements: 1,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ConsumptionChart(daily: rows)),
      ),
    );

    expect(find.byType(LineChart), findsNothing);
    expect(find.textContaining('La gráfica aparecerá'), findsOneWidget);
  });
}
