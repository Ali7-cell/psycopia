import 'package:flutter/material.dart';
import 'researcher_dashboard_screen.dart';
import 'researcher_export_screen.dart';
import 'researcher_profile_screen.dart';

class ResearcherShell extends StatefulWidget {
  final int initialTab;
  const ResearcherShell({super.key, this.initialTab = 0});

  @override
  State<ResearcherShell> createState() => _ResearcherShellState();
}

class _ResearcherShellState extends State<ResearcherShell> {
  late int _currentIndex;
  int _refreshTick = 0;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialTab;
  }

  void _selectTab(int idx) {
    setState(() {
      _currentIndex = idx;
      _refreshTick++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      ResearcherDashboardScreen(
        refreshTick: _currentIndex == 0 ? _refreshTick : -1,
        onStudyGroupChanged: () => setState(() => _refreshTick++),
      ),
      ResearcherExportScreen(
        refreshTick: _currentIndex == 1 ? _refreshTick : -1,
      ),
      ResearcherProfileScreen(
        refreshTick: _currentIndex == 2 ? _refreshTick : -1,
      ),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: screens,
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(
            top: BorderSide(color: Color(0xFFE2E8F0), width: 1),
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildNavItem(
                  index: 0,
                  icon: Icons.dashboard_outlined,
                  activeIcon: Icons.dashboard_rounded,
                  label: 'Dashboard',
                ),
                _buildNavItem(
                  index: 1,
                  icon: Icons.file_download_outlined,
                  activeIcon: Icons.file_download_rounded,
                  label: 'Data Export',
                ),
                _buildNavItem(
                  index: 2,
                  icon: Icons.person_outline_rounded,
                  activeIcon: Icons.person_rounded,
                  label: 'Profile',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required String label,
  }) {
    final isSelected = _currentIndex == index;
    final color = isSelected ? const Color(0xFF0D9488) : const Color(0xFF94A3B8);

    return InkWell(
      onTap: () => _selectTab(index),
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isSelected ? activeIcon : icon,
              color: color,
              size: 24,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 11.5,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
