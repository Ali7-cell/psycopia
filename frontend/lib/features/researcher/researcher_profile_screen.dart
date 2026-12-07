import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api_client.dart';
import '../../core/app_colors.dart';
import '../../core/auth_state.dart';
import '../../core/toast_service.dart';

class ResearcherProfileScreen extends ConsumerStatefulWidget {
  final int refreshTick;

  const ResearcherProfileScreen({super.key, this.refreshTick = 0});

  @override
  ConsumerState<ResearcherProfileScreen> createState() => _ResearcherProfileScreenState();
}

class _ResearcherProfileScreenState extends ConsumerState<ResearcherProfileScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _institutionController = TextEditingController(text: 'Dept. of Clinical Rehabilitation & Biomechanics');
  final _irbController = TextEditingController(text: 'IRB-2026-904-ACL');

  bool _isEditing = false;
  bool _isSaving = false;
  bool _studyAlerts = true;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void didUpdateWidget(covariant ResearcherProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isEditing && widget.refreshTick >= 0 && widget.refreshTick != oldWidget.refreshTick) {
      _loadProfile();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _institutionController.dispose();
    _irbController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    try {
      final res = await ApiClient.get('/api/v1/researcher/me');
      if (res.statusCode == 200) {
        final profile = json.decode(res.body);
        final name = profile['full_name']?.toString() ?? 'Researcher';
        final email = profile['email']?.toString() ?? '';
        if (mounted) {
          setState(() {
            _nameController.text = name;
            _emailController.text = email;
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _saveProfile() async {
    setState(() => _isSaving = true);

    try {
      final body = {
        'full_name': _nameController.text.trim(),
        'email': _emailController.text.trim(),
      };
      final res = await ApiClient.put('/api/v1/researcher/me', body: body);
      if (res.statusCode != 200) {
        throw ApiException.fromResponse(res);
      }
      if (mounted) {
        setState(() {
          _isSaving = false;
          _isEditing = false;
        });
        ToastService.show(context, 'Researcher credentials updated successfully!', type: ToastType.success);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ToastService.show(context, ApiClient.formatError(e), type: ToastType.error);
      }
    }
  }

  void _showLogoutDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Log Out', style: TextStyle(color: Color(0xFF072436), fontWeight: FontWeight.bold)),
        content: const Text('Are you sure you want to log out of the Psycopia Researcher Portal?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B))),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await ref.read(authProvider.notifier).logout();
              if (mounted) {
                context.go('/');
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            child: const Text('Log Out'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              const Text(
                'Researcher Profile',
                style: TextStyle(
                  color: Color(0xFF072436),
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 20),

              // Avatar & Role Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    Stack(
                      children: [
                        Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFF0D9488), width: 2.5),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(2.0),
                            child: ClipOval(
                              child: Image.asset(
                                AppColors.researcherAvatarAsset,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const Icon(
                                  Icons.science_rounded,
                                  size: 32,
                                  color: Color(0xFF0D9488),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _nameController.text,
                            style: const TextStyle(
                              color: Color(0xFF072436),
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Principal Investigator / Ph.D.',
                            style: TextStyle(
                              color: Color(0xFF0D9488),
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _emailController.text,
                            style: const TextStyle(
                              color: Color(0xFF64748B),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // Profile Details & Edit Section
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Investigator Information',
                    style: TextStyle(
                      color: Color(0xFF072436),
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    icon: Icon(_isEditing ? Icons.close_rounded : Icons.edit_outlined, color: const Color(0xFF0D9488), size: 20),
                    onPressed: () => setState(() => _isEditing = !_isEditing),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildTextField('Full Name & Title', _nameController),
                    const SizedBox(height: 14),
                    _buildTextField('Institutional Email', _emailController),
                    const SizedBox(height: 14),
                    _buildTextField('Affiliation / Department', _institutionController),
                    const SizedBox(height: 14),
                    _buildTextField('IRB Approval Identifier', _irbController),
                  ],
                ),
              ),

              if (_isEditing) ...[
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: _isSaving ? null : _saveProfile,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0D9488),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : const Text('Save Profile Updates', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  ),
                ),
              ],

              const SizedBox(height: 20),

              // Study Alerts Notification Toggle
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        color: Color(0xFFE8F6F3),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.notifications_active_outlined, color: Color(0xFF0D9488), size: 20),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Adverse Event & Milestone Alerts', style: TextStyle(color: Color(0xFF072436), fontWeight: FontWeight.bold, fontSize: 13.5)),
                          SizedBox(height: 2),
                          Text('Real-time alerts for pain spikes (>7/10)', style: TextStyle(color: Color(0xFF64748B), fontSize: 11.5)),
                        ],
                      ),
                    ),
                    Switch(
                      value: _studyAlerts,
                      activeThumbColor: Colors.white,
                      activeTrackColor: const Color(0xFF0D9488),
                      onChanged: (v) => setState(() => _studyAlerts = v),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 28),

              // Logout Button
              SizedBox(
                width: double.infinity,
                height: 50,
                child: OutlinedButton(
                  onPressed: _showLogoutDialog,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: const Color(0xFFFEF2F2),
                    side: const BorderSide(color: Color(0xFFFCA5A5)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.logout_rounded, color: Color(0xFFEF4444), size: 18),
                      SizedBox(width: 8),
                      Text('Log Out of Researcher Portal', style: TextStyle(color: Color(0xFFEF4444), fontWeight: FontWeight.bold, fontSize: 14)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextField(String label, TextEditingController controller) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Color(0xFF072436), fontSize: 12.5, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          enabled: _isEditing,
          style: const TextStyle(fontSize: 13.5, color: Color(0xFF072436)),
          decoration: InputDecoration(
            filled: true,
            fillColor: _isEditing ? const Color(0xFFF8FAFC) : const Color(0xFFF1F5F9),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            disabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(color: Color(0xFFF1F5F9)),
            ),
          ),
        ),
      ],
    );
  }
}
