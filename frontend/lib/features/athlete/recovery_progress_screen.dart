import 'dart:convert';

import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../widgets/custom_bar_chart.dart';
import '../../widgets/custom_line_chart.dart';

class RecoveryProgressScreen extends StatefulWidget {
  const RecoveryProgressScreen({super.key});

  @override
  State<RecoveryProgressScreen> createState() => _RecoveryProgressScreenState();
}

class _RecoveryProgressScreenState extends State<RecoveryProgressScreen> {
  List<double> _painValues = [6.0, 5.0, 4.0, 3.0, 3.0, 2.0, 2.0];
  final List<double> _gaitValues = [0.95, 1.02, 1.10, 1.18, 1.24, 1.31, 1.38];
  final List<double> _adherenceValues = [100.0, 85.0, 100.0, 90.0, 100.0, 80.0, 100.0];

  @override
  void initState() {
    super.initState();
    _loadProgressData();
  }

  Future<void> _loadProgressData() async {
    try {
      final profileRes = await ApiClient.get('/api/v1/athletes/me');
      if (profileRes.statusCode == 200) {
        final profile = json.decode(profileRes.body);
        final athleteId = profile['id']?.toString() ?? profile['_id']?.toString() ?? '';
        if (athleteId.isNotEmpty) {
          final painRes = await ApiClient.get('/api/v1/pain/athlete/$athleteId?limit=7');
          if (painRes.statusCode == 200) {
            final body = json.decode(painRes.body);
            final List<dynamic> logs = body['data'] ?? [];
            if (logs.isNotEmpty) {
              final vals = logs.map((e) => ((e['pain_level'] ?? 0) as num).toDouble()).toList();
              while (vals.length < 7) {
                vals.insert(0, vals.first);
              }
              if (mounted) {
                setState(() {
                  _painValues = vals.sublist(vals.length - 7);
                });
              }
            }
          }
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final days = ['Day 1', 'Day 2', 'Day 3', 'Day 4', 'Day 5', 'Day 6', 'Day 7'];
    final gaitValues = _gaitValues;
    final painValues = _painValues;
    final adherenceValues = _adherenceValues;
    final weekDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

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
                'Progress',
                style: TextStyle(
                  color: Color(0xFF072436),
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 16),

              // 1. Gait Speed Progression Chart Card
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
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Gait Speed Progression (m/s)',
                                style: TextStyle(
                                  color: Color(0xFF072436),
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  height: 1.2,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Target baseline: 1.40 m/s',
                                style: TextStyle(
                                  color: Color(0xFF94A3B8),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE8F6F3),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.north_east_rounded, color: Color(0xFF0D9488), size: 14),
                              SizedBox(width: 4),
                              Text(
                                '+12%',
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
                    const SizedBox(height: 16),

                    // Day Tabs Row
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: days
                            .map((day) => Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                                  child: Text(
                                    day,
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

                    const SizedBox(height: 12),

                    // Line Chart
                    CustomLineChart(
                      values: gaitValues,
                      labels: const [],
                      lineColor: const Color(0xFF0D9488),
                      gradientColor: const Color(0xFF0D9488),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // 2. Pain Rating Trend (1–10 Scale) Chart Card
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
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Pain Rating Trend (1–10 Scale)',
                                style: TextStyle(
                                  color: Color(0xFF072436),
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  height: 1.2,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Daily subjective pain log',
                                style: TextStyle(
                                  color: Color(0xFF94A3B8),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF08A),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.show_chart_rounded, color: Color(0xFFD97706), size: 14),
                              SizedBox(width: 4),
                              Text(
                                'Decreasing',
                                style: TextStyle(
                                  color: Color(0xFFD97706),
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Day Tabs Row
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEFCE8),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: days
                            .map((day) => Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                                  child: Text(
                                    day,
                                    style: const TextStyle(
                                      color: Color(0xFFD97706),
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ))
                            .toList(),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Line Chart
                    CustomLineChart(
                      values: painValues,
                      labels: const [],
                      lineColor: const Color(0xFFD97706),
                      gradientColor: const Color(0xFFD97706),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // 3. Weekly Exercise Adherence (%) Chart Card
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
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Weekly Exercise Adherence (%)',
                                style: TextStyle(
                                  color: Color(0xFF072436),
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  height: 1.2,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Target: 100% completed',
                                style: TextStyle(
                                  color: Color(0xFF94A3B8),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE8F6F3),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.calendar_today_rounded, color: Color(0xFF0D9488), size: 13),
                              SizedBox(width: 6),
                              Text(
                                '94% Avg',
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
                    const SizedBox(height: 16),

                    // Bar Chart
                    CustomBarChart(
                      values: adherenceValues,
                      labels: weekDays,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 28),

              // Section: Current Snapshot
              const Text(
                'Current Snapshot',
                style: TextStyle(
                  color: Color(0xFF072436),
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 16),

              // 2x2 Grid Cards (Mint green tint cards)
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                childAspectRatio: 1.15,
                children: [
                  _buildSnapshotCard(
                    icon: Icons.directions_walk_rounded,
                    value: '1.38 m/s',
                    label: 'Avg Gait Speed',
                  ),
                  _buildSnapshotCard(
                    icon: Icons.local_fire_department_outlined,
                    value: '8,420',
                    label: 'Daily Steps',
                  ),
                  _buildSnapshotCard(
                    icon: Icons.square_foot_rounded,
                    value: '0.68 m',
                    label: 'Stride Length',
                  ),
                  _buildSnapshotCard(
                    icon: Icons.explore_outlined,
                    value: '4.2°',
                    label: 'Posture Angle',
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

  Widget _buildSnapshotCard({
    required IconData icon,
    required String value,
    required String label,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F6F3),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFC7EBDD)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: const Color(0xFF0D9488), size: 20),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(
                  color: Color(0xFF072436),
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: const TextStyle(
                  color: Color(0xFF475569),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
