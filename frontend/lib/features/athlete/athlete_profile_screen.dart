import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api_client.dart';
import '../../core/app_colors.dart';
import '../../core/auth_state.dart';
import '../../core/file_download_service.dart';
import '../../core/toast_service.dart';

class AthleteProfileScreen extends ConsumerStatefulWidget {
  final int refreshTick;
  final VoidCallback? onProfileSaved;

  const AthleteProfileScreen({
    super.key,
    this.refreshTick = 0,
    this.onProfileSaved,
  });

  @override
  ConsumerState<AthleteProfileScreen> createState() => _AthleteProfileScreenState();
}

class _AthleteProfileScreenState extends ConsumerState<AthleteProfileScreen> {
  final _formKey = GlobalKey<FormState>();

  String _athleteId = '';
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _ageController = TextEditingController();
  final _conditionController = TextEditingController();
  final _weekController = TextEditingController(text: '1');

  double _painSeverity = 0.0;
  final Set<String> _selectedPainRegions = {};
  static const List<String> _painRegionOptions = [
    'Knee (Patellar)',
    'Knee (Lateral)',
    'Knee (Medial)',
    'Hamstring',
    'Quadriceps',
    'Calf',
    'Ankle',
  ];

  int _progressPercent = 0;
  int _remainingPercent = 100;
  int _adherencePercent = 0;
  String? _dietPlan;

  // Backups for cancel functionality
  String _savedName = '';
  String _savedEmail = '';
  String _savedPhone = '';
  String _savedAge = '';
  String _savedCondition = '';
  String _savedWeek = '1';
  double _savedPainSeverity = 0.0;
  Set<String> _savedPainRegions = {};
  String? _savedAvatarAsset;

  bool _pushNotifications = true;
  bool _isSaving = false;
  bool _isEditing = false;
  bool _isDownloadingPdf = false;

  String? _selectedAvatarAsset;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void didUpdateWidget(covariant AthleteProfileScreen oldWidget) {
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
    _ageController.dispose();
    _conditionController.dispose();
    _weekController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    try {
      final results = await Future.wait([
        ApiClient.get('/api/v1/athletes/me'),
        ApiClient.get('/api/v1/auth/me'),
      ]);

      Map<String, dynamic> userJson = {};
      if (results[1].statusCode == 200) {
        userJson = Map<String, dynamic>.from(json.decode(results[1].body) as Map);
      }

      if (results[0].statusCode == 200) {
        final profile = Map<String, dynamic>.from(json.decode(results[0].body) as Map);
        final id = (profile['id'] ?? profile['_id'] ?? '').toString();
        final fullName = (profile['full_name'] ?? userJson['full_name'] ?? 'Athlete').toString();
        final email = (profile['email'] ?? userJson['email'] ?? '').toString();
        final phone = (profile['phone'] ?? userJson['phone'] ?? '').toString();
        final age = profile['age'] != null ? profile['age'].toString() : '';
        final sport = (profile['sport'] ?? 'ACL Rehabilitation').toString();
        final week = (profile['recovery_week'] ?? 1).toString();
        final painSev = ((profile['pain_severity'] ?? 0) as num).toDouble().clamp(0.0, 10.0);
        final rawLoc = (profile['pain_locations'] ?? '').toString();
        final parsedRegions = rawLoc
            .split(',')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toSet();

        if (mounted) {
          setState(() {
            _athleteId = id;
            _nameController.text = fullName;
            _savedName = fullName;
            _emailController.text = email;
            _savedEmail = email;
            _phoneController.text = phone;
            _savedPhone = phone;
            _ageController.text = age;
            _savedAge = age;
            _conditionController.text = sport;
            _savedCondition = sport;
            _weekController.text = week;
            _savedWeek = week;
            _painSeverity = painSev;
            _savedPainSeverity = painSev;
            _selectedPainRegions
              ..clear()
              ..addAll(parsedRegions);
            _savedPainRegions = Set<String>.from(parsedRegions);
            _progressPercent = ((profile['progress_percent'] ?? 0) as num).toInt();
            _remainingPercent = ((profile['remaining_percent'] ?? (100 - _progressPercent)) as num).toInt();
            _adherencePercent = ((profile['adherence_percent'] ?? 0) as num).toInt();
            _dietPlan = profile['diet_plan']?.toString();
          });
        }
      } else if (userJson.isNotEmpty && mounted) {
        setState(() {
          _nameController.text = (userJson['full_name'] ?? 'Athlete').toString();
          _emailController.text = (userJson['email'] ?? '').toString();
          _phoneController.text = (userJson['phone'] ?? '').toString();
        });
      }
    } catch (_) {}
  }

  void _startEditing() {
    setState(() {
      _savedName = _nameController.text;
      _savedEmail = _emailController.text;
      _savedPhone = _phoneController.text;
      _savedAge = _ageController.text;
      _savedCondition = _conditionController.text;
      _savedWeek = _weekController.text;
      _savedPainSeverity = _painSeverity;
      _savedPainRegions = Set<String>.from(_selectedPainRegions);
      _savedAvatarAsset = _selectedAvatarAsset;
      _isEditing = true;
    });
    ToastService.show(
      context,
      'Edit mode active. Update your name, age, condition, or pain severity.',
      type: ToastType.info,
    );
  }

  void _cancelEditing() {
    setState(() {
      _nameController.text = _savedName;
      _emailController.text = _savedEmail;
      _phoneController.text = _savedPhone;
      _ageController.text = _savedAge;
      _conditionController.text = _savedCondition;
      _weekController.text = _savedWeek;
      _painSeverity = _savedPainSeverity;
      _selectedPainRegions
        ..clear()
        ..addAll(_savedPainRegions);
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
      final parsedAge = int.tryParse(_ageController.text.trim());
      final parsedWeek = (int.tryParse(_weekController.text.trim()) ?? 1).clamp(1, 104);
      final locationsStr = _selectedPainRegions.isEmpty ? null : _selectedPainRegions.join(', ');

      if (_athleteId.isNotEmpty) {
        final body = <String, dynamic>{
          'full_name': _nameController.text.trim(),
          'email': _emailController.text.trim(),
          'phone': _phoneController.text.trim(),
          'sport': _conditionController.text.trim().isEmpty
              ? 'ACL Rehabilitation'
              : _conditionController.text.trim(),
          'recovery_week': parsedWeek,
          'pain_severity': _painSeverity.round(),
          if (parsedAge != null) 'age': parsedAge,
          if (locationsStr != null) 'pain_locations': locationsStr,
        };
        final res = await ApiClient.put('/api/v1/athletes/$_athleteId', body: body);
        if (res.statusCode != 200) {
          throw ApiException.fromResponse(res);
        }
        final updated = Map<String, dynamic>.from(json.decode(res.body) as Map);
        _progressPercent = ((updated['progress_percent'] ?? _progressPercent) as num).toInt();
        _remainingPercent = ((updated['remaining_percent'] ?? (100 - _progressPercent)) as num).toInt();
        _adherencePercent = ((updated['adherence_percent'] ?? _adherencePercent) as num).toInt();
      } else {
        final res = await ApiClient.put('/api/v1/auth/me', body: {
          'full_name': _nameController.text.trim(),
          'email': _emailController.text.trim(),
          'phone': _phoneController.text.trim(),
        });
        if (res.statusCode != 200) {
          throw ApiException.fromResponse(res);
        }
      }

      widget.onProfileSaved?.call();

      if (mounted) {
        setState(() {
          _savedName = _nameController.text.trim();
          _savedEmail = _emailController.text.trim();
          _savedPhone = _phoneController.text.trim();
          _savedAge = _ageController.text.trim();
          _savedCondition = _conditionController.text.trim();
          _savedWeek = parsedWeek.toString();
          _weekController.text = parsedWeek.toString();
          _savedPainSeverity = _painSeverity;
          _savedPainRegions = Set<String>.from(_selectedPainRegions);
          _savedAvatarAsset = _selectedAvatarAsset;
          _isSaving = false;
          _isEditing = false;
        });
        ToastService.show(
          context,
          'Profile & pain details saved to cloud!',
          type: ToastType.success,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ToastService.show(
          context,
          ApiClient.formatError(e),
          type: ToastType.error,
        );
      }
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
        'Tap top pencil icon to edit profile and avatar.',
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
              'Choose an avatar or default profile icon',
              style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                GestureDetector(
                  onTap: () {
                    setState(() => _selectedAvatarAsset = null);
                    Navigator.of(ctx).pop();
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
                      const Text('Default', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () {
                    setState(() => _selectedAvatarAsset = AppColors.athleteAvatarAsset);
                    Navigator.of(ctx).pop();
                  },
                  child: Column(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _selectedAvatarAsset == AppColors.athleteAvatarAsset ? const Color(0xFF0D9488) : const Color(0xFFCBD5E1),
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
                      const Text('Avatar 1', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () {
                    setState(() => _selectedAvatarAsset = AppColors.therapistAvatarAsset);
                    Navigator.of(ctx).pop();
                  },
                  child: Column(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _selectedAvatarAsset == AppColors.therapistAvatarAsset ? const Color(0xFF0D9488) : const Color(0xFFCBD5E1),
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

  InputDecoration _fieldDecoration({IconData? icon, String? hint}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
      prefixIcon: icon != null ? Icon(icon, color: const Color(0xFF94A3B8), size: 18) : null,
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayName = _nameController.text.trim().isEmpty ? 'Athlete' : _nameController.text.trim();

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: RefreshIndicator(
          color: const Color(0xFF0D9488),
          onRefresh: _loadProfile,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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

                  const SizedBox(height: 24),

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
                          displayName,
                          textAlign: TextAlign.center,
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
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          alignment: WrapAlignment.center,
                          children: [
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
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE8F6F3),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: const Color(0xFFC7EBDD)),
                              ),
                              child: Text(
                                'Recovered $_progressPercent% • $_remainingPercent% Left',
                                style: const TextStyle(
                                  color: Color(0xFF047857),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Card 1: Personal & Clinical Information Form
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
                          'Personal & Clinical Information',
                          style: TextStyle(
                            color: Color(0xFF072436),
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 16),

                        const Text(
                          'Full Name',
                          style: TextStyle(color: Color(0xFF072436), fontSize: 13, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: _nameController,
                          enabled: _isEditing,
                          validator: (v) => v == null || v.trim().isEmpty ? 'Full name is required' : null,
                          style: const TextStyle(fontSize: 14, color: Color(0xFF072436)),
                          decoration: _fieldDecoration(icon: Icons.person_outline_rounded, hint: 'Ali Liaqat'),
                        ),

                        const SizedBox(height: 14),

                        const Text(
                          'Email Address',
                          style: TextStyle(color: Color(0xFF072436), fontSize: 13, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: _emailController,
                          enabled: _isEditing,
                          validator: (v) => v == null || !v.contains('@') ? 'Enter a valid email' : null,
                          style: const TextStyle(fontSize: 14, color: Color(0xFF072436)),
                          decoration: _fieldDecoration(icon: Icons.email_outlined, hint: 'athlete@example.com'),
                        ),

                        const SizedBox(height: 14),

                        // Phone & Age Row
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 3,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Phone Number',
                                    style: TextStyle(color: Color(0xFF072436), fontSize: 13, fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    controller: _phoneController,
                                    enabled: _isEditing,
                                    keyboardType: TextInputType.phone,
                                    style: const TextStyle(fontSize: 14, color: Color(0xFF072436)),
                                    decoration: _fieldDecoration(icon: Icons.phone_outlined, hint: '+92 300 1234567'),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 2,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Age (Years)',
                                    style: TextStyle(color: Color(0xFF072436), fontSize: 13, fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    controller: _ageController,
                                    enabled: _isEditing,
                                    textAlign: TextAlign.center,
                                    keyboardType: TextInputType.number,
                                    validator: (v) {
                                      if (v == null || v.trim().isEmpty) return null;
                                      final n = int.tryParse(v.trim());
                                      if (n == null || n < 10 || n > 100) return '10–100';
                                      return null;
                                    },
                                    style: const TextStyle(fontSize: 14, color: Color(0xFF072436), fontWeight: FontWeight.bold),
                                    decoration: _fieldDecoration(hint: '22'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 14),

                        // Injury Condition & Recovery Week Row
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 2,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Sport / Injury Condition',
                                    style: TextStyle(color: Color(0xFF072436), fontSize: 13, fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    controller: _conditionController,
                                    enabled: _isEditing,
                                    style: const TextStyle(fontSize: 13, color: Color(0xFF072436)),
                                    decoration: _fieldDecoration(hint: 'ACL Rehabilitation'),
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
                                    'Recovery Wk',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: Color(0xFF072436), fontSize: 13, fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    controller: _weekController,
                                    enabled: _isEditing,
                                    textAlign: TextAlign.center,
                                    keyboardType: TextInputType.number,
                                    style: const TextStyle(fontSize: 14, color: Color(0xFF072436), fontWeight: FontWeight.bold),
                                    decoration: _fieldDecoration(hint: '1'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 16),
                        const Divider(height: 1, color: Color(0xFFE2E8F0)),
                        const SizedBox(height: 14),

                        // Pain Severity & Locations inside Profile
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Pain Severity & Body Regions',
                              style: TextStyle(color: Color(0xFF072436), fontSize: 13.5, fontWeight: FontWeight.bold),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF08A),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(
                                '${_painSeverity.round()}/10',
                                style: const TextStyle(
                                  color: Color(0xFF854D0E),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_isEditing)
                          SliderTheme(
                            data: SliderThemeData(
                              activeTrackColor: const Color(0xFF0D9488),
                              inactiveTrackColor: const Color(0xFFE2E8F0),
                              thumbColor: const Color(0xFF0D9488),
                              trackHeight: 8,
                            ),
                            child: Slider(
                              value: _painSeverity,
                              min: 0,
                              max: 10,
                              divisions: 10,
                              onChanged: (val) => setState(() => _painSeverity = val),
                            ),
                          )
                        else
                          const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 8,
                          children: _painRegionOptions.map((region) {
                            final selected = _selectedPainRegions.contains(region);
                            return GestureDetector(
                              onTap: !_isEditing
                                  ? null
                                  : () {
                                      setState(() {
                                        if (selected) {
                                          _selectedPainRegions.remove(region);
                                        } else {
                                          _selectedPainRegions.add(region);
                                        }
                                      });
                                    },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                                decoration: BoxDecoration(
                                  color: selected ? const Color(0xFF0D9488) : const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Text(
                                  region,
                                  style: TextStyle(
                                    color: selected ? Colors.white : const Color(0xFF475569),
                                    fontSize: 12,
                                    fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),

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

                  if (_dietPlan != null && _dietPlan!.trim().isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: const Color(0xFFBBF7D0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.restaurant_menu_rounded, color: Color(0xFF0D9488), size: 18),
                              SizedBox(width: 8),
                              Text(
                                'Physiotherapist Diet & Care Plan',
                                style: TextStyle(
                                  color: Color(0xFF072436),
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _dietPlan!,
                            style: const TextStyle(
                              color: Color(0xFF064E3B),
                              fontSize: 13,
                              height: 1.4,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 18),

                  // Notification Preferences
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

                  const SizedBox(height: 18),

                  // Clinical PDF Report Download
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
                        Text(
                          'Official PDF summary (Adherence $_adherencePercent% • Recovery $_progressPercent%) with BLE sensor analytics & pain history.',
                          style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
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
                                      await _loadProfile();
                                    }
                                    if (!context.mounted) return;
                                    if (_athleteId.isEmpty) {
                                      ToastService.show(context, 'Athlete profile ID unavailable.', type: ToastType.error);
                                      return;
                                    }
                                    setState(() => _isDownloadingPdf = true);
                                    ToastService.show(
                                      context,
                                      'Generating PDF report...',
                                      type: ToastType.info,
                                    );
                                    try {
                                      await FileDownloadService.downloadAndSharePdf(
                                        _athleteId,
                                        patientName: _nameController.text,
                                      );
                                      if (context.mounted) {
                                        ToastService.show(
                                          context,
                                          'PDF Report saved & ready to view/share!',
                                          type: ToastType.success,
                                        );
                                      }
                                    } catch (e) {
                                      if (context.mounted) {
                                        ToastService.show(
                                          context,
                                          ApiClient.formatError(e),
                                          type: ToastType.error,
                                        );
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
      ),
    );
  }
}
