import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';

/// Repository for therapist-facing API calls.
class TherapistRepository {
  /// Get patients assigned to this therapist.
  Future<List<dynamic>> getPatients() async {
    final response = await ApiClient.get('/api/v1/therapist/patients');
    if (response.statusCode == 200) {
      final body = json.decode(response.body);
      return body['data'] ?? [];
    }
    throw ApiException.fromResponse(response);
  }

  /// Get patients with missed-session alerts.
  Future<List<dynamic>> getPatientsWithAlerts() async {
    final response = await ApiClient.get('/api/v1/therapist/patients/alerts');
    if (response.statusCode == 200) {
      final body = json.decode(response.body);
      return body['data'] ?? [];
    }
    throw ApiException.fromResponse(response);
  }

  /// Send an invite to an athlete.
  Future<Map<String, dynamic>> sendInvite(String email) async {
    final response = await ApiClient.post(
      '/api/v1/therapist/invites',
      body: {'email': email},
    );
    if (response.statusCode == 201) {
      return json.decode(response.body);
    }
    throw ApiException.fromResponse(response);
  }

  /// Get therapist profile.
  Future<Map<String, dynamic>> getProfile() async {
    final response = await ApiClient.get('/api/v1/therapist/me');
    if (response.statusCode == 200) {
      return json.decode(response.body);
    }
    throw ApiException.fromResponse(response);
  }

  /// Update therapist profile.
  Future<Map<String, dynamic>> updateProfile(
      Map<String, dynamic> data) async {
    final response = await ApiClient.put('/api/v1/therapist/me', body: data);
    if (response.statusCode == 200) {
      return json.decode(response.body);
    }
    throw ApiException.fromResponse(response);
  }

  /// Get assessment instrument types.
  Future<List<dynamic>> getInstrumentTypes() async {
    final response =
        await ApiClient.get('/api/v1/assessments/instrument-types');
    if (response.statusCode == 200) {
      return json.decode(response.body) as List<dynamic>;
    }
    throw ApiException.fromResponse(response);
  }

  /// Submit a clinical assessment.
  Future<Map<String, dynamic>> submitAssessment(
      Map<String, dynamic> data) async {
    final response = await ApiClient.post('/api/v1/assessments/', body: data);
    if (response.statusCode == 201) {
      return json.decode(response.body);
    }
    throw ApiException.fromResponse(response);
  }
}

final therapistRepositoryProvider = Provider((ref) => TherapistRepository());

/// Provider to fetch therapist patient roster.
final therapistPatientsProvider =
    FutureProvider<List<dynamic>>((ref) async {
  final repo = ref.read(therapistRepositoryProvider);
  return repo.getPatients();
});

/// Provider to fetch patients with alerts.
final therapistAlertsProvider =
    FutureProvider<List<dynamic>>((ref) async {
  final repo = ref.read(therapistRepositoryProvider);
  return repo.getPatientsWithAlerts();
});

/// Provider to fetch therapist profile.
final therapistProfileProvider =
    FutureProvider<Map<String, dynamic>>((ref) async {
  final repo = ref.read(therapistRepositoryProvider);
  return repo.getProfile();
});

/// Provider to fetch instrument types.
final instrumentTypesProvider =
    FutureProvider<List<dynamic>>((ref) async {
  final repo = ref.read(therapistRepositoryProvider);
  return repo.getInstrumentTypes();
});
