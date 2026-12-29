import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class ApiException implements Exception {
  final int statusCode;
  final String message;
  ApiException(this.statusCode, this.message);

  @override
  String toString() => 'HTTP $statusCode: $message';
}

class ApiClient {
  final String baseUrl;
  final String token;
  final http.Client _client;

  ApiClient({required this.baseUrl, required this.token, http.Client? client})
    : _client = client ?? http.Client();

  Uri _uri(String path, [Map<String, String>? query]) {
    final base = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    return Uri.parse('$base$path').replace(queryParameters: query);
  }

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    if (token.isNotEmpty) 'Authorization': 'Bearer $token',
  };

  Future<dynamic> _request(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
  }) async {
    final request = http.Request(method, _uri(path, query));
    request.headers.addAll(_headers);
    if (body != null) request.body = jsonEncode(body);
    final streamed = await _client.send(request);
    final response = await http.Response.fromStream(streamed);
    if (response.statusCode >= 400) {
      String message = response.body;
      try {
        message = jsonDecode(response.body)['error'] ?? response.body;
      } catch (_) {}
      throw ApiException(response.statusCode, message);
    }
    if (response.body.isEmpty) return null;
    return jsonDecode(response.body);
  }

  List<T> _list<T>(dynamic data, T Function(Map<String, dynamic>) parse) {
    return ((data ?? []) as List)
        .map((item) => parse(item as Map<String, dynamic>))
        .toList();
  }

  String _utc(DateTime value) => value.toUtc().toIso8601String();

  String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  Future<List<Cat>> listCats() async =>
      _list(await _request('GET', '/api/cats'), Cat.fromJson);

  Map<String, dynamic> _catBody({
    required String name,
    required String sex,
    required String breed,
    required String color,
    required String microchip,
    String? birthDate,
    required double bowlWeightG,
    String notes = '',
  }) => {
    'name': name,
    'sex': sex,
    'breed': breed,
    'color': color,
    'microchip': microchip,
    'birth_date': birthDate ?? '',
    'bowl_weight_g': bowlWeightG,
    'notes': notes,
  };

  Future<Cat> createCat({
    required String name,
    required String sex,
    String breed = '',
    String color = '',
    String microchip = '',
    String? birthDate,
    required double bowlWeightG,
    String notes = '',
  }) async {
    final data = await _request(
      'POST',
      '/api/cats',
      body: _catBody(
        name: name,
        sex: sex,
        breed: breed,
        color: color,
        microchip: microchip,
        birthDate: birthDate,
        bowlWeightG: bowlWeightG,
        notes: notes,
      ),
    );
    return Cat.fromJson(data);
  }

  Future<Cat> updateCat({
    required int id,
    required String name,
    required String sex,
    String breed = '',
    String color = '',
    String microchip = '',
    String? birthDate,
    required double bowlWeightG,
    String notes = '',
  }) async {
    final data = await _request(
      'PUT',
      '/api/cats/$id',
      body: _catBody(
        name: name,
        sex: sex,
        breed: breed,
        color: color,
        microchip: microchip,
        birthDate: birthDate,
        bowlWeightG: bowlWeightG,
        notes: notes,
      ),
    );
    return Cat.fromJson(data);
  }

  Future<List<FeedingSchedule>> listFeedingSchedules(int catId) async => _list(
    await _request('GET', '/api/cats/$catId/feeding-schedules'),
    FeedingSchedule.fromJson,
  );

  Future<List<FeedingScheduleVersion>> listFeedingScheduleVersions(
    int catId,
  ) async => _list(
    await _request('GET', '/api/cats/$catId/feeding-schedule-versions'),
    FeedingScheduleVersion.fromJson,
  );

  Future<FeedingSchedule> createFeedingSchedule({
    required int catId,
    required String timeOfDay,
    required int portions,
    required double portionWeightG,
  }) async {
    final data = await _request(
      'POST',
      '/api/cats/$catId/feeding-schedules',
      body: {
        'time_of_day': timeOfDay,
        'portions': portions,
        'portion_weight_g': portionWeightG,
      },
    );
    return FeedingSchedule.fromJson(data);
  }

  Future<FeedingSchedule> updateFeedingSchedule({
    required int id,
    required String timeOfDay,
    required int portions,
    required double portionWeightG,
    bool active = true,
  }) async {
    final data = await _request(
      'PUT',
      '/api/feeding-schedules/$id',
      body: {
        'time_of_day': timeOfDay,
        'portions': portions,
        'portion_weight_g': portionWeightG,
        'active': active,
      },
    );
    return FeedingSchedule.fromJson(data);
  }

  Future<void> deleteFeedingSchedule(int id) =>
      _request('DELETE', '/api/feeding-schedules/$id');

  Future<List<PortionEvent>> listPortionEvents(int catId) async => _list(
    await _request('GET', '/api/cats/$catId/portion-events'),
    PortionEvent.fromJson,
  );

  Future<void> deletePortionEvent(int id) =>
      _request('DELETE', '/api/portion-events/$id');

  Map<String, dynamic> _portionEventBody({
    required DateTime occurredAt,
    required int portions,
    required double portionWeightG,
    required String source,
    required String notes,
  }) => {
    'occurred_at': _utc(occurredAt),
    'portions': portions,
    'portion_weight_g': portionWeightG,
    'source': source,
    'notes': notes,
  };

  Future<PortionEvent> createPortionEvent({
    required int catId,
    required DateTime occurredAt,
    required int portions,
    required double portionWeightG,
    String source = 'manual',
    String notes = '',
  }) async {
    final data = await _request(
      'POST',
      '/api/cats/$catId/portion-events',
      body: _portionEventBody(
        occurredAt: occurredAt,
        portions: portions,
        portionWeightG: portionWeightG,
        source: source,
        notes: notes,
      ),
    );
    return PortionEvent.fromJson(data);
  }

  Future<PortionEvent> updatePortionEvent({
    required int id,
    required DateTime occurredAt,
    required int portions,
    required double portionWeightG,
    String source = 'manual',
    String notes = '',
  }) async {
    final data = await _request(
      'PUT',
      '/api/portion-events/$id',
      body: _portionEventBody(
        occurredAt: occurredAt,
        portions: portions,
        portionWeightG: portionWeightG,
        source: source,
        notes: notes,
      ),
    );
    return PortionEvent.fromJson(data);
  }

  Future<List<BowlMeasurement>> listBowlMeasurements(int catId) async => _list(
    await _request('GET', '/api/cats/$catId/bowl-measurements'),
    BowlMeasurement.fromJson,
  );

  Future<void> deleteBowlMeasurement(int id) =>
      _request('DELETE', '/api/bowl-measurements/$id');

  Future<BowlMeasurement> createBowlMeasurement({
    required int catId,
    required DateTime measuredAt,
    required double totalWeightG,
    String notes = '',
  }) async {
    final data = await _request(
      'POST',
      '/api/cats/$catId/bowl-measurements',
      body: {
        'measured_at': _utc(measuredAt),
        'total_weight_g': totalWeightG,
        'notes': notes,
      },
    );
    return BowlMeasurement.fromJson(data);
  }

  Future<BowlMeasurement> updateBowlMeasurement({
    required int id,
    required DateTime measuredAt,
    required double totalWeightG,
    String notes = '',
  }) async {
    final data = await _request(
      'PUT',
      '/api/bowl-measurements/$id',
      body: {
        'measured_at': _utc(measuredAt),
        'total_weight_g': totalWeightG,
        'notes': notes,
      },
    );
    return BowlMeasurement.fromJson(data);
  }

  Future<List<CatWeight>> listCatWeights(int catId) async => _list(
    await _request('GET', '/api/cats/$catId/cat-weights'),
    CatWeight.fromJson,
  );

  Future<void> deleteCatWeight(int id) =>
      _request('DELETE', '/api/cat-weights/$id');

  Future<CatWeight> createCatWeight({
    required int catId,
    required DateTime measuredAt,
    required double weightG,
    String notes = '',
  }) async {
    final data = await _request(
      'POST',
      '/api/cats/$catId/cat-weights',
      body: {
        'measured_at': _utc(measuredAt),
        'weight_g': weightG,
        'notes': notes,
      },
    );
    return CatWeight.fromJson(data);
  }

  Future<CatWeight> updateCatWeight({
    required int id,
    required DateTime measuredAt,
    required double weightG,
    String notes = '',
  }) async {
    final data = await _request(
      'PUT',
      '/api/cat-weights/$id',
      body: {
        'measured_at': _utc(measuredAt),
        'weight_g': weightG,
        'notes': notes,
      },
    );
    return CatWeight.fromJson(data);
  }

  Future<List<HealthRecord>> listHealthRecords(
    int catId, {
    String? category,
  }) async => _list(
    await _request(
      'GET',
      '/api/cats/$catId/health-records',
      query: category == null ? null : {'category': category},
    ),
    HealthRecord.fromJson,
  );

  Map<String, dynamic> _healthRecordBody({
    required String category,
    required String name,
    required DateTime occurredOn,
    DateTime? nextDueOn,
    required String dosage,
    required String frequency,
    required String notes,
  }) => {
    'category': category,
    'name': name,
    'occurred_on': _date(occurredOn),
    'next_due_on': nextDueOn == null ? '' : _date(nextDueOn),
    'dosage': dosage,
    'frequency': frequency,
    'notes': notes,
  };

  Future<HealthRecord> createHealthRecord({
    required int catId,
    required String category,
    required String name,
    required DateTime occurredOn,
    DateTime? nextDueOn,
    String dosage = '',
    String frequency = '',
    String notes = '',
  }) async {
    final data = await _request(
      'POST',
      '/api/cats/$catId/health-records',
      body: _healthRecordBody(
        category: category,
        name: name,
        occurredOn: occurredOn,
        nextDueOn: nextDueOn,
        dosage: dosage,
        frequency: frequency,
        notes: notes,
      ),
    );
    return HealthRecord.fromJson(data);
  }

  Future<HealthRecord> updateHealthRecord({
    required int id,
    required String category,
    required String name,
    required DateTime occurredOn,
    DateTime? nextDueOn,
    String dosage = '',
    String frequency = '',
    String notes = '',
  }) async {
    final data = await _request(
      'PUT',
      '/api/health-records/$id',
      body: _healthRecordBody(
        category: category,
        name: name,
        occurredOn: occurredOn,
        nextDueOn: nextDueOn,
        dosage: dosage,
        frequency: frequency,
        notes: notes,
      ),
    );
    return HealthRecord.fromJson(data);
  }

  Future<void> deleteHealthRecord(int id) =>
      _request('DELETE', '/api/health-records/$id');

  Future<List<Incident>> listIncidents({int? catId}) async => _list(
    await _request(
      'GET',
      '/api/incidents',
      query: catId == null ? null : {'cat_id': catId.toString()},
    ),
    Incident.fromJson,
  );

  Future<void> deleteIncident(int id) =>
      _request('DELETE', '/api/incidents/$id');

  Future<Incident> createIncident({
    int? catId,
    required DateTime occurredAt,
    required String type,
    required String title,
    String notes = '',
  }) async {
    final data = await _request(
      'POST',
      '/api/incidents',
      body: {
        'cat_id': catId,
        'occurred_at': _utc(occurredAt),
        'type': type,
        'title': title,
        'notes': notes,
      },
    );
    return Incident.fromJson(data);
  }

  Future<Incident> updateIncident({
    required int id,
    int? catId,
    required DateTime occurredAt,
    required String type,
    required String title,
    String notes = '',
  }) async {
    final data = await _request(
      'PUT',
      '/api/incidents/$id',
      body: {
        'cat_id': catId,
        'occurred_at': _utc(occurredAt),
        'type': type,
        'title': title,
        'notes': notes,
      },
    );
    return Incident.fromJson(data);
  }

  Future<List<WetFoodDish>> listWetFoodDishes({
    bool includeInactive = false,
  }) async => _list(
    await _request(
      'GET',
      '/api/wet-food-dishes${includeInactive ? '?include_inactive=true' : ''}',
    ),
    WetFoodDish.fromJson,
  );

  Future<WetFoodDish> createWetFoodDish({
    required String name,
    required double emptyWeightG,
  }) async {
    final data = await _request(
      'POST',
      '/api/wet-food-dishes',
      body: {'name': name, 'empty_weight_g': emptyWeightG},
    );
    return WetFoodDish.fromJson(data);
  }

  Future<WetFoodDish> updateWetFoodDish({
    required int id,
    required String name,
    required double emptyWeightG,
  }) async {
    final data = await _request(
      'PUT',
      '/api/wet-food-dishes/$id',
      body: {'name': name, 'empty_weight_g': emptyWeightG},
    );
    return WetFoodDish.fromJson(data);
  }

  Future<void> deleteWetFoodDish(int id) =>
      _request('DELETE', '/api/wet-food-dishes/$id');

  Future<List<WetFoodEntry>> listWetFoodEntries(int catId) async => _list(
    await _request('GET', '/api/cats/$catId/wet-food-entries'),
    WetFoodEntry.fromJson,
  );

  Map<String, dynamic> _wetFoodEntryBody({
    required int dishId,
    required DateTime measuredAt,
    required double totalWeightG,
    required String notes,
  }) => {
    'dish_id': dishId,
    'measured_at': _utc(measuredAt),
    'total_weight_g': totalWeightG,
    'notes': notes,
  };

  Future<WetFoodEntry> createWetFoodEntry({
    required int catId,
    required int dishId,
    required DateTime measuredAt,
    required double totalWeightG,
    String notes = '',
  }) async {
    final data = await _request(
      'POST',
      '/api/cats/$catId/wet-food-entries',
      body: _wetFoodEntryBody(
        dishId: dishId,
        measuredAt: measuredAt,
        totalWeightG: totalWeightG,
        notes: notes,
      ),
    );
    return WetFoodEntry.fromJson(data);
  }

  Future<WetFoodEntry> updateWetFoodEntry({
    required int id,
    required int dishId,
    required DateTime measuredAt,
    required double totalWeightG,
    String notes = '',
  }) async {
    final data = await _request(
      'PUT',
      '/api/wet-food-entries/$id',
      body: _wetFoodEntryBody(
        dishId: dishId,
        measuredAt: measuredAt,
        totalWeightG: totalWeightG,
        notes: notes,
      ),
    );
    return WetFoodEntry.fromJson(data);
  }

  Future<void> deleteWetFoodEntry(int id) =>
      _request('DELETE', '/api/wet-food-entries/$id');

  Future<CatSummary> catSummary(int catId, {int days = 30}) async =>
      CatSummary.fromJson(
        await _request(
          'GET',
          '/api/cats/$catId/summary',
          query: {'days': days.toString()},
        ),
      );
}
