import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/app_colors.dart';
import '../../core/ble_provider.dart';
import '../../models/athlete_dashboard_model.dart';
import '../../widgets/ble_modal.dart';

class AthleteDashboardScreen extends StatefulWidget {
  final int refreshTick;
  final VoidCallback onNavigateToPainLog;
  final VoidCallback onNavigateToProgress;
  final VoidCallback? onNavigateToRehabPlan;

  const AthleteDashboardScreen({
    super.key,
    this.refreshTick = 0,
    required this.onNavigateToPainLog,
    required this.onNavigateToProgress,
    this.onNavigateToRehabPlan,
  });

  @override
  State<AthleteDashboardScreen> createState() => _AthleteDashboardScreenState();
}

class _AthleteDashboardScreenState extends State<AthleteDashboardScreen> {
  AthleteDashboardData? _data;
  int _remainingPercent = 100;
  int _latestSteps = 0;
  String? _painLocations;
  String? _dietPlan;
  String? _prescribedTitle;
  String? _prescribedNotes;
  bool _hasTherapistPlan = false;
  final Set<String> _shownPopupLogIds = {};

  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  @override
  void didUpdateWidget(covariant AthleteDashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshTick >= 0 && widget.refreshTick != oldWidget.refreshTick) {
      _loadDashboard(silent: true);
    }
  }

  Future<void> _loadDashboard({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }
    try {
      final athRes = await ApiClient.get('/api/v1/athletes/me');
      if (athRes.statusCode != 200) {
        final err = ApiException.fromResponse(athRes);
        if (mounted) {
          setState(() {
            _errorMessage = err.message;
            _isLoading = false;
          });
        }
        return;
      }

      final athJson = Map<String, dynamic>.from(jsonDecode(athRes.body) as Map);
      final athleteId = (athJson['id'] ?? athJson['_id'] ?? '').toString();

      String fullName = (athJson['full_name'] ?? '').toString().trim();
      if (fullName.isEmpty) {
        try {
          final meRes = await ApiClient.get('/api/v1/auth/me');
          if (meRes.statusCode == 200) {
            final meJson = jsonDecode(meRes.body) as Map;
            fullName = (meJson['full_name'] ?? 'Athlete').toString();
          }
        } catch (_) {}
      }

      double gaitSpeed = 0.0;
      double strideLength = 0.0;
      double postureAngle = 0.0;
      int latestSteps = 0;
      int? heartRate;
      double? muscleActivation;
      int painRating = ((athJson['pain_severity'] ?? 0) as num).toInt();
      String? painLocations = athJson['pain_locations']?.toString();
      String? dietPlan = athJson['diet_plan']?.toString();
      int planAdherence = ((athJson['adherence_percent'] ?? 0) as num).toInt();

      String? prescribedTitle;
      String? prescribedNotes;
      bool hasTherapistPlan = false;
      Map<String, dynamic>? unacknowledgedPlan;

      if (athleteId.isNotEmpty) {
        final results = await Future.wait([
          ApiClient.get('/api/v1/sensors/data/$athleteId', queryParams: {'limit': '1'}),
          ApiClient.get('/api/v1/exercises/athlete/$athleteId', queryParams: {'limit': '10'}),
          ApiClient.get('/api/v1/pain/athlete/$athleteId', queryParams: {'limit': '1'}),
        ]);

        if (results[0].statusCode == 200) {
          final sList = (jsonDecode(results[0].body)['data'] as List?) ?? [];
          if (sList.isNotEmpty) {
            final latest = sList.first as Map<String, dynamic>;
            gaitSpeed = ((latest['gs'] ?? 0.0) as num).toDouble();
            strideLength = ((latest['sl'] ?? 0.0) as num).toDouble();
            postureAngle = ((latest['pa'] ?? 0.0) as num).toDouble();
            latestSteps = ((latest['sc'] ?? 0) as num).toInt();
            heartRate = (latest['hr'] as num?)?.toInt();
            muscleActivation = (latest['emg'] as num?)?.toDouble();
          }
        }
        if (results[1].statusCode == 200) {
          final eList = (jsonDecode(results[1].body)['data'] as List?) ?? [];
          if (eList.isNotEmpty) {
            int totalItems = 0;
            int doneItems = 0;
            for (final rawLog in eList) {
              final log = Map<String, dynamic>.from(rawLog as Map);
              final items = (log['exercises'] as List?) ?? [];
              final logDone = log['completed'] == true;
              if (items.isEmpty) {
                totalItems += 1;
                if (logDone) doneItems += 1;
              } else {
                for (final rawEx in items) {
                  totalItems += 1;
                  final exMap = Map<String, dynamic>.from(rawEx as Map);
                  final isExDone = exMap.containsKey('completed') ? exMap['completed'] == true : logDone;
                  if (isExDone) doneItems += 1;
                }
              }

              if (log['prescribed_by_therapist'] == true && !hasTherapistPlan) {
                hasTherapistPlan = true;
                prescribedTitle = log['plan_title']?.toString();
                prescribedNotes = log['notes']?.toString();
                final logDiet = log['diet_notes']?.toString();
                if ((dietPlan == null || dietPlan.trim().isEmpty) && logDiet != null && logDiet.trim().isNotEmpty) {
                  dietPlan = logDiet;
                }
                final logId = (log['id'] ?? log['_id'] ?? '').toString();
                if (log['acknowledged_by_athlete'] != true &&
                    logId.isNotEmpty &&
                    !_shownPopupLogIds.contains(logId)) {
                  unacknowledgedPlan = log;
                }
              }
            }
            if (totalItems > 0) {
              planAdherence = ((doneItems / totalItems) * 100).round();
            }
          }
        }
        if (results[2].statusCode == 200) {
          final pList = (jsonDecode(results[2].body)['data'] as List?) ?? [];
          if (pList.isNotEmpty) {
            painRating = ((pList.first['pain_level'] ?? painRating) as num).toInt();
            painLocations = pList.first['location']?.toString() ?? painLocations;
          }
        }
      }

      final recoveryWeek = ((athJson['recovery_week'] ?? 1) as num).toInt();
      final recoveryScore = athJson['progress_percent'] != null
          ? ((athJson['progress_percent'] as num).toInt()).clamp(0, 100)
          : (((recoveryWeek / 12.0).clamp(0.0, 1.0) * 35) +
                  (planAdherence * 0.45) +
                  (((10 - painRating) / 10.0) * 20))
              .round()
              .clamp(0, 100);

      if (mounted) {
        setState(() {
          _data = AthleteDashboardData(
            id: athleteId,
            name: fullName.isEmpty ? 'Athlete' : fullName,
            condition: (athJson['sport'] ?? 'ACL Rehabilitation').toString(),
            recoveryWeek: recoveryWeek,
            recoveryScore: recoveryScore,
            planAdherence: planAdherence,
            painRating: painRating,
            gaitSpeed: gaitSpeed,
            strideLength: strideLength,
            postureAngle: postureAngle,
            heartRate: heartRate,
            emgActivation: muscleActivation,
          );
          _remainingPercent = (100 - recoveryScore).clamp(0, 100);
          _latestSteps = latestSteps;
          _painLocations = painLocations;
          _dietPlan = dietPlan;
          _prescribedTitle = prescribedTitle;
          _prescribedNotes = prescribedNotes;
          _hasTherapistPlan = hasTherapistPlan;
          _isLoading = false;
        });

        if (unacknowledgedPlan != null) {
          final logId = (unacknowledgedPlan['id'] ?? unacknowledgedPlan['_id'] ?? '').toString();
          _shownPopupLogIds.add(logId);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _showTherapistPrescriptionPopup(unacknowledgedPlan!);
            }
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = ApiClient.formatError(e);
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _acknowledgePlan(String logId) async {
    if (logId.isEmpty) return;
    try {
      await ApiClient.put('/api/v1/exercises/$logId/acknowledge');
    } catch (_) {}
  }

  void _showTherapistPrescriptionPopup(Map<String, dynamic> planLog) {
    final logId = (planLog['id'] ?? planLog['_id'] ?? '').toString();
    final title = (planLog['plan_title'] ?? 'Updated Physiotherapist Plan').toString();
    final notes = (planLog['notes'] ?? '').toString().trim();
    final diet = (planLog['diet_notes'] ?? _dietPlan ?? '').toString().trim();
    final exList = (planLog['exercises'] as List?) ?? [];

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        color: Color(0xFFE8F6F3),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.medical_services_outlined, color: Color(0xFF0D9488), size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'New Physiotherapist Plan',
                            style: TextStyle(
                              color: Color(0xFF0D9488),
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            title,
                            style: const TextStyle(
                              color: Color(0xFF072436),
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (exList.isNotEmpty) ...[
                  Text(
                    'Assigned Exercises (${exList.length}):',
                    style: const TextStyle(
                      color: Color(0xFF072436),
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...exList.take(4).map((raw) {
                    final ex = Map<String, dynamic>.from(raw as Map);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle_outline, color: Color(0xFF0D9488), size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${ex['name'] ?? 'Exercise'} (${ex['sets'] ?? 3} × ${ex['reps'] ?? 10})',
                              style: const TextStyle(color: Color(0xFF334155), fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 10),
                ],
                if (diet.isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFBBF7D0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Diet & Recovery Nutrition',
                          style: TextStyle(color: Color(0xFF065F46), fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          diet,
                          style: const TextStyle(color: Color(0xFF064E3B), fontSize: 12.5, height: 1.35),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                if (notes.isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Text(
                      notes,
                      style: const TextStyle(color: Color(0xFF475569), fontSize: 12.5, height: 1.35),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          _acknowledgePlan(logId);
                          Navigator.of(ctx).pop();
                        },
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                        ),
                        child: const Text('Dismiss', style: TextStyle(color: Color(0xFF475569), fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        onPressed: () {
                          _acknowledgePlan(logId);
                          Navigator.of(ctx).pop();
                          widget.onNavigateToRehabPlan?.call();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0D9488),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                        ),
                        child: const Text('View Rehab Plan', style: TextStyle(fontWeight: FontWeight.bold)),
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
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (_errorMessage != null || _data == null) {
      return Scaffold(
        backgroundColor: AppColors.greyBg,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_rounded, color: AppColors.redText, size: 42),
                const SizedBox(height: 12),
                Text(
                  _errorMessage ?? 'Failed to load dashboard.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _loadDashboard,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final baseData = _data!;
    final ble = Provider.of<BleProvider>(context);
    final liveGaitSpeed = ble.isConnected ? ble.gaitSpeed : baseData.gaitSpeed;
    final liveStrideLength = ble.isConnected ? ble.strideLength : baseData.strideLength;
    final livePostureAngle = ble.isConnected ? ble.postureAngle : baseData.postureAngle;
    final liveSteps = ble.isConnected ? ble.stepCount : _latestSteps;

    final data = AthleteDashboardData(
      id: baseData.id,
      name: baseData.name,
      condition: baseData.condition,
      recoveryWeek: baseData.recoveryWeek,
      recoveryScore: baseData.recoveryScore,
      planAdherence: baseData.planAdherence,
      painRating: baseData.painRating,
      gaitSpeed: double.parse(liveGaitSpeed.toStringAsFixed(2)),
      strideLength: double.parse(liveStrideLength.toStringAsFixed(2)),
      postureAngle: double.parse(livePostureAngle.toStringAsFixed(1)),
      heartRate: baseData.heartRate,
      emgActivation: baseData.emgActivation,
    );

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: RefreshIndicator(
          color: const Color(0xFF0D9488),
          onRefresh: () => _loadDashboard(silent: true),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Header Row with Logo and Dashboard Title
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: const Color(0xFF072436),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Center(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.asset(
                                  AppColors.logoAsset,
                                  width: 28,
                                  height: 28,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const Text(
                                    'P',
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
                          const SizedBox(width: 10),
                          const Flexible(
                            child: Text(
                              'Dashboard',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Color(0xFF072436),
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),

                    // BLE Status Pill
                    GestureDetector(
                      onTap: () {
                        showDialog(
                          context: context,
                          builder: (_) => const BleModal(),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: ble.isConnected ? const Color(0xFFE6F7F0) : const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: ble.isConnected ? const Color(0xFFA3E6CD) : const Color(0xFFFCA5A5),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: ble.isConnected ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              ble.isConnected ? 'BLE Connected' : 'BLE Disconnected',
                              style: TextStyle(
                                color: ble.isConnected ? const Color(0xFF047857) : const Color(0xFFEF4444),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 24),

                // Dark Blue Gradient Welcome Card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF07374A), Color(0xFF08546A)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF07374A).withValues(alpha: 0.25),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      )
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Welcome back, ${data.name}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${data.condition} • Week ${data.recoveryWeek} • $_remainingPercent% Remaining',
                        style: const TextStyle(
                          color: Color(0xFFCBD5E1),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (ble.isConnected || liveSteps > 0) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Live Sensor Steps: $liveSteps • Flexion/Posture: ${data.postureAngle}°',
                          style: const TextStyle(
                            color: Color(0xFF6EE7B7),
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                if (_hasTherapistPlan || (_dietPlan != null && _dietPlan!.trim().isNotEmpty)) ...[
                  const SizedBox(height: 18),
                  GestureDetector(
                    onTap: widget.onNavigateToRehabPlan,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: const Color(0xFFBBF7D0)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.medical_information_outlined, color: Color(0xFF0D9488), size: 20),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _prescribedTitle ?? 'Physiotherapist Care & Diet Plan',
                                  style: const TextStyle(
                                    color: Color(0xFF072436),
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                if (_dietPlan != null && _dietPlan!.trim().isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    'Diet: $_dietPlan',
                                    style: const TextStyle(color: Color(0xFF065F46), fontSize: 12, fontWeight: FontWeight.w600),
                                  ),
                                ],
                                if (_prescribedNotes != null && _prescribedNotes!.trim().isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    _prescribedNotes!,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Color(0xFF475569), fontSize: 12),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, color: Color(0xFF0D9488)),
                        ],
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 26),

                // Recovery Overview Title
                const Text(
                  'Recovery Overview',
                  style: TextStyle(
                    color: Color(0xFF072436),
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 16),

                // 2-Column Metric Cards Grid
                GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 2,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                  childAspectRatio: 1.22,
                  children: [
                    _buildMetricCard(
                      title: 'Recovery Score',
                      value: '${data.recoveryScore}%',
                      badge: '$_remainingPercent% Left',
                      icon: Icons.favorite,
                      bgColor: const Color(0xFFE8F6F3),
                      borderColor: const Color(0xFFC7EBDD),
                      iconBgColor: Colors.white,
                      iconColor: const Color(0xFF10B981),
                      badgeTextColor: const Color(0xFF047857),
                      valueTextColor: const Color(0xFF072436),
                      titleTextColor: const Color(0xFF64748B),
                    ),
                    _buildMetricCard(
                      title: 'Plan Adherence',
                      value: '${data.planAdherence}%',
                      badge: data.planAdherence >= 80
                          ? 'High'
                          : (data.planAdherence >= 40 ? 'Active' : 'Pending'),
                      icon: Icons.check_circle_outline_rounded,
                      bgColor: const Color(0xFF07374A),
                      borderColor: const Color(0xFF07374A),
                      iconBgColor: const Color(0xFF134E65),
                      iconColor: const Color(0xFF10B981),
                      badgeTextColor: Colors.white,
                      valueTextColor: Colors.white,
                      titleTextColor: const Color(0xFF94A3B8),
                    ),
                    _buildMetricCard(
                      title: _painLocations != null && _painLocations!.isNotEmpty
                          ? 'Pain (${_painLocations!.split(',').first.trim()})'
                          : 'Pain Rating',
                      value: '${data.painRating}/10',
                      badge: data.painRating <= 3
                          ? 'Low Pain'
                          : (data.painRating <= 6 ? 'Moderate' : 'High Pain'),
                      icon: Icons.show_chart_rounded,
                      bgColor: const Color(0xFFE8F6F3),
                      borderColor: const Color(0xFFC7EBDD),
                      iconBgColor: Colors.white,
                      iconColor: const Color(0xFF10B981),
                      badgeTextColor: const Color(0xFF047857),
                      valueTextColor: const Color(0xFF072436),
                      titleTextColor: const Color(0xFF64748B),
                    ),
                    _buildMetricCard(
                      title: 'Gait Speed',
                      value: '${data.gaitSpeed}',
                      unit: ' m/s',
                      badge: 'Target: 1.4',
                      icon: Icons.directions_walk_rounded,
                      bgColor: const Color(0xFFE8F6F3),
                      borderColor: const Color(0xFFC7EBDD),
                      iconBgColor: Colors.white,
                      iconColor: const Color(0xFF10B981),
                      badgeTextColor: const Color(0xFF047857),
                      valueTextColor: const Color(0xFF072436),
                      titleTextColor: const Color(0xFF64748B),
                    ),
                    _buildMetricCard(
                      title: 'Stride Length',
                      value: '${data.strideLength}',
                      unit: ' m',
                      badge: liveSteps > 0 ? '$liveSteps steps' : 'Sensor',
                      icon: Icons.straighten_rounded,
                      bgColor: const Color(0xFFF8FAFC),
                      borderColor: const Color(0xFFE2E8F0),
                      iconBgColor: const Color(0xFFE2E8F0),
                      iconColor: const Color(0xFF475569),
                      badgeTextColor: const Color(0xFF475569),
                      valueTextColor: const Color(0xFF072436),
                      titleTextColor: const Color(0xFF64748B),
                    ),
                    _buildMetricCard(
                      title: 'Posture Angle',
                      value: '${data.postureAngle}°',
                      badge: ble.isConnected ? 'Live BLE' : 'Recorded',
                      icon: Icons.explore_outlined,
                      bgColor: const Color(0xFFFEF9C3),
                      borderColor: const Color(0xFFFDE68A),
                      iconBgColor: Colors.white,
                      iconColor: const Color(0xFFD97706),
                      badgeTextColor: const Color(0xFFD97706),
                      valueTextColor: const Color(0xFF072436),
                      titleTextColor: const Color(0xFF64748B),
                    ),
                    if (data.heartRate != null)
                      _buildMetricCard(
                        title: 'Heart Rate',
                        value: '${data.heartRate}',
                        unit: ' bpm',
                        badge: 'Target: 70–120',
                        icon: Icons.favorite_rounded,
                        bgColor: const Color(0xFFFEE2E2),
                        borderColor: const Color(0xFFFCA5A5),
                        iconBgColor: Colors.white,
                        iconColor: const Color(0xFFEF4444),
                        badgeTextColor: const Color(0xFFEF4444),
                        valueTextColor: const Color(0xFF072436),
                        titleTextColor: const Color(0xFF64748B),
                      ),
                    if (data.emgActivation != null)
                      _buildMetricCard(
                        title: 'Muscle Activation',
                        value: '${data.emgActivation}',
                        unit: ' mV',
                        badge: 'Optimal',
                        icon: Icons.bolt_rounded,
                        bgColor: const Color(0xFFEDE9FE),
                        borderColor: const Color(0xFFDDD6FE),
                        iconBgColor: Colors.white,
                        iconColor: const Color(0xFF7C3AED),
                        badgeTextColor: const Color(0xFF7C3AED),
                        valueTextColor: const Color(0xFF072436),
                        titleTextColor: const Color(0xFF64748B),
                      ),
                  ],
                ),

                const SizedBox(height: 32),

                const Text(
                  'Quick Actions',
                  style: TextStyle(
                    color: Color(0xFF072436),
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Direct access to daily tracking & progress',
                  style: TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                  ),
                ),
                const SizedBox(height: 16),

                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: widget.onNavigateToPainLog,
                        child: Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEFCE8),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: const Color(0xFFFDE68A)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFFEF08A),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.article_outlined,
                                      color: Color(0xFFD97706),
                                      size: 22,
                                    ),
                                  ),
                                  const Icon(
                                    Icons.arrow_forward_rounded,
                                    color: Color(0xFF94A3B8),
                                    size: 20,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 20),
                              const Text(
                                'Log Pain / Daily\ncheck-in',
                                style: TextStyle(
                                  color: Color(0xFF072436),
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  height: 1.25,
                                ),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Severity & body\nregions',
                                style: TextStyle(
                                  color: Color(0xFF64748B),
                                  fontSize: 12,
                                  height: 1.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: GestureDetector(
                        onTap: widget.onNavigateToProgress,
                        child: Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0FDF4),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: const Color(0xFFBBF7D0)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFDCFCE7),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.trending_up_rounded,
                                      color: Color(0xFF10B981),
                                      size: 22,
                                    ),
                                  ),
                                  const Icon(
                                    Icons.arrow_forward_rounded,
                                    color: Color(0xFF94A3B8),
                                    size: 20,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 20),
                              const Text(
                                'View Progress /\nTrends',
                                style: TextStyle(
                                  color: Color(0xFF072436),
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  height: 1.25,
                                ),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Gait & recovery\nanalytics',
                                style: TextStyle(
                                  color: Color(0xFF64748B),
                                  fontSize: 12,
                                  height: 1.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    String unit = '',
    required String badge,
    required IconData icon,
    required Color bgColor,
    required Color borderColor,
    required Color iconBgColor,
    required Color iconColor,
    required Color badgeTextColor,
    required Color valueTextColor,
    required Color titleTextColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: iconBgColor,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: iconColor, size: 17),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  badge,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: badgeTextColor,
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: RichText(
                  text: TextSpan(
                    children: [
                      TextSpan(
                        text: value,
                        style: TextStyle(
                          color: valueTextColor,
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      if (unit.isNotEmpty)
                        TextSpan(
                          text: unit,
                          style: TextStyle(
                            color: valueTextColor,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: titleTextColor,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
