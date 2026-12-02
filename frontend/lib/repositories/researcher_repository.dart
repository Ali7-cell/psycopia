import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';

/// Repository for researcher-facing API calls.
class ResearcherRepository {
  /// Get study dashboard metrics.
  Future<Map<String, dynamic>> getDashboardMetrics() async {
    final response = await ApiClient.get('/api/v1/researcher/dashboard');
    if (response.statusCode == 200) {
      return json.decode(response.body);
    }
    throw ApiException.fromResponse(response);
  }

  /// Get researcher profile.
  Future<Map<String, dynamic>> getProfile() async {
    final response = await ApiClient.get('/api/v1/researcher/me');
    if (response.statusCode == 200) {
      return json.decode(response.body);
    }
    throw ApiException.fromResponse(response);
  }

  /// Update researcher profile.
  Future<Map<String, dynamic>> updateProfile(
      Map<String, dynamic> data) async {
    final response = await ApiClient.put('/api/v1/researcher/me', body: data);
    if (response.statusCode == 200) {
      return json.decode(response.body);
    }
    throw ApiException.fromResponse(response);
  }
}

final researcherRepositoryProvider = Provider((ref) => ResearcherRepository());

/// Provider to fetch researcher dashboard metrics.
final researcherDashboardProvider =
    FutureProvider<Map<String, dynamic>>((ref) async {
  final repo = ref.read(researcherRepositoryProvider);
  return repo.getDashboardMetrics();
});

/// Provider to fetch researcher profile.
final researcherProfileProvider =
    FutureProvider<Map<String, dynamic>>((ref) async {
  final repo = ref.read(researcherRepositoryProvider);
  return repo.getProfile();
});
