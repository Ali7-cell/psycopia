import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';

/// Repository for athlete-facing API calls.
class AthleteRepository {
  /// Get the current athlete's profile.
  Future<Map<String, dynamic>> getMyProfile() async {
    final response = await ApiClient.get('/api/v1/athletes/me');
    if (response.statusCode == 200) {
      return json.decode(response.body);
    }
    throw ApiException.fromResponse(response);
  }

  /// Create athlete profile.
  Future<Map<String, dynamic>> createProfile(Map<String, dynamic> data) async {
    final response = await ApiClient.post('/api/v1/athletes/', body: data);
    if (response.statusCode == 201) {
      return json.decode(response.body);
    }
    throw ApiException.fromResponse(response);
  }

  /// Update athlete profile.
  Future<Map<String, dynamic>> updateProfile(
      String athleteId, Map<String, dynamic> data) async {
    final response =
        await ApiClient.put('/api/v1/athletes/$athleteId', body: data);
    if (response.statusCode == 200) {
      return json.decode(response.body);
    }
    throw ApiException.fromResponse(response);
  }

  /// Get exercises for athlete.
  Future<List<dynamic>> getExercises(String athleteId,
      {int limit = 100}) async {
    final response = await ApiClient.get(
      '/api/v1/exercises/athlete/$athleteId',
      queryParams: {'limit': limit.toString()},
    );
    if (response.statusCode == 200) {
      final body = json.decode(response.body);
      return body['data'] ?? [];
    }
    throw ApiException.fromResponse(response);
  }

  /// Mark an exercise as completed.
  Future<Map<String, dynamic>> completeExercise(String exerciseId) async {
    final response =
        await ApiClient.put('/api/v1/exercises/$exerciseId/complete');
    if (response.statusCode == 200) {
      return json.decode(response.body);
    }
    throw ApiException.fromResponse(response);
  }

  /// Auto-generate exercise plan.
  Future<Map<String, dynamic>> autoGenerateExercises() async {
    final response = await ApiClient.post('/api/v1/exercises/auto-generate');
    if (response.statusCode == 201) {
      return json.decode(response.body);
    }
    throw ApiException.fromResponse(response);
  }

  /// Create a pain log entry.
  Future<Map<String, dynamic>> createPainLog(Map<String, dynamic> data) async {
    final response = await ApiClient.post('/api/v1/pain/', body: data);
    if (response.statusCode == 201) {
      return json.decode(response.body);
    }
    throw ApiException.fromResponse(response);
  }

  /// Get pain logs for athlete.
  Future<List<dynamic>> getPainLogs(String athleteId,
      {int limit = 100}) async {
    final response = await ApiClient.get(
      '/api/v1/pain/athlete/$athleteId',
      queryParams: {'limit': limit.toString()},
    );
    if (response.statusCode == 200) {
      final body = json.decode(response.body);
      return body['data'] ?? [];
    }
    throw ApiException.fromResponse(response);
  }

  /// Get sensor data for athlete.
  Future<List<dynamic>> getSensorData(String athleteId,
      {int limit = 500}) async {
    final response = await ApiClient.get(
      '/api/v1/sensors/data/$athleteId',
      queryParams: {'limit': limit.toString()},
    );
    if (response.statusCode == 200) {
      final body = json.decode(response.body);
      return body['data'] ?? [];
    }
    throw ApiException.fromResponse(response);
  }

  /// Get assessments for athlete.
  Future<List<dynamic>> getAssessments(String athleteId,
      {int limit = 100}) async {
    final response = await ApiClient.get(
      '/api/v1/assessments/athlete/$athleteId',
      queryParams: {'limit': limit.toString()},
    );
    if (response.statusCode == 200) {
      final body = json.decode(response.body);
      return body['data'] ?? [];
    }
    throw ApiException.fromResponse(response);
  }

  /// Get protocols for athlete.
  Future<List<dynamic>> getProtocols(String athleteId,
      {bool activeOnly = true}) async {
    final response = await ApiClient.get(
      '/api/v1/protocols/athlete/$athleteId',
      queryParams: {'active_only': activeOnly.toString()},
    );
    if (response.statusCode == 200) {
      final body = json.decode(response.body);
      return body['data'] ?? [];
    }
    throw ApiException.fromResponse(response);
  }
}

final athleteRepositoryProvider = Provider((ref) => AthleteRepository());

/// Provider to fetch the current athlete profile.
final athleteProfileProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final repo = ref.read(athleteRepositoryProvider);
  return repo.getMyProfile();
});

/// Provider to fetch athlete exercises (requires athlete ID).
final athleteExercisesProvider =
    FutureProvider.family<List<dynamic>, String>((ref, athleteId) async {
  final repo = ref.read(athleteRepositoryProvider);
  return repo.getExercises(athleteId);
});

/// Provider to fetch athlete pain logs (requires athlete ID).
final athletePainLogsProvider =
    FutureProvider.family<List<dynamic>, String>((ref, athleteId) async {
  final repo = ref.read(athleteRepositoryProvider);
  return repo.getPainLogs(athleteId);
});
