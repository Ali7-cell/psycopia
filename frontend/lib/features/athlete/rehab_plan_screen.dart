import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api_client.dart';
import '../../core/ble_provider.dart';
import '../../core/toast_service.dart';
import '../../models/exercise_model.dart';

class RehabPlanScreen extends StatefulWidget {
  final int refreshTick;
  final VoidCallback? onExerciseToggled;

  const RehabPlanScreen({
    super.key,
    this.refreshTick = 0,
    this.onExerciseToggled,
  });

  @override
  State<RehabPlanScreen> createState() => _RehabPlanScreenState();
}

class _RehabPlanScreenState extends State<RehabPlanScreen> {
  List<ExerciseModel> _exercises = [];
  String _planSubtitle = 'Phase Plan • Active';
  String? _dietPlan;
  String? _clinicalNotes;
  bool _isPrescribedByTherapist = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadExercises();
  }

  @override
  void didUpdateWidget(covariant RehabPlanScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshTick >= 0 && widget.refreshTick != oldWidget.refreshTick) {
      _loadExercises(silent: true);
    }
  }

  Future<void> _loadExercises({bool silent = false}) async {
    if (!silent) {
      setState(() => _isLoading = true);
    }
    try {
      final profileRes = await ApiClient.get('/api/v1/athletes/me');
      if (profileRes.statusCode == 200) {
        final profile = json.decode(profileRes.body) as Map<String, dynamic>;
        final athleteId = (profile['id'] ?? profile['_id'] ?? '').toString();
        final week = profile['recovery_week'] ?? 1;
        String? diet = profile['diet_plan']?.toString();

        if (athleteId.isNotEmpty) {
          var res = await ApiClient.get('/api/v1/exercises/athlete/$athleteId');
          if (res.statusCode == 200) {
            var body = json.decode(res.body);
            var list = (body['data'] as List?) ?? [];
            if (list.isEmpty) {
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
            String subtitle = 'Week $week • ACL Rehabilitation';
            String? notes;
            bool prescribed = false;

            for (int logIdx = 0; logIdx < list.length; logIdx++) {
              final item = Map<String, dynamic>.from(list[logIdx] as Map);
              final logId = (item['id'] ?? item['_id'] ?? '').toString();
              if (logIdx == 0) {
                if (item['plan_title'] != null && item['plan_title'].toString().trim().isNotEmpty) {
                  subtitle = item['plan_title'].toString();
                }
                notes = item['notes']?.toString();
                prescribed = item['prescribed_by_therapist'] == true;
                final logDiet = item['diet_notes']?.toString();
                if ((diet == null || diet.trim().isEmpty) && logDiet != null && logDiet.trim().isNotEmpty) {
                  diet = logDiet;
                }
              }

              if (item['exercises'] != null && item['exercises'] is List) {
                final bool logCompleted = item['completed'] == true;
                final subList = item['exercises'] as List;
                for (int idx = 0; idx < subList.length; idx++) {
                  final sub = Map<String, dynamic>.from(subList[idx] as Map);
                  loaded.add(
                    ExerciseModel.fromJson(
                      sub,
                      parentLogId: logId,
                      index: idx,
                      fallbackCompleted: logCompleted,
                    ),
                  );
                }
              } else {
                loaded.add(
                  ExerciseModel.fromJson(
                    item,
                    parentLogId: logId,
                    index: 0,
                    fallbackCompleted: item['completed'] == true,
                  ),
                );
              }
            }

            if (mounted) {
              setState(() {
                _exercises = loaded;
                _planSubtitle = subtitle;
                _dietPlan = diet;
                _clinicalNotes = notes;
                _isPrescribedByTherapist = prescribed;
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
        _isLoading = false;
      });
    }
  }

  Future<void> _toggleComplete(ExerciseModel exercise) async {
    final nextVal = !exercise.completed;
    setState(() {
      exercise.completed = nextVal;
    });

    if (exercise.logId.isNotEmpty) {
      try {
        final res = await ApiClient.put(
          '/api/v1/exercises/${exercise.logId}/items/${exercise.itemIndex}',
          body: {'completed': nextVal},
        );
        if (res.statusCode != 200) {
          throw ApiException.fromResponse(res);
        }
        widget.onExerciseToggled?.call();
      } catch (e) {
        if (mounted) {
          setState(() => exercise.completed = !nextVal);
          ToastService.show(context, ApiClient.formatError(e), type: ToastType.error);
        }
        return;
      }
    }

    if (mounted) {
      ToastService.show(
        context,
        nextVal
            ? 'Marked "${exercise.name}" completed & synced to profile!'
            : 'Marked "${exercise.name}" pending.',
        type: ToastType.success,
      );
    }
  }

  void _showExerciseDetailModal(ExerciseModel exercise) {
    final ble = Provider.of<BleProvider>(context, listen: false);

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFF0D9488),
                                fontSize: 12.5,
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
                        Icons.sensors_rounded,
                        color: Color(0xFF0D9488),
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          ble.isConnected
                              ? 'Live Angle: ${ble.postureAngle.toStringAsFixed(1)}° • Steps: ${ble.stepCount}'
                              : 'Connect WT901BLECL sensor on Dashboard for live leg angle tracking.',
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
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              exercise.completed ? 'Mark Incomplete' : 'Mark as Complete',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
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
        child: RefreshIndicator(
          color: const Color(0xFF0D9488),
          onRefresh: () => _loadExercises(silent: true),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Rehab Plan',
                  style: TextStyle(
                    color: Color(0xFF072436),
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 12),

                // Live Sync / Therapist Prescription Banner
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFBBF7D0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            _isPrescribedByTherapist
                                ? Icons.medical_services_outlined
                                : Icons.cloud_done_outlined,
                            color: const Color(0xFF0D9488),
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _isPrescribedByTherapist
                                  ? 'Physiotherapist Prescribed Plan: $_planSubtitle'
                                  : 'Live Cloud Sync Active: Checkmarks update therapist roster instantly.',
                              style: const TextStyle(
                                color: Color(0xFF065F46),
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_dietPlan != null && _dietPlan!.trim().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Diet & Nutrition: $_dietPlan',
                          style: const TextStyle(
                            color: Color(0xFF064E3B),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      if (_clinicalNotes != null && _clinicalNotes!.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Therapist Notes: $_clinicalNotes',
                          style: const TextStyle(
                            color: Color(0xFF334155),
                            fontSize: 11.5,
                          ),
                        ),
                      ],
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
                                    'Completion Progress',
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

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Assigned Exercises',
                      style: TextStyle(
                        color: Color(0xFF072436),
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _planSubtitle,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                if (_isLoading)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 36.0),
                      child: CircularProgressIndicator(),
                    ),
                  )
                else if (_exercises.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: const Text(
                      'No exercises assigned yet. Pull down to refresh or check back shortly.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF64748B), fontSize: 13.5),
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
                              GestureDetector(
                                onTap: () => _toggleComplete(exercise),
                                behavior: HitTestBehavior.opaque,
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
                              const SizedBox(width: 8),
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
      ),
    );
  }
}
