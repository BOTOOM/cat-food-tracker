double asDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

DateTime? asDateTimeOrNull(dynamic value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}

DateTime asDateTime(dynamic value) =>
    asDateTimeOrNull(value) ?? DateTime.fromMillisecondsSinceEpoch(0);

DateTime asDateOnly(dynamic value) {
  final text = value?.toString() ?? '';
  return DateTime.tryParse(
        text.substring(0, text.length < 10 ? text.length : 10),
      ) ??
      DateTime.fromMillisecondsSinceEpoch(0);
}

class Cat {
  final int id;
  final String name;
  final String sex;
  final String breed;
  final String color;
  final String microchip;
  final DateTime? birthDate;
  final double bowlWeightG;
  final String notes;

  Cat({
    required this.id,
    required this.name,
    required this.sex,
    required this.breed,
    required this.color,
    required this.microchip,
    required this.birthDate,
    required this.bowlWeightG,
    required this.notes,
  });

  factory Cat.fromJson(Map<String, dynamic> json) => Cat(
    id: json['id'] as int,
    name: json['name'] ?? '',
    sex: json['sex'] ?? '',
    breed: json['breed'] ?? '',
    color: json['color'] ?? '',
    microchip: json['microchip'] ?? '',
    birthDate: json['birth_date'] == null
        ? null
        : DateTime.tryParse(json['birth_date'].toString().substring(0, 10)),
    bowlWeightG: asDouble(json['bowl_weight_g']),
    notes: json['notes'] ?? '',
  );
}

class FeedingSchedule {
  final int id;
  final int catId;
  final String timeOfDay;
  final int portions;
  final double portionWeightG;
  final bool active;

  FeedingSchedule({
    required this.id,
    required this.catId,
    required this.timeOfDay,
    required this.portions,
    required this.portionWeightG,
    required this.active,
  });

  factory FeedingSchedule.fromJson(Map<String, dynamic> json) =>
      FeedingSchedule(
        id: json['id'] as int,
        catId: json['cat_id'] as int,
        timeOfDay: (json['time_of_day'] ?? '')
            .toString()
            .padRight(5, '0')
            .substring(0, 5),
        portions: json['portions'] as int,
        portionWeightG: asDouble(json['portion_weight_g']),
        active: json['active'] ?? true,
      );
}

class FeedingScheduleVersion {
  final int scheduleId;
  final String timeOfDay;
  final bool active;
  final DateTime effectiveFrom;
  final DateTime? effectiveTo;

  FeedingScheduleVersion({
    required this.scheduleId,
    required this.timeOfDay,
    required this.active,
    required this.effectiveFrom,
    this.effectiveTo,
  });

  factory FeedingScheduleVersion.fromJson(Map<String, dynamic> json) =>
      FeedingScheduleVersion(
        scheduleId: json['schedule_id'] as int,
        timeOfDay: (json['time_of_day'] ?? '')
            .toString()
            .padRight(5, '0')
            .substring(0, 5),
        active: json['active'] ?? false,
        effectiveFrom: asDateTime(json['effective_from']),
        effectiveTo: json['effective_to'] == null
            ? null
            : asDateTime(json['effective_to']),
      );
}

class PortionEvent {
  final int id;
  final int catId;
  final DateTime occurredAt;
  final int portions;
  final double portionWeightG;
  final String source;
  final String notes;

  PortionEvent({
    required this.id,
    required this.catId,
    required this.occurredAt,
    required this.portions,
    required this.portionWeightG,
    required this.source,
    required this.notes,
  });

  factory PortionEvent.fromJson(Map<String, dynamic> json) => PortionEvent(
    id: json['id'] as int,
    catId: json['cat_id'] as int,
    occurredAt: asDateTime(json['occurred_at']),
    portions: json['portions'] as int,
    portionWeightG: asDouble(json['portion_weight_g']),
    source: json['source'] ?? 'manual',
    notes: json['notes'] ?? '',
  );
}

class BowlMeasurement {
  final int id;
  final int catId;
  final DateTime measuredAt;
  final double totalWeightG;
  final double emptyBowlWeightG;
  final double foodWeightG;
  final String notes;

  BowlMeasurement({
    required this.id,
    required this.catId,
    required this.measuredAt,
    required this.totalWeightG,
    required this.emptyBowlWeightG,
    required this.foodWeightG,
    required this.notes,
  });

  factory BowlMeasurement.fromJson(Map<String, dynamic> json) =>
      BowlMeasurement(
        id: json['id'] as int,
        catId: json['cat_id'] as int,
        measuredAt: asDateTime(json['measured_at']),
        totalWeightG: asDouble(json['total_weight_g']),
        emptyBowlWeightG: asDouble(json['empty_bowl_weight_g']),
        foodWeightG: asDouble(json['food_weight_g']),
        notes: json['notes'] ?? '',
      );
}

class CatWeight {
  final int id;
  final int catId;
  final DateTime measuredAt;
  final double weightG;
  final String notes;

  CatWeight({
    required this.id,
    required this.catId,
    required this.measuredAt,
    required this.weightG,
    required this.notes,
  });

  factory CatWeight.fromJson(Map<String, dynamic> json) => CatWeight(
    id: json['id'] as int,
    catId: json['cat_id'] as int,
    measuredAt: asDateTime(json['measured_at']),
    weightG: asDouble(json['weight_g']),
    notes: json['notes'] ?? '',
  );
}

class WetFoodDish {
  final int id;
  final String name;
  final double emptyWeightG;
  final bool active;

  WetFoodDish({
    required this.id,
    required this.name,
    required this.emptyWeightG,
    required this.active,
  });

  factory WetFoodDish.fromJson(Map<String, dynamic> json) => WetFoodDish(
    id: json['id'] as int,
    name: json['name'] ?? '',
    emptyWeightG: asDouble(json['empty_weight_g']),
    active: json['active'] ?? true,
  );
}

class WetFoodEntry {
  final int id;
  final int catId;
  final int dishId;
  final String dishName;
  final double emptyWeightG;
  final DateTime measuredAt;
  final double totalWeightG;
  final double wetFoodWeightG;
  final String notes;

  WetFoodEntry({
    required this.id,
    required this.catId,
    required this.dishId,
    required this.dishName,
    required this.emptyWeightG,
    required this.measuredAt,
    required this.totalWeightG,
    required this.wetFoodWeightG,
    required this.notes,
  });

  factory WetFoodEntry.fromJson(Map<String, dynamic> json) => WetFoodEntry(
    id: json['id'] as int,
    catId: json['cat_id'] as int,
    dishId: json['dish_id'] as int,
    dishName: json['dish_name'] ?? '',
    emptyWeightG: asDouble(json['empty_weight_g']),
    measuredAt: asDateTime(json['measured_at']),
    totalWeightG: asDouble(json['total_weight_g']),
    wetFoodWeightG: asDouble(json['wet_food_weight_g']),
    notes: json['notes'] ?? '',
  );
}

class HealthRecord {
  final int id;
  final int catId;
  final String category;
  final String name;
  final DateTime occurredOn;
  final DateTime? nextDueOn;
  final String dosage;
  final String frequency;
  final String notes;

  HealthRecord({
    required this.id,
    required this.catId,
    required this.category,
    required this.name,
    required this.occurredOn,
    required this.nextDueOn,
    required this.dosage,
    required this.frequency,
    required this.notes,
  });

  factory HealthRecord.fromJson(Map<String, dynamic> json) => HealthRecord(
    id: json['id'] as int,
    catId: json['cat_id'] as int,
    category: json['category'] ?? '',
    name: json['name'] ?? '',
    occurredOn: asDateOnly(json['occurred_on']),
    nextDueOn: json['next_due_on'] == null
        ? null
        : asDateOnly(json['next_due_on']),
    dosage: json['dosage'] ?? '',
    frequency: json['frequency'] ?? '',
    notes: json['notes'] ?? '',
  );
}

class Incident {
  final int id;
  final int? catId;
  final DateTime occurredAt;
  final String type;
  final String title;
  final String notes;

  Incident({
    required this.id,
    required this.catId,
    required this.occurredAt,
    required this.type,
    required this.title,
    required this.notes,
  });

  factory Incident.fromJson(Map<String, dynamic> json) => Incident(
    id: json['id'] as int,
    catId: json['cat_id'] as int?,
    occurredAt: asDateTime(json['occurred_at']),
    type: json['type'] ?? 'other',
    title: json['title'] ?? '',
    notes: json['notes'] ?? '',
  );
}

class DailyConsumption {
  final String date;
  final double consumedG;
  final double wetConsumedG;
  final double totalConsumedG;
  final double dispensedG;
  final int portions;
  final int measurements;
  final bool estimated;

  DailyConsumption({
    required this.date,
    required this.consumedG,
    this.wetConsumedG = 0,
    double? totalConsumedG,
    required this.dispensedG,
    required this.portions,
    required this.measurements,
    this.estimated = false,
  }) : totalConsumedG = totalConsumedG ?? consumedG + wetConsumedG;

  factory DailyConsumption.fromJson(Map<String, dynamic> json) =>
      DailyConsumption(
        date: json['date'] ?? '',
        consumedG: asDouble(json['consumed_g']),
        wetConsumedG: asDouble(json['wet_consumed_g']),
        totalConsumedG: json['total_consumed_g'] == null
            ? null
            : asDouble(json['total_consumed_g']),
        dispensedG: asDouble(json['dispensed_g']),
        portions: json['portions'] ?? 0,
        measurements: json['measurements'] ?? 0,
        estimated: json['estimated'] ?? false,
      );
}

class ConsumptionInterval {
  final DateTime startMeasuredAt;
  final DateTime endMeasuredAt;
  final double startFoodWeightG;
  final double endFoodWeightG;
  final int scheduledPortions;
  final int manualPortions;
  final double dispensedG;
  final double consumedG;
  final double hours;
  final bool anomalous;

  ConsumptionInterval({
    required this.startMeasuredAt,
    required this.endMeasuredAt,
    required this.startFoodWeightG,
    required this.endFoodWeightG,
    required this.scheduledPortions,
    required this.manualPortions,
    required this.dispensedG,
    required this.consumedG,
    required this.hours,
    required this.anomalous,
  });

  factory ConsumptionInterval.fromJson(Map<String, dynamic> json) =>
      ConsumptionInterval(
        startMeasuredAt: asDateTime(json['start_measured_at']),
        endMeasuredAt: asDateTime(json['end_measured_at']),
        startFoodWeightG: asDouble(json['start_food_weight_g']),
        endFoodWeightG: asDouble(json['end_food_weight_g']),
        scheduledPortions: json['scheduled_portions'] ?? 0,
        manualPortions: json['manual_portions'] ?? 0,
        dispensedG: asDouble(json['dispensed_g']),
        consumedG: asDouble(json['consumed_g']),
        hours: asDouble(json['hours']),
        anomalous: json['anomalous'] ?? false,
      );
}

class CatSummary {
  final BowlMeasurement? latestMeasurement;
  final int scheduledPortionsPerDay;
  final double scheduledGramsPerDay;
  final double averageDailyConsumptionG;
  final double coverageHours;
  final double? projectedFoodWeightTomorrowG;
  final List<ConsumptionInterval> intervals;
  final List<DailyConsumption> daily;

  CatSummary({
    required this.latestMeasurement,
    required this.scheduledPortionsPerDay,
    required this.scheduledGramsPerDay,
    required this.averageDailyConsumptionG,
    required this.coverageHours,
    required this.projectedFoodWeightTomorrowG,
    required this.intervals,
    required this.daily,
  });

  factory CatSummary.fromJson(Map<String, dynamic> json) => CatSummary(
    latestMeasurement: json['latest_measurement'] == null
        ? null
        : BowlMeasurement.fromJson(json['latest_measurement']),
    scheduledPortionsPerDay: json['scheduled_portions_per_day'] ?? 0,
    scheduledGramsPerDay: asDouble(json['scheduled_grams_per_day']),
    averageDailyConsumptionG: asDouble(json['average_daily_consumption_g']),
    coverageHours: asDouble(json['coverage_hours']),
    projectedFoodWeightTomorrowG:
        json['projected_food_weight_tomorrow_g'] == null
        ? null
        : asDouble(json['projected_food_weight_tomorrow_g']),
    intervals: ((json['intervals'] ?? []) as List)
        .map((item) => ConsumptionInterval.fromJson(item))
        .toList(),
    daily: ((json['daily'] ?? []) as List)
        .map((item) => DailyConsumption.fromJson(item))
        .toList(),
  );
}
