import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api_client.dart';
import '../../core/ble_provider.dart';
import '../../widgets/custom_bar_chart.dart';
import '../../widgets/custom_line_chart.dart';

class RecoveryProgressScreen extends StatefulWidget {
  final int refreshTick;

  const RecoveryProgressScreen({
    super.key,
    this.refreshTick = 0,
  });

  @override
  State<RecoveryProgressScreen> createState() => _RecoveryProgressScreenState();
}

class _RecoveryProgressScreenState extends State<RecoveryProgressScreen> {
  List<double> _painValues = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0];
  List<double> _gaitValues = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0];
  List<double> _adherenceValues = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0];
  double _avgGaitSpeed = 0.0;
  int _dailySteps = 0;
  double _strideLength = 0.0;
  double _postureAngle = 0.0;
  int _currentAdherenceAvg = 0;
  String _gaitDeltaLabel = '0%';
  String _painTrendLabel = 'Stable';

  @override
  void initState() {
    super.initState();
    _loadProgressData();
  }

  @override
  void didUpdateWidget(covariant RecoveryProgressScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshTick >= 0 && widget.refreshTick != oldWidget.refreshTick) {
      _loadProgressData();
    }
  }

  Future<void> _loadProgressData() async {
    try {
      final profileRes = await ApiClient.get('/api/v1/athletes/me');
      if (profileRes.statusCode != 200) return;
      final profile = json.decode(profileRes.body) as Map<String, dynamic>;
      final athleteId = (profile['id'] ?? profile['_id'] ?? '').toString();
      if (athleteId.isEmpty) return;

      final results = await Future.wait([
        ApiClient.get('/api/v1/pain/athlete/$athleteId', queryParams: {'limit': '7'}),
        ApiClient.get('/api/v1/sensors/data/$athleteId', queryParams: {'limit': '50'}),
        ApiClient.get('/api/v1/exercises/athlete/$athleteId', queryParams: {'limit': '7'}),
      ]);

      List<double> painVals = List.filled(7, 0.0);
      String painTrend = 'No logs';
      if (results[0].statusCode == 200) {
        final logs = (json.decode(results[0].body)['data'] as List?) ?? [];
        if (logs.isNotEmpty) {
          final vals = logs.reversed.map((e) => ((e['pain_level'] ?? 0) as num).toDouble()).toList();
          if (vals.last < vals.first) {
            painTrend = 'Decreasing';
          } else if (vals.last > vals.first) {
            painTrend = 'Increasing';
          } else {
            painTrend = 'Stable';
          }
          while (vals.length < 7) {
            vals.insert(0, vals.first);
          }
          painVals = vals.sublist(vals.length - 7);
        }
      }

      List<double> gaitVals = List.filled(7, 0.0);
      double avgGs = 0.0;
      int steps = 0;
      double avgSl = 0.0;
      double avgPa = 0.0;
      String gaitDelta = '0%';

      if (results[1].statusCode == 200) {
        final sLogs = (json.decode(results[1].body)['data'] as List?) ?? [];
        if (sLogs.isNotEmpty) {
          final ordered = sLogs.reversed.toList();
          final gsList = ordered.map((e) => ((e['gs'] ?? 0) as num).toDouble()).toList();
          avgGs = gsList.reduce((a, b) => a + b) / gsList.length;
          steps = ordered.map((e) => ((e['sc'] ?? 0) as num).toInt()).reduce((a, b) => a > b ? a : b);
          final slList = ordered.map((e) => ((e['sl'] ?? 0) as num).toDouble()).toList();
          avgSl = slList.reduce((a, b) => a + b) / slList.length;
          avgPa = ((ordered.last['pa'] ?? 0) as num).toDouble();

          if (gsList.first > 0) {
            final pct = (((gsList.last - gsList.first) / gsList.first) * 100).round();
            gaitDelta = '${pct >= 0 ? '+' : ''}$pct%';
          } else if (gsList.last > 0) {
            gaitDelta = 'Live';
          }

          final recentGs = gsList.length > 7 ? gsList.sublist(gsList.length - 7) : List<double>.from(gsList);
          while (recentGs.length < 7) {
            recentGs.insert(0, recentGs.first);
          }
          gaitVals = recentGs;
        }
      }

      List<double> adhVals = List.filled(7, 0.0);
      int adhAvg = ((profile['adherence_percent'] ?? 0) as num).toInt();
      if (results[2].statusCode == 200) {
        final eLogs = (json.decode(results[2].body)['data'] as List?) ?? [];
        if (eLogs.isNotEmpty) {
          final vals = eLogs.reversed.map((raw) {
            final e = Map<String, dynamic>.from(raw as Map);
            final items = (e['exercises'] as List?) ?? [];
            final logDone = e['completed'] == true;
            if (items.isEmpty) return logDone ? 100.0 : 0.0;
            final doneCount = items.where((sub) {
              final m = Map<String, dynamic>.from(sub as Map);
              return m.containsKey('completed') ? m['completed'] == true : logDone;
            }).length;
            return (doneCount / items.length) * 100.0;
          }).toList();

          adhAvg = (vals.reduce((a, b) => a + b) / vals.length).round();
          while (vals.length < 7) {
            vals.insert(0, 0.0);
          }
          adhVals = vals.sublist(vals.length - 7);
        }
      }

      if (mounted) {
        setState(() {
          _painValues = painVals;
          _gaitValues = gaitVals;
          _adherenceValues = adhVals;
          _avgGaitSpeed = avgGs;
          _dailySteps = steps;
          _strideLength = avgSl;
          _postureAngle = avgPa;
          _currentAdherenceAvg = adhAvg;
          _gaitDeltaLabel = gaitDelta;
          _painTrendLabel = painTrend;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final ble = Provider.of<BleProvider>(context);
    final days = ['Day 1', 'Day 2', 'Day 3', 'Day 4', 'Day 5', 'Day 6', 'Day 7'];
    final weekDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final displayGs = ble.isConnected ? ble.gaitSpeed : _avgGaitSpeed;
    final displaySteps = ble.isConnected ? ble.stepCount : _dailySteps;
    final displaySl = ble.isConnected ? ble.strideLength : _strideLength;
    final displayPa = ble.isConnected ? ble.postureAngle : _postureAngle;

    final List<double> chartGaitValues;
    if (ble.isConnected && ble.liveGaitHistory.isNotEmpty) {
      final combined = [..._gaitValues, ...ble.liveGaitHistory];
      chartGaitValues = combined.sublist(combined.length - 7);
    } else {
      chartGaitValues = _gaitValues;
    }
    final String chartGaitBadge =
        ble.isConnected ? 'Live BLE' : _gaitDeltaLabel;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: RefreshIndicator(
          color: const Color(0xFF0D9488),
          onRefresh: _loadProgressData,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.north_east_rounded, color: Color(0xFF0D9488), size: 14),
                                const SizedBox(width: 4),
                                Text(
                                  chartGaitBadge,
                                  style: const TextStyle(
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
                                    padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                                    child: Text(
                                      day,
                                      style: const TextStyle(
                                        color: Color(0xFF072436),
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ))
                              .toList(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      CustomLineChart(
                        values: chartGaitValues,
                        labels: const [],
                        lineColor: const Color(0xFF0D9488),
                        gradientColor: const Color(0xFF0D9488),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // 2. Pain Rating Trend Chart Card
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
                                  'Pain Rating Trend (0–10 Scale)',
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
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.show_chart_rounded, color: Color(0xFFD97706), size: 14),
                                const SizedBox(width: 4),
                                Text(
                                  _painTrendLabel,
                                  style: const TextStyle(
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
                                    padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                                    child: Text(
                                      day,
                                      style: const TextStyle(
                                        color: Color(0xFFD97706),
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ))
                              .toList(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      CustomLineChart(
                        values: _painValues,
                        labels: const [],
                        lineColor: const Color(0xFFD97706),
                        gradientColor: const Color(0xFFD97706),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // 3. Weekly Exercise Adherence Chart Card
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
                                  'Exercise Plan Adherence (%)',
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
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.calendar_today_rounded, color: Color(0xFF0D9488), size: 13),
                                const SizedBox(width: 6),
                                Text(
                                  '$_currentAdherenceAvg% Avg',
                                  style: const TextStyle(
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
                      CustomBarChart(
                        values: _adherenceValues,
                        labels: weekDays,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 28),

                const Text(
                  'Current Snapshot',
                  style: TextStyle(
                    color: Color(0xFF072436),
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 16),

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
                      value: '${displayGs.toStringAsFixed(2)} m/s',
                      label: 'Avg Gait Speed',
                    ),
                    _buildSnapshotCard(
                      icon: Icons.local_fire_department_outlined,
                      value: '$displaySteps',
                      label: 'Daily Steps',
                    ),
                    _buildSnapshotCard(
                      icon: Icons.square_foot_rounded,
                      value: '${displaySl.toStringAsFixed(2)} m',
                      label: 'Stride Length',
                    ),
                    _buildSnapshotCard(
                      icon: Icons.explore_outlined,
                      value: '${displayPa.toStringAsFixed(1)}°',
                      label: 'Posture Angle',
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
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: const TextStyle(
                    color: Color(0xFF072436),
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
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
