import 'dart:convert';

import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../core/file_download_service.dart';
import '../../core/toast_service.dart';

class ResearcherExportScreen extends StatefulWidget {
  const ResearcherExportScreen({super.key});

  @override
  State<ResearcherExportScreen> createState() => _ResearcherExportScreenState();
}

class _ResearcherExportScreenState extends State<ResearcherExportScreen> {
  bool _isExportingStudy = false;
  bool _isExportingSensor = false;

  String? _selectedPatient;
  List<String> _patients = [];

  @override
  void initState() {
    super.initState();
    _loadPatients();
  }

  Future<void> _loadPatients() async {
    try {
      final res = await ApiClient.get('/api/v1/researcher/athletes');
      if (res.statusCode == 200) {
        final body = json.decode(res.body);
        final List<dynamic> list = body['data'] ?? [];
        if (mounted) {
          final pStrings = <String>[];
          for (final p in list) {
            final id = p['id']?.toString() ?? p['_id']?.toString() ?? '';
            if (id.isEmpty) continue;
            final name = p['name'] ?? p['full_name'] ?? 'Athlete';
            final grp = p['study_group'] ?? 'Unassigned';
            pStrings.add('$id ($name - $grp)');
          }
          setState(() {
            _patients = pStrings;
            _selectedPatient = pStrings.isNotEmpty ? pStrings.first : null;
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _exportFullStudyCsv() async {
    setState(() => _isExportingStudy = true);
    ToastService.show(
      context,
      'Generating and downloading study CSV...',
      type: ToastType.info,
    );

    try {
      await FileDownloadService.downloadAndShareStudyCsv();
      if (mounted) {
        ToastService.show(
          context,
          'Study CSV successfully exported!',
          type: ToastType.success,
        );
      }
    } catch (e) {
      if (mounted) {
        ToastService.show(context, 'Export error: $e', type: ToastType.error);
      }
    } finally {
      if (mounted) setState(() => _isExportingStudy = false);
    }
  }

  Future<void> _exportAthleteSensorCsv() async {
    final selected = _selectedPatient;
    if (selected == null || selected.isEmpty) {
      ToastService.show(context, 'No enrolled athletes available to export.', type: ToastType.error);
      return;
    }
    setState(() => _isExportingSensor = true);
    final athId = selected.split(' ').first;
    ToastService.show(
      context,
      'Exporting raw sensor stream for $athId...',
      type: ToastType.info,
    );

    try {
      await FileDownloadService.downloadAndShareSensorCsv(athId);
      if (mounted) {
        ToastService.show(
          context,
          'Sensor CSV for $athId exported successfully!',
          type: ToastType.success,
        );
      }
    } catch (e) {
      if (mounted) {
        ToastService.show(context, 'Export error: $e', type: ToastType.error);
      }
    } finally {
      if (mounted) setState(() => _isExportingSensor = false);
    }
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
              // Header
              const Text(
                'Data Export & SPSS',
                style: TextStyle(
                  color: Color(0xFF072436),
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Export consolidated research datasets ready for statistical analysis in SPSS, R, Python, or Stata.',
                style: TextStyle(color: Color(0xFF64748B), fontSize: 13, height: 1.35),
              ),

              const SizedBox(height: 24),

              // Primary Action: Full Study Dataset CSV
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE8F6F3),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.table_chart_rounded, color: Color(0xFF0D9488), size: 24),
                        ),
                        const SizedBox(width: 14),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Consolidated Study Dataset',
                                style: TextStyle(
                                  color: Color(0xFF072436),
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'GET /api/v1/reports/export/csv',
                                style: TextStyle(
                                  color: Color(0xFF94A3B8),
                                  fontSize: 11,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    const Text(
                      'Includes all enrolled athletes across Intervention and Control arms with demographics, sensor gait aggregates, pain logs, protocol adherence, and clinical assessment scores (IKDC, LEFS, MMT, Y-Balance).',
                      style: TextStyle(color: Color(0xFF475569), fontSize: 12.5, height: 1.4),
                    ),

                    const SizedBox(height: 14),

                    // Dataset Columns Chips
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _buildDataChip('study_group'),
                        _buildDataChip('gait_speed_avg'),
                        _buildDataChip('stride_length_avg'),
                        _buildDataChip('posture_angle_avg'),
                        _buildDataChip('hr_avg'),
                        _buildDataChip('pain_avg'),
                        _buildDataChip('lefs_scores'),
                        _buildDataChip('adherence_pct'),
                      ],
                    ),

                    const SizedBox(height: 20),

                    // Export Button
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: _isExportingStudy ? null : _exportFullStudyCsv,
                        icon: _isExportingStudy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                              )
                            : const Icon(Icons.file_download_rounded, size: 20),
                        label: Text(
                          _isExportingStudy ? 'Preparing CSV Dataset...' : 'Export Full Study CSV',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0D9488),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // Secondary Action: Per-Athlete Raw Sensor Stream CSV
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
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.sensors_rounded, color: Color(0xFF072436), size: 24),
                        ),
                        const SizedBox(width: 14),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Raw High-Frequency Sensor Stream',
                                style: TextStyle(
                                  color: Color(0xFF072436),
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'GET /api/v1/reports/sensor-csv/{id}',
                                style: TextStyle(
                                  color: Color(0xFF94A3B8),
                                  fontSize: 11,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 14),

                    const Text(
                      'Export raw timestamped IMU packets (gs, sc, sl, pa, hr, emg) for kinematic signal processing.',
                      style: TextStyle(color: Color(0xFF64748B), fontSize: 12.5, height: 1.35),
                    ),

                    const SizedBox(height: 14),

                    // Athlete selector dropdown
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _selectedPatient,
                          hint: const Text('No enrolled athletes yet'),
                          isExpanded: true,
                          style: const TextStyle(color: Color(0xFF072436), fontSize: 13, fontWeight: FontWeight.w600),
                          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF64748B)),
                          onChanged: (val) {
                            if (val != null) {
                              setState(() => _selectedPatient = val);
                            }
                          },
                          items: _patients.map((p) {
                            return DropdownMenuItem<String>(
                              value: p,
                              child: Text(p, overflow: TextOverflow.ellipsis),
                            );
                          }).toList(),
                        ),
                      ),
                    ),

                    const SizedBox(height: 18),

                    // Export Button
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: _isExportingSensor ? null : _exportAthleteSensorCsv,
                        icon: _isExportingSensor
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(color: Color(0xFF072436), strokeWidth: 2),
                              )
                            : const Icon(Icons.download_rounded, size: 20, color: Color(0xFF072436)),
                        label: Text(
                          _isExportingSensor ? 'Streaming Sensor Data...' : 'Export Athlete Sensor CSV',
                          style: const TextStyle(
                            color: Color(0xFF072436),
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                        ),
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

  Widget _buildDataChip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFE2E8F0),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Color(0xFF334155),
          fontSize: 11,
          fontFamily: 'monospace',
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
