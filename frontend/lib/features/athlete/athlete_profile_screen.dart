import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api_client.dart';
import '../../core/auth_state.dart';
import '../../core/file_download_service.dart';
import '../../core/toast_service.dart';

class AthleteProfileScreen extends ConsumerStatefulWidget {
  const AthleteProfileScreen({super.key});

  @override
  ConsumerState<AthleteProfileScreen> createState() => _AthleteProfileScreenState();
}

class _AthleteProfileScreenState extends ConsumerState<AthleteProfileScreen> {
  final _formKey = GlobalKey<FormState>();

  String _athleteId = '';
  final _nameController = TextEditingController(text: 'Athlete');
  final _emailController = TextEditingController(text: '');
  final _phoneController = TextEditingController(text: '+1 (555) 234-5678');
  final _conditionController = TextEditingController(text: 'ACL Reconstruction');
  final _weekController = TextEditingController(text: '6');

  // Backups for cancel functionality
  String _savedName = 'Athlete';
  String _savedEmail = '';
  String _savedPhone = '+1 (555) 234-5678';
  String _savedCondition = 'ACL Reconstruction';
  String _savedWeek = '6';
  String? _savedAvatarAsset;

  bool _pushNotifications = true;
  bool _isSaving = false;
  bool _isEditing = false;
  bool _isDownloadingPdf = false;

  // Selected avatar asset (null = dummy placeholder)
  String? _selectedAvatarAsset;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final res = await ApiClient.get('/api/v1/athletes/me');
      if (res.statusCode == 200) {
        final profile = json.decode(res.body);
        final id = profile['id']?.toString() ?? profile['_id']?.toString() ?? '';
        final sport = profile['sport']?.toString() ?? 'ACL Reconstruction';
        final week = (profile['recovery_week'] ?? 1).toString();
        if (mounted) {
          setState(() {
            _athleteId = id;
            _conditionController.text = sport;
            _savedCondition = sport;
            _weekController.text = week;
            _savedWeek = week;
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
      _savedCondition = _conditionController.text;
      _savedWeek = _weekController.text;
      _savedAvatarAsset = _selectedAvatarAsset;
      _isEditing = true;
    });
    ToastService.show(
      context,
      'Edit mode activated. You can now edit your details below.',
      type: ToastType.info,
    );
  }

  void _cancelEditing() {
    setState(() {
      _nameController.text = _savedName;
      _emailController.text = _savedEmail;
      _phoneController.text = _savedPhone;
      _conditionController.text = _savedCondition;
      _weekController.text = _savedWeek;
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

    if (_athleteId.isNotEmpty) {
      try {
        final body = {
          'sport': _conditionController.text.trim(),
          'recovery_week': int.tryParse(_weekController.text.trim()) ?? 1,
        };
        await ApiClient.put('/api/v1/athletes/$_athleteId', body: body);
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _savedName = _nameController.text;
        _savedEmail = _emailController.text;
        _savedPhone = _phoneController.text;
        _savedCondition = _conditionController.text;
        _savedWeek = _weekController.text;
        _savedAvatarAsset = _selectedAvatarAsset;
        _isSaving = false;
        _isEditing = false;
      });
      ToastService.show(
        context,
        'Profile updated successfully!',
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
                            color: _selectedAvatarAsset == null ? const Color(0xFF0D9488) : const Color(0xFFCBD5E1),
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

                // Option 2: Athlete Avatar
                GestureDetector(
                  onTap: () {
                    setState(() => _selectedAvatarAsset = 'assets/athlete_avatar.png');
                    Navigator.of(ctx).pop();
                    ToastService.show(context, 'Athlete avatar selected', type: ToastType.success);
                  },
                  child: Column(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _selectedAvatarAsset == 'assets/athlete_avatar.png' ? const Color(0xFF0D9488) : const Color(0xFFCBD5E1),
                            width: _selectedAvatarAsset == 'assets/athlete_avatar.png' ? 3 : 1,
                          ),
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            'assets/athlete_avatar.png',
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

                // Option 3: Therapist Avatar
                GestureDetector(
                  onTap: () {
                    setState(() => _selectedAvatarAsset = 'assets/therapist_avatar.png');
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
                            color: _selectedAvatarAsset == 'assets/therapist_avatar.png' ? const Color(0xFF0D9488) : const Color(0xFFCBD5E1),
                            width: _selectedAvatarAsset == 'assets/therapist_avatar.png' ? 3 : 1,
                          ),
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            'assets/therapist_avatar.png',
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
        content: const Text('Are you sure you want to sign out of your athlete account?'),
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
                          color: _isEditing ? const Color(0xFF0D9488) : const Color(0xFFE8F6F3),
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
                                color: const Color(0xFFE8F6F3),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: _isEditing ? const Color(0xFF0D9488) : const Color(0xFFC7EBDD),
                                  width: _isEditing ? 2.5 : 1.5,
                                ),
                              ),
                              child: ClipOval(
                                child: _selectedAvatarAsset != null
                                    ? Image.asset(
                                        _selectedAvatarAsset!,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => const Center(
                                          child: Icon(Icons.person_rounded, size: 48, color: Color(0xFF0D9488)),
                                        ),
                                      )
                                    : const Center(
                                        child: Icon(
                                          Icons.person_rounded,
                                          size: 48,
                                          color: Color(0xFF0D9488),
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
                          color: const Color(0xFF07374A),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.shield_outlined, color: Color(0xFF10B981), size: 14),
                            SizedBox(width: 6),
                            Text(
                              'Athlete Account',
                              style: TextStyle(
                                color: Colors.white,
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

                const SizedBox(height: 28),

                // Card 1: Personal Information Form Container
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
                        'Personal Information',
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

                      // Email Address
                      const Text(
                        'Email Address',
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

                      // Injury Condition & Recovery Week Row
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Injury Condition',
                                  style: TextStyle(
                                    color: Color(0xFF072436),
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                TextFormField(
                                  controller: _conditionController,
                                  enabled: _isEditing,
                                  style: const TextStyle(fontSize: 13, color: Color(0xFF072436)),
                                  decoration: InputDecoration(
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
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 1,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Recovery Week',
                                  style: TextStyle(
                                    color: Color(0xFF072436),
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                TextFormField(
                                  controller: _weekController,
                                  enabled: _isEditing,
                                  textAlign: TextAlign.center,
                                  keyboardType: TextInputType.number,
                                  style: const TextStyle(fontSize: 14, color: Color(0xFF072436), fontWeight: FontWeight.bold),
                                  decoration: InputDecoration(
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
                        ],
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
                              backgroundColor: const Color(0xFF0D9488),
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
                                  'Exercise reminders & therapist updates',
                                  style: TextStyle(
                                    color: Color(0xFF64748B),
                                    fontSize: 12,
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

                // Card 3: Clinical PDF Report Download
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
                        'Rehabilitation Documents',
                        style: TextStyle(
                          color: Color(0xFF072436),
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Official PDF progress summary with sensor analytics and pain logs.',
                        style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: OutlinedButton.icon(
                          onPressed: _isDownloadingPdf
                              ? null
                              : () async {
                                  if (_athleteId.isEmpty) {
                                    ToastService.show(context, 'Athlete ID not available', type: ToastType.error);
                                    return;
                                  }
                                  setState(() => _isDownloadingPdf = true);
                                  ToastService.show(
                                    context,
                                    'Generating and downloading PDF report...',
                                    type: ToastType.info,
                                  );
                                  try {
                                    await FileDownloadService.downloadAndSharePdf(_athleteId);
                                    if (context.mounted) {
                                      ToastService.show(
                                        context,
                                        'PDF Report downloaded & opened successfully!',
                                        type: ToastType.success,
                                      );
                                    }
                                  } catch (e) {
                                    if (context.mounted) {
                                      ToastService.show(context, 'Failed to download report: $e', type: ToastType.error);
                                    }
                                  } finally {
                                    if (mounted) setState(() => _isDownloadingPdf = false);
                                  }
                                },
                          icon: _isDownloadingPdf
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0D9488)),
                                )
                              : const Icon(Icons.picture_as_pdf_rounded, color: Color(0xFF0D9488), size: 20),
                          label: Text(
                            _isDownloadingPdf ? 'Downloading...' : 'Download My Report (PDF)',
                            style: const TextStyle(
                              color: Color(0xFF0D9488),
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: const Color(0xFFE8F6F3),
                            side: const BorderSide(color: Color(0xFFC7EBDD)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                        ),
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
