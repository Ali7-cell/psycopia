import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';

/// Auth state model.
class AuthState {
  final bool isAuthenticated;
  final bool isLoading;
  final String? userId;
  final String? role;
  final String? email;
  final String? fullName;
  final String? error;

  const AuthState({
    this.isAuthenticated = false,
    this.isLoading = false,
    this.userId,
    this.role,
    this.email,
    this.fullName,
    this.error,
  });

  AuthState copyWith({
    bool? isAuthenticated,
    bool? isLoading,
    String? userId,
    String? role,
    String? email,
    String? fullName,
    String? error,
  }) {
    return AuthState(
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      isLoading: isLoading ?? this.isLoading,
      userId: userId ?? this.userId,
      role: role ?? this.role,
      email: email ?? this.email,
      fullName: fullName ?? this.fullName,
      error: error,
    );
  }
}

/// Riverpod state notifier managing authentication lifecycle.
class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier() : super(const AuthState(isLoading: true)) {
    _checkExistingSession();
  }

  /// Check if there's a valid stored session on startup.
  Future<void> _checkExistingSession() async {
    try {
      final hasToken = await ApiClient.hasTokens();
      if (!hasToken) {
        state = const AuthState(isAuthenticated: false, isLoading: false);
        return;
      }

      final token = await ApiClient.getAccessToken();
      if (token == null) {
        state = const AuthState(isAuthenticated: false, isLoading: false);
        return;
      }

      final role = ApiClient.getRoleFromToken(token);
      final userId = ApiClient.getUserIdFromToken(token);

      state = AuthState(
        isAuthenticated: true,
        isLoading: false,
        userId: userId,
        role: role,
      );
    } catch (_) {
      state = const AuthState(isAuthenticated: false, isLoading: false);
    }
  }

  /// Register a new user and atomically persist role profile & onboarding severity fields.
  Future<void> register({
    required String email,
    required String password,
    required String fullName,
    required String role,
    String? inviteToken,
    String? phone,
    String? sport,
    int? age,
    int? painSeverity,
    String? painLocations,
    String? licenseNumber,
    String? specialty,
  }) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final body = <String, dynamic>{
        'email': email,
        'password': password,
        'full_name': fullName,
        'role': role,
      };
      if (inviteToken != null && inviteToken.trim().isNotEmpty) {
        body['invite_token'] = inviteToken.trim();
      }
      if (phone != null && phone.trim().isNotEmpty) {
        body['phone'] = phone.trim();
      }
      if (sport != null && sport.trim().isNotEmpty) {
        body['sport'] = sport.trim();
      }
      if (age != null) {
        body['age'] = age;
      }
      if (painSeverity != null) {
        body['pain_severity'] = painSeverity;
      }
      if (painLocations != null && painLocations.trim().isNotEmpty) {
        body['pain_locations'] = painLocations.trim();
      }
      if (licenseNumber != null && licenseNumber.trim().isNotEmpty) {
        body['license_number'] = licenseNumber.trim();
      }
      if (specialty != null && specialty.trim().isNotEmpty) {
        body['specialty'] = specialty.trim();
      }

      final response = await ApiClient.post('/api/v1/auth/register', body: body);

      if (response.statusCode == 201) {
        await login(email: email, password: password);
      } else {
        final err = ApiException.fromResponse(response);
        state = state.copyWith(isLoading: false, error: err.message);
      }
    } catch (e) {
      state = state.copyWith(isLoading: false, error: ApiClient.formatError(e));
    }
  }

  /// Login with credentials.
  Future<void> login({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final response = await ApiClient.post('/api/v1/auth/login', body: {
        'email': email,
        'password': password,
      });

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        await ApiClient.saveTokens(
          accessToken: data['access_token'],
          refreshToken: data['refresh_token'],
        );

        final role = ApiClient.getRoleFromToken(data['access_token']);
        final userId = ApiClient.getUserIdFromToken(data['access_token']);

        state = AuthState(
          isAuthenticated: true,
          isLoading: false,
          userId: userId,
          role: role,
          email: email,
        );
      } else {
        final err = ApiException.fromResponse(response);
        state = state.copyWith(isLoading: false, error: err.message);
      }
    } catch (e) {
      state = state.copyWith(isLoading: false, error: ApiClient.formatError(e));
    }
  }

  /// Logout — clear all tokens and reset state.
  Future<void> logout() async {
    try {
      final refreshToken = await ApiClient.getRefreshToken();
      if (refreshToken != null) {
        await ApiClient.post('/api/v1/auth/logout', body: {
          'refresh_token': refreshToken,
        });
      }
    } catch (_) {}

    await ApiClient.clearTokens();
    state = const AuthState(isAuthenticated: false, isLoading: false);
  }
}

/// Global auth state provider.
final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier();
});
