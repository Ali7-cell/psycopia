import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_colors.dart';
import '../../core/user_role.dart';

class SplashRoleScreen extends StatefulWidget {
  const SplashRoleScreen({super.key});

  @override
  State<SplashRoleScreen> createState() => _SplashRoleScreenState();
}

class _SplashRoleScreenState extends State<SplashRoleScreen> {
  bool _showSplash = true;
  UserRole _selectedRole = UserRole.athlete;

  Timer? _splashTimer;

  @override
  void initState() {
    super.initState();
    _splashTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) {
        setState(() {
          _showSplash = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _splashTimer?.cancel();
    super.dispose();
  }

  void _proceedToLogin() {
    switch (_selectedRole) {
      case UserRole.athlete:
        context.go('/login/athlete');
      case UserRole.therapist:
        context.go('/login/therapist');
      case UserRole.researcher:
        context.go('/login/researcher');
    }
  }

  Widget _buildRoleCircleCard({
    required UserRole role,
    required String title,
    required String imageAsset,
    required VoidCallback onTap,
  }) {
    final isSelected = _selectedRole == role;
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected ? const Color(0xFF2C849B) : const Color(0xFFE2E8F0),
                    width: isSelected ? 3 : 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    )
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.all(3.0),
                  child: ClipOval(
                    child: Image.asset(
                      imageAsset,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Icon(
                        role == UserRole.athlete
                            ? Icons.directions_run_rounded
                            : role == UserRole.therapist
                                ? Icons.medical_services_rounded
                                : Icons.science_rounded,
                        size: 34,
                        color: const Color(0xFF2C849B),
                      ),
                    ),
                  ),
                ),
              ),
              if (isSelected)
                Positioned(
                  top: 2,
                  right: 2,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: const BoxDecoration(
                      color: Color(0xFF2C849B),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check,
                      size: 14,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: TextStyle(
              color: const Color(0xFF072436),
              fontSize: 14,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_showSplash) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: const Color(0xFF072436),
              borderRadius: BorderRadius.circular(26),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                )
              ],
            ),
            child: Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Image.asset(
                  AppColors.logoAsset,
                  width: 64,
                  height: 64,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const Text(
                    'P',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 36,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
              child: Column(
                children: [
                  const SizedBox(height: 30),

                  // Top Center Logo
                  Center(
                    child: Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: AppColors.navyDark,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          )
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Image.asset(
                          AppColors.logoAsset,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Image.network(AppColors.logoUrl, fit: BoxFit.cover),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 28),

                  // Header Titles
                  const Text(
                    'Welcome to Psycopia',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF072436),
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const SizedBox(
                    width: 280,
                    child: Text(
                      'Select your role to get started with your tailored experience.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 14,
                        height: 1.35,
                      ),
                    ),
                  ),

                  const Spacer(),

                  // 3 Circular Role Selection Cards
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _buildRoleCircleCard(
                        role: UserRole.athlete,
                        title: 'Athlete',
                        imageAsset: AppColors.athleteAvatarAsset,
                        onTap: () => setState(() => _selectedRole = UserRole.athlete),
                      ),
                      _buildRoleCircleCard(
                        role: UserRole.therapist,
                        title: 'Therapist',
                        imageAsset: AppColors.therapistAvatarAsset,
                        onTap: () => setState(() => _selectedRole = UserRole.therapist),
                      ),
                      _buildRoleCircleCard(
                        role: UserRole.researcher,
                        title: 'Researcher',
                        imageAsset: AppColors.researcherAvatarAsset,
                        onTap: () => setState(() => _selectedRole = UserRole.researcher),
                      ),
                    ],
                  ),

                  const Spacer(),

                  // Primary Button
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton(
                      onPressed: _proceedToLogin,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF072436),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(28),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Get started with ${_selectedRole == UserRole.athlete ? "Athlete" : _selectedRole == UserRole.therapist ? "Therapist" : "Researcher"}',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Icon(Icons.arrow_forward_rounded, size: 20),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Subtitle info
                  const Text(
                    'You can switch roles anytime from the login screen',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w400,
                    ),
                  ),

                  const SizedBox(height: 16),
                ],
              ),
            ),

            // Bottom Left Floating Logo Badge (Picture 1)
            Positioned(
              left: 20,
              bottom: 20,
              child: Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: Color(0xFF1E293B),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: Image.asset(
                      AppColors.logoAsset,
                      width: 28,
                      height: 28,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Text(
                        'N',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
