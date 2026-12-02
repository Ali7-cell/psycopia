import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/app_colors.dart';
import '../../core/ble_provider.dart';
import '../../models/athlete_dashboard_model.dart';
import '../../widgets/ble_modal.dart';

class AthleteDashboardScreen extends StatefulWidget {
  final VoidCallback onNavigateToPainLog;
  final VoidCallback onNavigateToProgress;

  const AthleteDashboardScreen({
    super.key,
    required this.onNavigateToPainLog,
    required this.onNavigateToProgress,
  });

  @override
  State<AthleteDashboardScreen> createState() => _AthleteDashboardScreenState();
}

class _AthleteDashboardScreenState extends State<AthleteDashboardScreen> {
  AthleteDashboardData? _data;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  Future<void> _loadDashboard() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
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

      String fullName = (athJson['full_name'] ?? '').toString();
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
      int? heartRate;
      double? muscleActivation;
      int painRating = 0;
      int planAdherence = 0;

      if (athleteId.isNotEmpty) {
        final results = await Future.wait([
          ApiClient.get('/api/v1/sensors/data/$athleteId', queryParams: {'limit': '1'}),
          ApiClient.get('/api/v1/exercises/athlete/$athleteId', queryParams: {'limit': '50'}),
          ApiClient.get('/api/v1/pain/athlete/$athleteId', queryParams: {'limit': '1'}),
        ]);

        if (results[0].statusCode == 200) {
          final sList = (jsonDecode(results[0].body)['data'] as List?) ?? [];
          if (sList.isNotEmpty) {
            final latest = sList.first as Map<String, dynamic>;
            gaitSpeed = (latest['gs'] ?? 0.0).toDouble();
            strideLength = (latest['sl'] ?? 0.0).toDouble();
            postureAngle = (latest['pa'] ?? 0.0).toDouble();
            heartRate = latest['hr'] as int?;
            muscleActivation = (latest['emg'] as num?)?.toDouble();
          }
        }
        if (results[1].statusCode == 200) {
          final eList = (jsonDecode(results[1].body)['data'] as List?) ?? [];
          if (eList.isNotEmpty) {
            final completed = eList.where((e) => e['completed'] == true).length;
            planAdherence = ((completed / eList.length) * 100).round();
          }
        }
        if (results[2].statusCode == 200) {
          final pList = (jsonDecode(results[2].body)['data'] as List?) ?? [];
          if (pList.isNotEmpty) {
            painRating = ((pList.first['pain_level'] ?? 0) as num).toInt();
          }
        }
      }

      final recoveryWeek = ((athJson['recovery_week'] ?? 1) as num).toInt();
      final recoveryScore = ((planAdherence * 0.6) + ((10 - painRating) * 4)).round().clamp(0, 100);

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
          _isLoading = false;
        });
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
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Header Row with Logo and Dashboard Title
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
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
                      const Text(
                        'Dashboard',
                        style: TextStyle(
                          color: Color(0xFF072436),
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),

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
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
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
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 28),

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
                childAspectRatio: 1.25,
                children: [
                  // 1. Recovery Score (88%, Optimal)
                  _buildMetricCard(
                    title: 'Recovery Score',
                    value: '${data.recoveryScore}%',
                    badge: data.recoveryScore >= 75 ? 'Optimal' : (data.recoveryScore >= 40 ? 'Building' : 'Early'),
                    icon: Icons.favorite,
                    bgColor: const Color(0xFFE8F6F3),
                    borderColor: const Color(0xFFC7EBDD),
                    iconBgColor: Colors.white,
                    iconColor: const Color(0xFF10B981),
                    badgeTextColor: const Color(0xFF047857),
                    valueTextColor: const Color(0xFF072436),
                    titleTextColor: const Color(0xFF64748B),
                  ),

                  // 2. Plan Adherence (94%, High)
                  _buildMetricCard(
                    title: 'Plan Adherence',
                    value: '${data.planAdherence}%',
                    badge: data.planAdherence >= 80 ? 'High' : (data.planAdherence >= 50 ? 'Moderate' : 'Pending'),
                    icon: Icons.check_circle_outline_rounded,
                    bgColor: const Color(0xFF07374A),
                    borderColor: const Color(0xFF07374A),
                    iconBgColor: const Color(0xFF134E65),
                    iconColor: const Color(0xFF10B981),
                    badgeTextColor: Colors.white,
                    valueTextColor: Colors.white,
                    titleTextColor: const Color(0xFF94A3B8),
                  ),

                  // 3. Pain Rating (2/10, Low Pain)
                  _buildMetricCard(
                    title: 'Pain Rating',
                    value: '${data.painRating}/10',
                    badge: data.painRating <= 3 ? 'Low Pain' : (data.painRating <= 6 ? 'Moderate' : 'High Pain'),
                    icon: Icons.show_chart_rounded,
                    bgColor: const Color(0xFFE8F6F3),
                    borderColor: const Color(0xFFC7EBDD),
                    iconBgColor: Colors.white,
                    iconColor: const Color(0xFF10B981),
                    badgeTextColor: const Color(0xFF047857),
                    valueTextColor: const Color(0xFF072436),
                    titleTextColor: const Color(0xFF64748B),
                  ),

                  // 4. Gait Speed (1.38 m/s, Target: 1.4)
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

                  // 5. Stride Length (0.68 m, Normal)
                  _buildMetricCard(
                    title: 'Stride Length',
                    value: '${data.strideLength}',
                    unit: ' m',
                    badge: 'Normal',
                    icon: Icons.attach_file_rounded,
                    bgColor: const Color(0xFFF8FAFC),
                    borderColor: const Color(0xFFE2E8F0),
                    iconBgColor: const Color(0xFFE2E8F0),
                    iconColor: const Color(0xFF475569),
                    badgeTextColor: const Color(0xFF475569),
                    valueTextColor: const Color(0xFF072436),
                    titleTextColor: const Color(0xFF64748B),
                  ),

                  // 6. Posture Angle (4.2°, Correcting)
                  _buildMetricCard(
                    title: 'Posture Angle',
                    value: '${data.postureAngle}°',
                    badge: 'Correcting',
                    icon: Icons.explore_outlined,
                    bgColor: const Color(0xFFFEF9C3),
                    borderColor: const Color(0xFFFDE68A),
                    iconBgColor: Colors.white,
                    iconColor: const Color(0xFFD97706),
                    badgeTextColor: const Color(0xFFD97706),
                    valueTextColor: const Color(0xFF072436),
                    titleTextColor: const Color(0xFF64748B),
                  ),

                  // Optional: Heart Rate (bpm) — only if hardware data is present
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

                  // Optional: sEMG Activation — only if hardware data is present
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

              // Quick Actions Section Header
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

              // Quick Action Cards Grid (Yellow Card + Mint Card)
              Row(
                children: [
                  // Card 1: Log Pain / Daily check-in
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
                              'Record daily\nsymptoms',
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

                  // Card 2: View Progress / Trends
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
      padding: const EdgeInsets.all(16),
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
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconBgColor,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: iconColor, size: 18),
              ),
              Text(
                badge,
                style: TextStyle(
                  color: badgeTextColor,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RichText(
                text: TextSpan(
                  children: [
                    TextSpan(
                      text: value,
                      style: TextStyle(
                        color: valueTextColor,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (unit.isNotEmpty)
                      TextSpan(
                        text: unit,
                        style: TextStyle(
                          color: valueTextColor,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                title,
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
