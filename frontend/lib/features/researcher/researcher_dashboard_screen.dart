import 'dart:convert';

import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../core/app_colors.dart';
import '../../widgets/custom_line_chart.dart';

class ResearcherDashboardScreen extends StatefulWidget {
  const ResearcherDashboardScreen({super.key});

  @override
  State<ResearcherDashboardScreen> createState() => _ResearcherDashboardScreenState();
}

class _ResearcherDashboardScreenState extends State<ResearcherDashboardScreen> {
  int _totalEnrolled = 0;
  int _interventionCount = 0;
  int _controlCount = 0;
  double _meanAdherence = 0.0;

  List<String> _weeks = [];
  List<double> _interventionGait = [];
  List<double> _controlGait = [];

  @override
  void initState() {
    super.initState();
    _loadMetrics();
  }

  Future<void> _loadMetrics() async {
    try {
      final res = await ApiClient.get('/api/v1/researcher/dashboard');
      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        if (mounted) {
          setState(() {
            _totalEnrolled = data['total_enrolled'] ?? 0;
            _interventionCount = data['intervention_count'] ?? 0;
            _controlCount = data['control_count'] ?? 0;
            _meanAdherence = ((data['average_adherence'] ?? 0.0) as num).toDouble();

            final List<dynamic> trends = data['gait_trend_comparison'] ?? [];
            _weeks = trends.map((t) => (t['week'] ?? '').toString()).toList();
            _interventionGait = trends.map((t) => ((t['intervention'] ?? 0.0) as num).toDouble()).toList();
            _controlGait = trends.map((t) => ((t['control'] ?? 0.0) as num).toDouble()).toList();
          });
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final weeks = _weeks;
    final interventionGait = _interventionGait;
    final controlGait = _controlGait;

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

                  // RCT Phase Pill
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8F6F3),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFC7EBDD)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.science_rounded, color: Color(0xFF0D9488), size: 14),
                        SizedBox(width: 4),
                        Text(
                          'Active RCT',
                          style: TextStyle(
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
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Expanded(
                          child: Text(
                            'ACL Rehab Clinical Trial',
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
                            'IRB-2026-904',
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
                    const Text(
                      'Sensor-driven adaptive rehabilitation vs conventional static protocol in post-operative ACL reconstruction.',
                      style: TextStyle(
                        color: Color(0xFFE2E8F0),
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 22),

              // Aggregate Stat Cards (2x2 Grid)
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
                    subtitle: 'Target: 50 athletes',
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
                    subtitle: 'Protocol compliance',
                    icon: Icons.verified_rounded,
                    bgColor: const Color(0xFFFEFCE8),
                    borderColor: const Color(0xFFFDE68A),
                    iconColor: const Color(0xFFD97706),
                    valueColor: const Color(0xFFB45309),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // RCT Group Outcome Comparison Section Header & Legend
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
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
                  // Legend
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Color(0xFF0D9488),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 3),
                      const Text('Interv.', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF0D9488))),
                      const SizedBox(width: 8),
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Color(0xFF072436),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 3),
                      const Text('Control', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF072436))),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Comparative Gait Progression Chart Card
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
                      crossAxisAlignment: CrossAxisAlignment.center,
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
                          child: const Text(
                            '+18.6% Δ',
                            style: TextStyle(
                              color: Color(0xFF0D9488),
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Week Tabs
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
                    const SizedBox(height: 14),

                    // Intervention (Teal) vs Control (Navy) trend lines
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
                          values: interventionGait,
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
                          values: controlGait,
                          labels: const [],
                          lineColor: const Color(0xFF072436),
                          gradientColor: const Color(0xFF072436),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Key comparison summary table (responsive with Expanded)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Expanded(child: _buildComparisonMetric('Gait (W6)', '1.40', '1.18 m/s')),
                          Container(width: 1, height: 28, color: const Color(0xFFE2E8F0)),
                          Expanded(child: _buildComparisonMetric('Pain Index', '1.5', '3.1 / 10')),
                          Container(width: 1, height: 28, color: const Color(0xFFE2E8F0)),
                          Expanded(child: _buildComparisonMetric('Adherence', '94.2%', '82.5%')),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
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
