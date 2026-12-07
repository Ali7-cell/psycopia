import 'dart:convert';

import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../core/toast_service.dart';

class PainLogScreen extends StatefulWidget {
  const PainLogScreen({super.key});

  @override
  State<PainLogScreen> createState() => _PainLogScreenState();
}

class _PainLogScreenState extends State<PainLogScreen> {
  String _athleteId = '';
  double _painLevel = 4.0;
  final Set<String> _selectedRegions = {'Knee (Patellar)'};
  final _notesController = TextEditingController();
  bool _isSubmitting = false;

  final List<String> _regions = [
    'Knee (Patellar)',
    'Knee (Lateral)',
    'Knee (Medial)',
    'Hamstring',
    'Quadriceps',
    'Calf',
    'Ankle',
  ];

  @override
  void initState() {
    super.initState();
    _loadCurrentPainSnapshot();
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadCurrentPainSnapshot() async {
    try {
      final profileRes = await ApiClient.get('/api/v1/athletes/me');
      if (profileRes.statusCode == 200) {
        final profile = json.decode(profileRes.body) as Map<String, dynamic>;
        final id = (profile['id'] ?? profile['_id'] ?? '').toString();
        final sev = profile['pain_severity'];
        final loc = (profile['pain_locations'] ?? '').toString();
        if (mounted) {
          setState(() {
            _athleteId = id;
            if (sev is num) {
              _painLevel = sev.toDouble().clamp(0.0, 10.0);
            }
            final parsed = loc
                .split(',')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .toSet();
            if (parsed.isNotEmpty) {
              _selectedRegions
                ..clear()
                ..addAll(parsed);
            }
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _submitPainLog() async {
    if (_selectedRegions.isEmpty) {
      ToastService.show(context, 'Select at least one affected body region.', type: ToastType.error);
      return;
    }
    setState(() => _isSubmitting = true);

    try {
      String athleteId = _athleteId;
      if (athleteId.isEmpty) {
        final profileRes = await ApiClient.get('/api/v1/athletes/me');
        if (profileRes.statusCode != 200) {
          throw ApiException.fromResponse(profileRes);
        }
        final profile = json.decode(profileRes.body);
        athleteId = profile['id']?.toString() ?? profile['_id']?.toString() ?? '';
      }
      if (athleteId.isEmpty) {
        throw ApiException(404, 'Athlete profile not found.');
      }

      final body = {
        'athlete_id': athleteId,
        'pain_level': _painLevel.round(),
        'location': _selectedRegions.join(', '),
        'notes': _notesController.text.trim().isNotEmpty ? _notesController.text.trim() : null,
        'recorded_at': DateTime.now().toUtc().toIso8601String(),
      };
      final res = await ApiClient.post('/api/v1/pain/', body: body);
      if (res.statusCode != 200 && res.statusCode != 201) {
        throw ApiException.fromResponse(res);
      }

      if (mounted) {
        setState(() => _isSubmitting = false);
        ToastService.show(
          context,
          'Pain severity & affected regions synced to your profile!',
          type: ToastType.success,
        );
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ToastService.show(
          context,
          ApiClient.formatError(e),
          type: ToastType.error,
        );
      }
    }
  }

  String get _painCategoryLabel {
    if (_painLevel == 0) return 'Pain-Free';
    if (_painLevel <= 3) return 'Mild';
    if (_painLevel <= 6) return 'Moderate';
    if (_painLevel <= 8) return 'Severe';
    return 'Extreme';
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
              Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: const BoxDecoration(
                        color: Color(0xFFF1F5F9),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.arrow_back_rounded,
                        color: Color(0xFF072436),
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Log Pain / Check-in',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Color(0xFF072436),
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            height: 1.1,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Daily Recovery Self-Assessment',
                          style: TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 20),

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
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Flexible(
                          child: Text(
                            'Pain Rating Scale',
                            style: TextStyle(
                              color: Color(0xFF072436),
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF08A),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${_painLevel.toInt()}/10 — $_painCategoryLabel',
                            style: const TextStyle(
                              color: Color(0xFF854D0E),
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    SliderTheme(
                      data: SliderThemeData(
                        activeTrackColor: const Color(0xFF0D9488),
                        inactiveTrackColor: const Color(0xFFE2E8F0),
                        thumbColor: const Color(0xFF0D9488),
                        overlayColor: const Color(0xFF0D9488).withValues(alpha: 0.15),
                        trackHeight: 12,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 12),
                      ),
                      child: Slider(
                        value: _painLevel,
                        min: 0,
                        max: 10,
                        divisions: 10,
                        onChanged: (val) => setState(() => _painLevel = val),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '0 (No Pain)',
                          style: TextStyle(color: Color(0xFF64748B), fontSize: 12, fontWeight: FontWeight.w500),
                        ),
                        Text(
                          '5 (Moderate)',
                          style: TextStyle(color: Color(0xFF64748B), fontSize: 12, fontWeight: FontWeight.w500),
                        ),
                        Text(
                          '10 (Severe)',
                          style: TextStyle(color: Color(0xFF64748B), fontSize: 12, fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),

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
                      'Affected Body Regions',
                      style: TextStyle(
                        color: Color(0xFF072436),
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Select all areas where discomfort is present',
                      style: TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 10,
                      children: _regions.map((region) {
                        final isSelected = _selectedRegions.contains(region);
                        return GestureDetector(
                          onTap: () {
                            setState(() {
                              if (isSelected) {
                                _selectedRegions.remove(region);
                              } else {
                                _selectedRegions.add(region);
                              }
                            });
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: isSelected ? const Color(0xFF0D9488) : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (isSelected) ...[
                                  const Icon(Icons.check, color: Colors.white, size: 16),
                                  const SizedBox(width: 6),
                                ],
                                Text(
                                  region,
                                  style: TextStyle(
                                    color: isSelected ? Colors.white : const Color(0xFF334155),
                                    fontSize: 13,
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),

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
                      'Activity & Notes',
                      style: TextStyle(
                        color: Color(0xFF072436),
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _notesController,
                      maxLines: 3,
                      style: const TextStyle(fontSize: 13, color: Color(0xFF072436)),
                      decoration: InputDecoration(
                        hintText: 'e.g. Mild tightness during terminal knee extension exercises...',
                        hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.all(14),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: const BorderSide(color: Color(0xFF0D9488)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: _isSubmitting ? null : _submitPainLog,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0D9488),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(27),
                    ),
                  ),
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                        )
                      : const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.save_outlined, size: 20),
                            SizedBox(width: 10),
                            Text(
                              'Save Daily Pain Check-in',
                              style: TextStyle(
                                fontSize: 16,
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
    );
  }
}
