import 'package:flutter/material.dart';
import '../../core/app_colors.dart';
import 'athlete_dashboard_screen.dart';
import 'athlete_profile_screen.dart';
import 'pain_log_screen.dart';
import 'rehab_plan_screen.dart';
import 'recovery_progress_screen.dart';

class AthleteShell extends StatefulWidget {
  const AthleteShell({super.key});

  @override
  State<AthleteShell> createState() => _AthleteShellState();
}

class _AthleteShellState extends State<AthleteShell> {
  int _currentIndex = 0;
  int _refreshTick = 0;

  void _triggerRefresh([int? switchToIndex]) {
    setState(() {
      if (switchToIndex != null) {
        _currentIndex = switchToIndex;
      }
      _refreshTick++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      AthleteDashboardScreen(
        refreshTick: _currentIndex == 0 ? _refreshTick : -1,
        onNavigateToPainLog: () async {
          await Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const PainLogScreen()),
          );
          if (mounted) {
            _triggerRefresh();
          }
        },
        onNavigateToProgress: () => _triggerRefresh(2),
        onNavigateToRehabPlan: () => _triggerRefresh(1),
      ),
      RehabPlanScreen(
        refreshTick: _currentIndex == 1 ? _refreshTick : -1,
        onExerciseToggled: () => setState(() => _refreshTick++),
      ),
      RecoveryProgressScreen(
        refreshTick: _currentIndex == 2 ? _refreshTick : -1,
      ),
      AthleteProfileScreen(
        refreshTick: _currentIndex == 3 ? _refreshTick : -1,
        onProfileSaved: () => setState(() => _refreshTick++),
      ),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: screens,
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: const Border(top: BorderSide(color: AppColors.borderLight)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: (index) => _triggerRefresh(index),
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.white,
          selectedItemColor: AppColors.teal,
          unselectedItemColor: AppColors.textMuted,
          selectedFontSize: 11,
          unselectedFontSize: 11,
          selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold),
          elevation: 0,
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.grid_view_rounded, size: 24),
              activeIcon: Icon(Icons.grid_view_rounded, size: 26),
              label: 'Dashboard',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.fitness_center_rounded, size: 24),
              activeIcon: Icon(Icons.fitness_center_rounded, size: 26),
              label: 'Rehab Plan',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.trending_up_rounded, size: 24),
              activeIcon: Icon(Icons.trending_up_rounded, size: 26),
              label: 'Progress',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.person_rounded, size: 24),
              activeIcon: Icon(Icons.person_rounded, size: 26),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}
