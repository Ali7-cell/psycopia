import 'package:flutter/material.dart';
import '../../core/app_colors.dart';
import 'caseload_progress_screen.dart';
import 'clinical_assessments_screen.dart';
import 'therapist_dashboard_screen.dart';
import 'therapist_profile_screen.dart';

class TherapistShell extends StatefulWidget {
  const TherapistShell({super.key});

  @override
  State<TherapistShell> createState() => _TherapistShellState();
}

class _TherapistShellState extends State<TherapistShell> {
  int _currentIndex = 0;
  int _refreshTick = 0;

  void _triggerRefresh([int? index]) {
    setState(() {
      if (index != null) _currentIndex = index;
      _refreshTick++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      TherapistDashboardScreen(
        refreshTick: _currentIndex == 0 ? _refreshTick : -1,
        onRosterUpdated: () => setState(() => _refreshTick++),
      ),
      ClinicalAssessmentsScreen(
        refreshTick: _currentIndex == 1 ? _refreshTick : -1,
      ),
      CaseloadProgressScreen(
        refreshTick: _currentIndex == 2 ? _refreshTick : -1,
      ),
      TherapistProfileScreen(
        refreshTick: _currentIndex == 3 ? _refreshTick : -1,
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
          selectedItemColor: AppColors.navy,
          unselectedItemColor: AppColors.textMuted,
          selectedFontSize: 11,
          unselectedFontSize: 11,
          selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold),
          elevation: 0,
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.groups_outlined, size: 25),
              activeIcon: Icon(Icons.groups_rounded, size: 27),
              label: 'Screening',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.assignment_turned_in_outlined, size: 24),
              activeIcon: Icon(Icons.assignment_turned_in_rounded, size: 26),
              label: 'Assessments',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.bar_chart_rounded, size: 25),
              activeIcon: Icon(Icons.bar_chart_rounded, size: 27),
              label: 'Analytics',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.person_outline_rounded, size: 25),
              activeIcon: Icon(Icons.person_rounded, size: 27),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}
