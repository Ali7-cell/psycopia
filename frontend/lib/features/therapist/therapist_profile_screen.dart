import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api_client.dart';
import '../../core/app_colors.dart';
import '../../core/auth_state.dart';
import '../../core/toast_service.dart';

class TherapistProfileScreen extends ConsumerStatefulWidget {
  final int refreshTick;

  const TherapistProfileScreen({super.key, this.refreshTick = 0});

  @override
  ConsumerState<TherapistProfileScreen> createState() => _TherapistProfileScreenState();
}

class _TherapistProfileScreenState extends ConsumerState<TherapistProfileScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _specialtyController = TextEditingController(text: 'Orthopedic Physical Therapy & ACL Rehab');

  String _savedName = '';
  String _savedEmail = '';
  String _savedPhone = '';
  String _savedSpecialty = 'Orthopedic Physical Therapy & ACL Rehab';
  String? _savedAvatarAsset;
  int _activePatientCount = 0;

  bool _pushNotifications = true;
  bool _isSaving = false;
  bool _isEditing = false;

  String? _selectedAvatarAsset;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void didUpdateWidget(covariant TherapistProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isEditing && widget.refreshTick >= 0 && widget.refreshTick != oldWidget.refreshTick) {
      _loadProfile();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _specialtyController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    try {
      final results = await Future.wait([
        ApiClient.get('/api/v1/therapist/me'),
        ApiClient.get('/api/v1/therapist/patients'),
      ]);
      int patientCount = _activePatientCount;
      if (results[1].statusCode == 200) {
        final patBody = json.decode(results[1].body);
        patientCount = ((patBody['count'] ?? (patBody['data'] as List?)?.length ?? 0) as num).toInt();
      }
      if (results[0].statusCode == 200) {
        final profile = json.decode(results[0].body);
        final name = profile['full_name']?.toString() ?? 'Therapist';
        final email = profile['email']?.toString() ?? '';
        final spec = profile['specialty']?.toString() ?? 'Orthopedic Physical Therapy & ACL Rehab';
        final phone = profile['phone']?.toString() ?? '';
        if (mounted) {
          setState(() {
            _nameController.text = name;
            _savedName = name;
            _emailController.text = email;
            _savedEmail = email;
            _specialtyController.text = spec;
            _savedSpecialty = spec;
            _phoneController.text = phone;
            _savedPhone = phone;
            _activePatientCount = patientCount;
          });
        }
      }
    } catch (_) {}
  }

  void _startEditing() {
    setState(() {
      _savedName = _nameController.text;
      _savedEmail = _emailController.text;
      _savedPhone = _phoneController.text;
      _savedSpecialty = _specialtyController.text;
      _savedAvatarAsset = _selectedAvatarAsset;
      _isEditing = true;
    });
    ToastService.show(
      context,
      'Edit mode activated. You can now edit therapist credentials below.',
      type: ToastType.info,
    );
  }

  void _cancelEditing() {
    setState(() {
      _nameController.text = _savedName;
      _emailController.text = _savedEmail;
      _phoneController.text = _savedPhone;
      _specialtyController.text = _savedSpecialty;
      _selectedAvatarAsset = _savedAvatarAsset;
      _isEditing = false;
    });
    ToastService.show(
      context,
      'Changes discarded.',
      type: ToastType.info,
    );
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    try {
      final body = {
        'full_name': _nameController.text.trim(),
        'specialty': _specialtyController.text.trim(),
        'phone': _phoneController.text.trim(),
      };
      await ApiClient.put('/api/v1/therapist/me', body: body);
    } catch (_) {}

    if (mounted) {
      setState(() {
        _savedName = _nameController.text;
        _savedEmail = _emailController.text;
        _savedPhone = _phoneController.text;
        _savedSpecialty = _specialtyController.text;
        _savedAvatarAsset = _selectedAvatarAsset;
        _isSaving = false;
        _isEditing = false;
      });
      ToastService.show(
        context,
        'Therapist credentials updated successfully!',
        type: ToastType.success,
      );
    }
  }

  void _toggleEditOrSaveMode() {
    if (!_isEditing) {
      _startEditing();
    } else {
      _saveProfile();
    }
  }

  void _showAvatarPickerModal() {
    if (!_isEditing) {
      ToastService.show(
        context,
        'Click top pencil icon to edit profile and photo.',
        type: ToastType.info,
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Select Profile Picture',
              style: TextStyle(
                color: Color(0xFF072436),
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Choose an avatar or set default dummy picture',
              style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                // Option 1: Dummy Picture Placeholder
                GestureDetector(
                  onTap: () {
                    setState(() => _selectedAvatarAsset = null);
                    Navigator.of(ctx).pop();
                    ToastService.show(context, 'Set default dummy picture', type: ToastType.success);
                  },
                  child: Column(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _selectedAvatarAsset == null ? const Color(0xFF07374A) : const Color(0xFFCBD5E1),
                            width: _selectedAvatarAsset == null ? 3 : 1,
                          ),
                        ),
                        child: const Icon(Icons.person_rounded, color: Color(0xFF64748B), size: 36),
                      ),
                      const SizedBox(height: 6),
                      const Text('Dummy Pic', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),

                // Option 2: Therapist Avatar
                GestureDetector(
                  onTap: () {
                    setState(() => _selectedAvatarAsset = AppColors.therapistAvatarAsset);
                    Navigator.of(ctx).pop();
                    ToastService.show(context, 'Therapist avatar selected', type: ToastType.success);
                  },
                  child: Column(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _selectedAvatarAsset == AppColors.therapistAvatarAsset ? const Color(0xFF07374A) : const Color(0xFFCBD5E1),
                            width: _selectedAvatarAsset == AppColors.therapistAvatarAsset ? 3 : 1,
                          ),
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            AppColors.therapistAvatarAsset,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Icon(Icons.person_rounded, size: 36),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text('Avatar 1', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),

                // Option 3: Athlete Avatar
                GestureDetector(
                  onTap: () {
                    setState(() => _selectedAvatarAsset = AppColors.athleteAvatarAsset);
                    Navigator.of(ctx).pop();
                    ToastService.show(context, 'Avatar selected', type: ToastType.success);
                  },
                  child: Column(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _selectedAvatarAsset == AppColors.athleteAvatarAsset ? const Color(0xFF07374A) : const Color(0xFFCBD5E1),
                            width: _selectedAvatarAsset == AppColors.athleteAvatarAsset ? 3 : 1,
                          ),
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            AppColors.athleteAvatarAsset,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Icon(Icons.person_rounded, size: 36),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text('Avatar 2', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  void _showLogoutDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Log Out', style: TextStyle(color: Color(0xFF072436), fontWeight: FontWeight.bold)),
        content: const Text('Are you sure you want to sign out of your practitioner profile?'),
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
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
            child: const Text('Log Out', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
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
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Centered Profile Title with Pencil/Save Icon
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'Profile',
                      style: TextStyle(
                        color: Color(0xFF072436),
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: _isSaving ? null : _toggleEditOrSaveMode,
                      borderRadius: BorderRadius.circular(20),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: _isEditing ? const Color(0xFF07374A) : const Color(0xFFE8F6F3),
                          shape: BoxShape.circle,
                        ),
                        child: _isSaving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : Icon(
                                _isEditing ? Icons.check_rounded : Icons.edit_outlined,
                                size: 18,
                                color: _isEditing ? Colors.white : const Color(0xFF0D9488),
                              ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 28),

                // Centered Top Avatar & Name
                Center(
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: _showAvatarPickerModal,
                        child: Stack(
                          children: [
                            Container(
                              width: 90,
                              height: 90,
                              decoration: BoxDecoration(
                                color: const Color(0xFF07374A),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: _isEditing ? const Color(0xFF0D9488) : const Color(0xFF07374A),
                                  width: _isEditing ? 2.5 : 1.5,
                                ),
                              ),
                              child: ClipOval(
                                child: _selectedAvatarAsset != null
                                    ? Image.asset(
                                        _selectedAvatarAsset!,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => const Center(
                                          child: Icon(Icons.person_rounded, size: 48, color: Colors.white),
                                        ),
                                      )
                                    : const Center(
                                        child: Icon(
                                          Icons.person_rounded,
                                          size: 48,
                                          color: Colors.white,
                                        ),
                                      ),
                              ),
                            ),
                            if (_isEditing)
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF0D9488),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.camera_alt_rounded,
                                    color: Colors.white,
                                    size: 14,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _nameController.text,
                        style: const TextStyle(
                          color: Color(0xFF072436),
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _emailController.text,
                        style: const TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE8F6F3),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.shield_outlined, color: Color(0xFF0D9488), size: 14),
                            SizedBox(width: 6),
                            Text(
                              'Therapist (Physical Therapy)',
                              style: TextStyle(
                                color: Color(0xFF0D9488),
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Current Caseload Summary Card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: const BoxDecoration(
                          color: Color(0xFF07374A),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.groups_outlined,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Current\nCaseload',
                              style: TextStyle(
                                color: Color(0xFF072436),
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                height: 1.2,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Active assigned\nathletes',
                              style: TextStyle(
                                color: Color(0xFF64748B),
                                fontSize: 12,
                                height: 1.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          children: [
                            Text(
                              '$_activePatientCount Active',
                              style: const TextStyle(
                                color: Color(0xFF0D9488),
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const Text(
                              'Patients',
                              style: TextStyle(
                                color: Color(0xFF0D9488),
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                // Card 1: Practitioner Details Container
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Practitioner Details',
                        style: TextStyle(
                          color: Color(0xFF072436),
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Full Name
                      const Text(
                        'Full Name',
                        style: TextStyle(
                          color: Color(0xFF072436),
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _nameController,
                        enabled: _isEditing,
                        style: const TextStyle(fontSize: 14, color: Color(0xFF072436)),
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.person_outline_rounded, color: Color(0xFF94A3B8), size: 18),
                          filled: true,
                          fillColor: _isEditing ? const Color(0xFFF8FAFC) : const Color(0xFFF1F5F9),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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

                      const SizedBox(height: 14),

                      // Clinical Email
                      const Text(
                        'Clinical Email',
                        style: TextStyle(
                          color: Color(0xFF072436),
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _emailController,
                        enabled: _isEditing,
                        style: const TextStyle(fontSize: 14, color: Color(0xFF072436)),
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.email_outlined, color: Color(0xFF94A3B8), size: 18),
                          filled: true,
                          fillColor: _isEditing ? const Color(0xFFF8FAFC) : const Color(0xFFF1F5F9),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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

                      const SizedBox(height: 14),

                      // Phone Number
                      const Text(
                        'Phone Number',
                        style: TextStyle(
                          color: Color(0xFF072436),
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _phoneController,
                        enabled: _isEditing,
                        style: const TextStyle(fontSize: 14, color: Color(0xFF072436)),
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.phone_outlined, color: Color(0xFF94A3B8), size: 18),
                          filled: true,
                          fillColor: _isEditing ? const Color(0xFFF8FAFC) : const Color(0xFFF1F5F9),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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

                      const SizedBox(height: 14),

                      // Clinical Specialty Focus
                      const Text(
                        'Clinical Specialty',
                        style: TextStyle(
                          color: Color(0xFF072436),
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _specialtyController,
                        enabled: _isEditing,
                        style: const TextStyle(fontSize: 14, color: Color(0xFF072436)),
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.work_outline_rounded, color: Color(0xFF94A3B8), size: 18),
                          filled: true,
                          fillColor: _isEditing ? const Color(0xFFF8FAFC) : const Color(0xFFF1F5F9),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                  ),
                ),

                // Save / Cancel Action Buttons (Shown ONLY when pencil is clicked and edit mode is active)
                if (_isEditing) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: OutlinedButton(
                            onPressed: _isSaving ? null : _cancelEditing,
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Color(0xFFCBD5E1)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                            child: const Text(
                              'Cancel',
                              style: TextStyle(
                                color: Color(0xFF64748B),
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            onPressed: _isSaving ? null : _saveProfile,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF07374A),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                            child: _isSaving
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                  )
                                : const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.check_rounded, size: 18, color: Colors.white),
                                      SizedBox(width: 6),
                                      Text(
                                        'Save Changes',
                                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 18),

                // Card 2: Notification Preferences
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Notification Preferences',
                        style: TextStyle(
                          color: Color(0xFF072436),
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: const BoxDecoration(
                              color: Color(0xFFE8F6F3),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.notifications_none_rounded,
                              color: Color(0xFF0D9488),
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 14),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Push Notifications',
                                  style: TextStyle(
                                    color: Color(0xFF072436),
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Patient alerts & assessment\nreminders',
                                  style: TextStyle(
                                    color: Color(0xFF64748B),
                                    fontSize: 12,
                                    height: 1.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: _pushNotifications,
                            activeThumbColor: Colors.white,
                            activeTrackColor: const Color(0xFF0D9488),
                            onChanged: (val) => setState(() => _pushNotifications = val),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Log Out Pill Button
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: OutlinedButton(
                    onPressed: _showLogoutDialog,
                    style: OutlinedButton.styleFrom(
                      backgroundColor: const Color(0xFFFEF2F2),
                      side: const BorderSide(color: Color(0xFFFCA5A5)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(26),
                      ),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.logout_rounded, color: Color(0xFFEF4444), size: 18),
                        SizedBox(width: 8),
                        Text(
                          'Log Out',
                          style: TextStyle(
                            color: Color(0xFFEF4444),
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
