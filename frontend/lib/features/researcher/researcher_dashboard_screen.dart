import 'dart:convert';

import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../core/app_colors.dart';
import '../../core/toast_service.dart';
import '../../widgets/custom_line_chart.dart';

class ResearcherDashboardScreen extends StatefulWidget {
  final int refreshTick;
  final VoidCallback? onStudyGroupChanged;

  const ResearcherDashboardScreen({
    super.key,
    this.refreshTick = 0,
    this.onStudyGroupChanged,
  });

  @override
  State<ResearcherDashboardScreen> createState() => _ResearcherDashboardScreenState();
}

class _ResearcherDashboardScreenState extends State<ResearcherDashboardScreen> {
  int _totalEnrolled = 0;
  int _interventionCount = 0;
  int _controlCount = 0;
  double _meanAdherence = 0.0;

  double _intervGaitAvg = 0.0;
  double _ctrlGaitAvg = 0.0;
  double _intervPainAvg = 0.0;
  double _ctrlPainAvg = 0.0;
  double _intervAdhAvg = 0.0;
  double _ctrlAdhAvg = 0.0;

  int _totalSensorPackets = 0;
  double _cohortAvgGait = 0.0;
  double _cohortAvgStride = 0.0;
  double _cohortAvgAngle = 0.0;

  List<String> _weeks = [];
  List<double> _interventionGait = [];
  List<double> _controlGait = [];
  List<Map<String, dynamic>> _athletes = [];

  @override
  void initState() {
    super.initState();
    _loadMetrics();
  }

  @override
  void didUpdateWidget(covariant ResearcherDashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshTick >= 0 && widget.refreshTick != oldWidget.refreshTick) {
      _loadMetrics();
    }
  }

  Future<void> _loadMetrics() async {
    try {
      final results = await Future.wait([
        ApiClient.get('/api/v1/researcher/dashboard'),
        ApiClient.get('/api/v1/researcher/athletes'),
      ]);

      if (results[0].statusCode == 200) {
        final data = json.decode(results[0].body) as Map<String, dynamic>;
        final grp = (data['group_comparisons'] as Map<String, dynamic>?) ?? {};
        final interv = (grp['intervention'] as Map<String, dynamic>?) ?? {};
        final ctrl = (grp['control'] as Map<String, dynamic>?) ?? {};
        final cohort = (data['cohort_telemetry'] as Map<String, dynamic>?) ?? {};
        final List<dynamic> trends = data['gait_trend_comparison'] ?? [];

        List<Map<String, dynamic>> loadedAthletes = _athletes;
        if (results[1].statusCode == 200) {
          final athBody = json.decode(results[1].body);
          loadedAthletes = ((athBody['data'] as List?) ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        }

        if (mounted) {
          setState(() {
            _totalEnrolled = ((data['total_enrolled'] ?? 0) as num).toInt();
            _interventionCount = ((data['intervention_count'] ?? 0) as num).toInt();
            _controlCount = ((data['control_count'] ?? 0) as num).toInt();
            _meanAdherence = ((data['average_adherence'] ?? 0.0) as num).toDouble();

            _intervGaitAvg = ((interv['avg_gait_speed'] ?? 0.0) as num).toDouble();
            _ctrlGaitAvg = ((ctrl['avg_gait_speed'] ?? 0.0) as num).toDouble();
            _intervPainAvg = ((interv['avg_pain_level'] ?? 0.0) as num).toDouble();
            _ctrlPainAvg = ((ctrl['avg_pain_level'] ?? 0.0) as num).toDouble();
            _intervAdhAvg = ((interv['avg_adherence'] ?? 0.0) as num).toDouble();
            _ctrlAdhAvg = ((ctrl['avg_adherence'] ?? 0.0) as num).toDouble();

            _totalSensorPackets = ((cohort['total_sensor_packets'] ?? 0) as num).toInt();
            _cohortAvgGait = ((cohort['avg_gait_speed'] ?? 0.0) as num).toDouble();
            _cohortAvgStride = ((cohort['avg_stride_length'] ?? 0.0) as num).toDouble();
            _cohortAvgAngle = ((cohort['avg_posture_angle'] ?? 0.0) as num).toDouble();

            _weeks = trends.map((t) => (t['week'] ?? '').toString()).toList();
            _interventionGait = trends.map((t) => ((t['intervention'] ?? 0.0) as num).toDouble()).toList();
            _controlGait = trends.map((t) => ((t['control'] ?? 0.0) as num).toDouble()).toList();
            _athletes = loadedAthletes;
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _assignStudyGroup(String athleteId, String? group) async {
    try {
      final res = await ApiClient.put(
        '/api/v1/athletes/$athleteId/study-group',
        body: {'study_group': group},
      );
      if (res.statusCode == 200) {
        await _loadMetrics();
        widget.onStudyGroupChanged?.call();
        if (mounted) {
          ToastService.show(
            context,
            'Updated study arm to ${group ?? "unassigned"}!',
            type: ToastType.success,
          );
        }
      } else {
        throw ApiException.fromResponse(res);
      }
    } catch (e) {
      if (mounted) {
        ToastService.show(context, ApiClient.formatError(e), type: ToastType.error);
      }
    }
  }

  String get _gaitDeltaBadge {
    if (_ctrlGaitAvg > 0) {
      final pct = (((_intervGaitAvg - _ctrlGaitAvg) / _ctrlGaitAvg) * 100);
      return '${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(1)}% Δ';
    }
    return '${_cohortAvgGait.toStringAsFixed(2)} m/s';
  }

  @override
  Widget build(BuildContext context) {
    final weeks = _weeks;
    final interventionGait = _interventionGait;
    final controlGait = _controlGait;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: RefreshIndicator(
          color: const Color(0xFF0D9488),
          onRefresh: _loadMetrics,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Header Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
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
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F6F3),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFC7EBDD)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.sensors_rounded, color: Color(0xFF0D9488), size: 14),
                          const SizedBox(width: 4),
                          Text(
                            '$_totalSensorPackets pkts',
                            style: const TextStyle(
                              color: Color(0xFF047857),
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 18),

                // Study Overview Banner
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF07374A), Color(0xFF08546A)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF07374A).withValues(alpha: 0.2),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Expanded(
                            child: Text(
                              'ACL Rehab Telemetry Cohort',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0D9488),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Text(
                              'LIVE DATA',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Cohort Sensor Means: Gait ${_cohortAvgGait.toStringAsFixed(2)} m/s • Stride ${_cohortAvgStride.toStringAsFixed(2)} m • Limb Angle ${_cohortAvgAngle.toStringAsFixed(1)}°',
                        style: const TextStyle(
                          color: Color(0xFFE2E8F0),
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 22),

                const Text(
                  'Enrollment & Adherence Overview',
                  style: TextStyle(
                    color: Color(0xFF072436),
                    fontSize: 16.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 12),

                GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 1.25,
                  children: [
                    _buildStatCard(
                      title: 'Total Enrolled',
                      value: _totalEnrolled.toString(),
                      subtitle: '$_totalSensorPackets BLE readings',
                      icon: Icons.groups_rounded,
                      bgColor: const Color(0xFFF8FAFC),
                      borderColor: const Color(0xFFE2E8F0),
                      iconColor: const Color(0xFF072436),
                      valueColor: const Color(0xFF072436),
                    ),
                    _buildStatCard(
                      title: 'Intervention Arm',
                      value: _interventionCount.toString(),
                      subtitle: 'Adaptive feedback',
                      icon: Icons.auto_awesome_rounded,
                      bgColor: const Color(0xFFE8F6F3),
                      borderColor: const Color(0xFFC7EBDD),
                      iconColor: const Color(0xFF0D9488),
                      valueColor: const Color(0xFF0D9488),
                    ),
                    _buildStatCard(
                      title: 'Control Arm',
                      value: _controlCount.toString(),
                      subtitle: 'Static protocol',
                      icon: Icons.assignment_outlined,
                      bgColor: const Color(0xFFF1F5F9),
                      borderColor: const Color(0xFFCBD5E1),
                      iconColor: const Color(0xFF475569),
                      valueColor: const Color(0xFF072436),
                    ),
                    _buildStatCard(
                      title: 'Mean Adherence',
                      value: '${_meanAdherence.toStringAsFixed(1)}%',
                      subtitle: 'Exercise completion',
                      icon: Icons.verified_rounded,
                      bgColor: const Color(0xFFFEFCE8),
                      borderColor: const Color(0xFFFDE68A),
                      iconColor: const Color(0xFFD97706),
                      valueColor: const Color(0xFFB45309),
                    ),
                  ],
                ),

                const SizedBox(height: 24),

                // RCT Group Outcome Comparison Section
                Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'RCT Group Comparison',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Color(0xFF072436),
                              fontSize: 16.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Intervention (Adaptive) vs Control (Static)',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: Color(0xFF64748B), fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(color: Color(0xFF0D9488), shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 3),
                        const Text('Interv.', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF0D9488))),
                        const SizedBox(width: 8),
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(color: Color(0xFF072436), shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 3),
                        const Text('Control', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF072436))),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),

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
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Expanded(
                            child: Text(
                              'Mean Gait Speed Trajectory (m/s)',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Color(0xFF072436),
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE8F6F3),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              _gaitDeltaBadge,
                              style: const TextStyle(
                                color: Color(0xFF0D9488),
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (weeks.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: weeks
                                .map((w) => Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                                      child: Text(
                                        w,
                                        style: const TextStyle(
                                          color: Color(0xFF072436),
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ))
                                .toList(),
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.show_chart_rounded, size: 15, color: Color(0xFF0D9488)),
                              SizedBox(width: 5),
                              Text('Intervention (Adaptive)', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF0D9488))),
                            ],
                          ),
                          const SizedBox(height: 4),
                          CustomLineChart(
                            values: interventionGait.isEmpty ? [0.0, 0.0] : interventionGait,
                            labels: const [],
                            lineColor: const Color(0xFF0D9488),
                            gradientColor: const Color(0xFF0D9488),
                          ),
                          const SizedBox(height: 10),
                          const Row(
                            children: [
                              Icon(Icons.show_chart_rounded, size: 15, color: Color(0xFF072436)),
                              SizedBox(width: 5),
                              Text('Control (Static Protocol)', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF072436))),
                            ],
                          ),
                          const SizedBox(height: 4),
                          CustomLineChart(
                            values: controlGait.isEmpty ? [0.0, 0.0] : controlGait,
                            labels: const [],
                            lineColor: const Color(0xFF072436),
                            gradientColor: const Color(0xFF072436),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Live Group Comparison Table (Zero Dummy Numbers)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _buildComparisonMetric(
                                'Mean Gait',
                                _intervGaitAvg.toStringAsFixed(2),
                                '${_ctrlGaitAvg.toStringAsFixed(2)} m/s',
                              ),
                            ),
                            Container(width: 1, height: 28, color: const Color(0xFFE2E8F0)),
                            Expanded(
                              child: _buildComparisonMetric(
                                'Pain Index',
                                _intervPainAvg.toStringAsFixed(1),
                                '${_ctrlPainAvg.toStringAsFixed(1)} / 10',
                              ),
                            ),
                            Container(width: 1, height: 28, color: const Color(0xFFE2E8F0)),
                            Expanded(
                              child: _buildComparisonMetric(
                                'Adherence',
                                '${_intervAdhAvg.toStringAsFixed(1)}%',
                                '${_ctrlAdhAvg.toStringAsFixed(1)}%',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Live Participant Sensor Ratings & Study Arm Assignment Table
                const Text(
                  'Participant Sensor Ratings & Study Arms',
                  style: TextStyle(
                    color: Color(0xFF072436),
                    fontSize: 16.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Real-time BLE kinematic values & clinical scores per participant for independent statistical verification.',
                  style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
                ),
                const SizedBox(height: 12),

                if (_athletes.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: const Text(
                      'No athlete participants enrolled yet.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _athletes.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, idx) {
                      final a = _athletes[idx];
                      final athId = (a['id'] ?? a['_id'] ?? '').toString();
                      final name = (a['full_name'] ?? 'Athlete').toString();
                      final age = a['age'] != null ? ' (${a['age']}y)' : '';
                      final sport = (a['sport'] ?? 'ACL').toString();
                      final week = a['recovery_week'] ?? 1;
                      final gs = ((a['latest_gs'] ?? 0.0) as num).toStringAsFixed(2);
                      final sl = ((a['latest_sl'] ?? 0.0) as num).toStringAsFixed(2);
                      final pa = ((a['latest_pa'] ?? 0.0) as num).toStringAsFixed(1);
                      final sc = ((a['latest_sc'] ?? 0) as num).toInt();
                      final pain = a['pain_severity'] ?? 0;
                      final adh = a['adherence_percent'] ?? 0;
                      final prog = a['progress_percent'] ?? 0;
                      final currentGroup = a['study_group']?.toString();

                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    '$name$age • $sport (W$week)',
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Color(0xFF072436),
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: const Color(0xFFE2E8F0)),
                                  ),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<String>(
                                      value: (currentGroup == 'intervention' || currentGroup == 'control')
                                          ? currentGroup
                                          : 'unassigned',
                                      isDense: true,
                                      style: const TextStyle(
                                        color: Color(0xFF0D9488),
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                      items: const [
                                        DropdownMenuItem(value: 'unassigned', child: Text('Unassigned')),
                                        DropdownMenuItem(value: 'intervention', child: Text('Intervention')),
                                        DropdownMenuItem(value: 'control', child: Text('Control')),
                                      ],
                                      onChanged: (val) {
                                        if (athId.isEmpty) return;
                                        _assignStudyGroup(athId, val == 'unassigned' ? null : val);
                                      },
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                _valPill('Gait: $gs m/s'),
                                _valPill('Stride: $sl m'),
                                _valPill('Angle: $pa°'),
                                _valPill('Steps: $sc'),
                                _valPill('Pain: $pain/10'),
                                _valPill('Adh: $adh% • Rec: $prog%'),
                              ],
                            ),
                          ],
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

  Widget _valPill(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFF334155),
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _buildStatCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color bgColor,
    required Color borderColor,
    required Color iconColor,
    required Color valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Icon(icon, color: iconColor, size: 16),
            ],
          ),
          Text(
            value,
            style: TextStyle(
              color: valueColor,
              fontSize: 20,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            subtitle,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF94A3B8),
              fontSize: 10,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildComparisonMetric(String label, String intervValue, String ctrlValue) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 10, color: Color(0xFF64748B), fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(intervValue, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0D9488))),
              const Text(' vs ', style: TextStyle(fontSize: 9, color: Color(0xFF94A3B8))),
              Text(ctrlValue, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF072436))),
            ],
          ),
        ),
      ],
    );
  }
}
