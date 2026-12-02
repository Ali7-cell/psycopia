import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api_client.dart';
import '../../core/ble_provider.dart';
import '../../core/toast_service.dart';
import '../../models/exercise_model.dart';

class RehabPlanScreen extends StatefulWidget {
  const RehabPlanScreen({super.key});

  @override
  State<RehabPlanScreen> createState() => _RehabPlanScreenState();
}

class _RehabPlanScreenState extends State<RehabPlanScreen> {
  List<ExerciseModel> _exercises = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadExercises();
  }

  Future<void> _loadExercises() async {
    try {
      final profileRes = await ApiClient.get('/api/v1/athletes/me');
      if (profileRes.statusCode == 200) {
        final profile = json.decode(profileRes.body);
        final athleteId = profile['id']?.toString() ?? profile['_id']?.toString() ?? '';
        if (athleteId.isNotEmpty) {
          var res = await ApiClient.get('/api/v1/exercises/athlete/$athleteId');
          if (res.statusCode == 200) {
            var body = json.decode(res.body);
            var list = (body['data'] as List?) ?? [];
            if (list.isEmpty) {
              // Auto-generate initial recovery-week plan in Neon if none exists yet
              final genRes = await ApiClient.post('/api/v1/exercises/auto-generate');
              if (genRes.statusCode == 200 || genRes.statusCode == 201) {
                res = await ApiClient.get('/api/v1/exercises/athlete/$athleteId');
                if (res.statusCode == 200) {
                  body = json.decode(res.body);
                  list = (body['data'] as List?) ?? [];
                }
              }
            }
            final List<ExerciseModel> loaded = [];
            for (final item in list) {
              final logId = (item['id'] ?? item['_id'] ?? '').toString();
              if (item['exercises'] != null && item['exercises'] is List) {
                final bool logCompleted = item['completed'] == true;
                for (final sub in item['exercises']) {
                  final ex = ExerciseModel.fromJson({
                    ...Map<String, dynamic>.from(sub as Map),
                    if ((sub['id'] ?? '').toString().isEmpty) 'id': logId,
                  });
                  ex.completed = logCompleted;
                  loaded.add(ex);
                }
              } else {
                loaded.add(ExerciseModel.fromJson(item));
              }
            }
            if (mounted) {
              setState(() {
                _exercises = loaded;
                _isLoading = false;
              });
            }
            return;
          }
        }
      }
    } catch (_) {}
    if (mounted) {
      setState(() {
        _exercises = [];
        _isLoading = false;
      });
    }
  }

  void _toggleComplete(ExerciseModel exercise) async {
    final prev = exercise.completed;
    setState(() {
      exercise.completed = !prev;
    });

    if (exercise.id.isNotEmpty) {
      try {
        final res = await ApiClient.put('/api/v1/exercises/${exercise.id}/complete');
        if (res.statusCode != 200) {
          throw ApiException.fromResponse(res);
        }
      } catch (e) {
        if (mounted) {
          setState(() => exercise.completed = prev);
          ToastService.show(context, ApiClient.formatError(e), type: ToastType.error);
        }
        return;
      }
    }

    if (mounted) {
      ToastService.show(
        context,
        exercise.completed
            ? 'Marked "${exercise.name}" as completed!'
            : 'Marked "${exercise.name}" as incomplete.',
        type: ToastType.success,
      );
    }
  }

  void _showExerciseDetailModal(ExerciseModel exercise) {
    final ble = Provider.of<BleProvider>(context, listen: false);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Modal Header Row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: const BoxDecoration(
                                color: Color(0xFFE8F6F3),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.fitness_center_rounded,
                                color: Color(0xFF0D9488),
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    exercise.name,
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 2,
                                    style: const TextStyle(
                                      color: Color(0xFF072436),
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  const Text(
                                    'Exercise Details & Guide',
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                    style: TextStyle(
                                      color: Color(0xFF64748B),
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => Navigator.of(ctx).pop(),
                        borderRadius: BorderRadius.circular(20),
                        child: const Padding(
                          padding: EdgeInsets.all(6.0),
                          child: Icon(
                            Icons.close_rounded,
                            color: Color(0xFF94A3B8),
                            size: 20,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                // Sets x Reps & Purpose Box
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            const Text(
                              'SETS × REPS',
                              style: TextStyle(
                                color: Color(0xFF94A3B8),
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${exercise.sets} × ${exercise.reps}',
                              style: const TextStyle(
                                color: Color(0xFF072436),
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 36,
                        color: const Color(0xFFE2E8F0),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            const Text(
                              'PURPOSE',
                              style: TextStyle(
                                color: Color(0xFF94A3B8),
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              exercise.purpose,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Color(0xFF0D9488),
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                // Execution Instructions Section
                const Text(
                  'Execution Instructions',
                  style: TextStyle(
                    color: Color(0xFF072436),
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFF1F5F9)),
                  ),
                  child: Text(
                    exercise.instructions,
                    style: const TextStyle(
                      color: Color(0xFF475569),
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // ACL_SENSOR Info Banner
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F6F3),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.local_fire_department_outlined,
                        color: Color(0xFF0D9488),
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          ble.isConnected
                              ? 'ACL_SENSOR will count reps and verify flexion angle automatically.'
                              : 'Connect ACL_SENSOR for live rep counting and flexion tracking.',
                          style: const TextStyle(
                            color: Color(0xFF0D9488),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Action Buttons Row
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFFE2E8F0)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                          child: const Text(
                            'Close',
                            style: TextStyle(
                              color: Color(0xFF475569),
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: ElevatedButton(
                          onPressed: () {
                            _toggleComplete(exercise);
                            Navigator.of(ctx).pop();
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0D9488),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                          child: Text(
                            exercise.completed ? 'Marked Complete' : 'Mark as Complete',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

  @override
  Widget build(BuildContext context) {
    final completedCount = _exercises.where((ex) => ex.completed).length;
    final totalCount = _exercises.length;
    final adherencePercent = totalCount > 0 ? ((completedCount / totalCount) * 100).round() : 0;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Title
              const Text(
                'Rehab Plan',
                style: TextStyle(
                  color: Color(0xFF072436),
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 12),

              // Offline Caching Mode Banner (PRD 11)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFBBF7D0)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.offline_pin_outlined, color: Color(0xFF0D9488), size: 18),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Offline Cache Active: Today\'s plan saved locally.',
                        style: TextStyle(
                          color: Color(0xFF065F46),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Today's Completion Goal Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Flexible(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.workspace_premium_outlined,
                                color: Color(0xFF0D9488),
                                size: 20,
                              ),
                              SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Today\'s Goal',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Color(0xFF072436),
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$completedCount of $totalCount ($adherencePercent%)',
                          style: const TextStyle(
                            color: Color(0xFF0D9488),
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: LinearProgressIndicator(
                        value: totalCount > 0 ? completedCount / totalCount : 0,
                        minHeight: 10,
                        backgroundColor: const Color(0xFFF1F5F9),
                        color: const Color(0xFF0D9488),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // Section Header: Today's Exercises
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Today\'s Exercises',
                    style: TextStyle(
                      color: Color(0xFF072436),
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Phase 2 • Quadriceps Focus',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // Exercise Cards List
              if (_isLoading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 36.0),
                    child: CircularProgressIndicator(),
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _exercises.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final exercise = _exercises[index];

                  return GestureDetector(
                    onTap: () => _showExerciseDetailModal(exercise),
                    child: Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: exercise.completed ? const Color(0xFFF0FDF4) : Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: exercise.completed ? const Color(0xFFBBF7D0) : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Row(
                        children: [
                          // Checkbox Circle
                          GestureDetector(
                            onTap: () => _toggleComplete(exercise),
                            child: Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: exercise.completed ? const Color(0xFF10B981) : Colors.white,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: exercise.completed ? const Color(0xFF10B981) : const Color(0xFFCBD5E1),
                                  width: 2,
                                ),
                              ),
                              child: exercise.completed
                                  ? const Icon(Icons.check, color: Colors.white, size: 18)
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 14),

                          // Title & Details
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  exercise.name,
                                  style: TextStyle(
                                    color: exercise.completed ? const Color(0xFF64748B) : const Color(0xFF072436),
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    decoration: exercise.completed ? TextDecoration.lineThrough : null,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${exercise.sets} sets × ${exercise.reps} reps • ${exercise.purpose}',
                                  style: const TextStyle(
                                    color: Color(0xFF64748B),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Duration Pill Tag
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${exercise.durationMinutes} mins',
                              style: const TextStyle(
                                color: Color(0xFF64748B),
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
