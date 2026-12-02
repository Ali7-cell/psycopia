import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'auth_state.dart';
import '../features/athlete/athlete_shell.dart';
import '../features/auth/athlete_login_screen.dart';
import '../features/auth/therapist_login_screen.dart';
import '../features/auth/researcher_login_screen.dart';
import '../features/onboarding/splash_role_screen.dart';
import '../features/researcher/researcher_shell.dart';
import '../features/therapist/therapist_shell.dart';

class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    ref.listen<AuthState>(authProvider, (_, __) => notifyListeners());
  }
}

String _homeForRole(String? role) {
  switch (role) {
    case 'athlete':
      return '/athlete';
    case 'therapist':
      return '/therapist';
    case 'researcher':
      return '/researcher';
    default:
      return '/';
  }
}

/// GoRouter provider with role-based redirect guards.
/// Uses refreshListenable so AuthState changes trigger redirect without
/// recreating the GoRouter instance and losing the current route.
final routerProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: '/',
    debugLogDiagnostics: false,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(authProvider);
      final isAuth = authState.isAuthenticated;
      final isLoading = authState.isLoading;
      final role = authState.role;
      final location = state.matchedLocation;

      // Still loading initial session — don't redirect yet
      if (isLoading) return null;

      // Public routes (no auth required)
      final publicPaths = ['/', '/login/athlete', '/login/therapist', '/login/researcher'];
      final isPublic = publicPaths.contains(location) || location.startsWith('/invite/');

      // Not authenticated → redirect to splash unless already on public path
      if (!isAuth && !isPublic) {
        return '/';
      }

      // Authenticated on public route → redirect to role home
      if (isAuth && isPublic && !location.startsWith('/invite/')) {
        final target = _homeForRole(role);
        return target == location ? null : target;
      }

      // Authenticated but trying to access wrong role's routes
      if (isAuth) {
        if (location.startsWith('/athlete') && role != 'athlete') {
          return _homeForRole(role);
        }
        if (location.startsWith('/therapist') && role != 'therapist') {
          return _homeForRole(role);
        }
        if (location.startsWith('/researcher') && role != 'researcher') {
          return _homeForRole(role);
        }
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const SplashRoleScreen(),
      ),
      GoRoute(
        path: '/login/athlete',
        builder: (context, state) => const AthleteLoginScreen(),
      ),
      GoRoute(
        path: '/invite/:token',
        builder: (context, state) => AthleteLoginScreen(
          inviteToken: state.pathParameters['token'],
        ),
      ),
      GoRoute(
        path: '/login/therapist',
        builder: (context, state) => const TherapistLoginScreen(),
      ),
      GoRoute(
        path: '/login/researcher',
        builder: (context, state) => const ResearcherLoginScreen(),
      ),
      GoRoute(
        path: '/athlete',
        builder: (context, state) => const AthleteShell(),
      ),
      GoRoute(
        path: '/therapist',
        builder: (context, state) => const TherapistShell(),
      ),
      GoRoute(
        path: '/researcher',
        builder: (context, state) => const ResearcherShell(),
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Text('Page not found: ${state.matchedLocation}'),
      ),
    ),
  );
});
