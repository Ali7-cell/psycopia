import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';

/// Repository for authentication API calls.
class AuthRepository {
  /// Validate an invite token.
  Future<Map<String, dynamic>?> validateInvite(String token) async {
    final response = await ApiClient.get('/api/v1/auth/invite/$token');
    if (response.statusCode == 200) {
      return json.decode(response.body);
    }
    return null;
  }
}

final authRepositoryProvider = Provider((ref) => AuthRepository());
