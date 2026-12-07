import 'dart:convert';

import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../core/file_download_service.dart';
import '../../core/toast_service.dart';

class ResearcherExportScreen extends StatefulWidget {
  final int refreshTick;

  const ResearcherExportScreen({super.key, this.refreshTick = 0});

  @override
  State<ResearcherExportScreen> createState() => _ResearcherExportScreenState();
}

class _ResearcherExportScreenState extends State<ResearcherExportScreen> {
  bool _isExportingStudyCsv = false;
  bool _isExportingCohortPdf = false;
  bool _isExportingSensorCsv = false;
  bool _isExportingAthletePdf = false;

  String? _selectedAthleteId;
  List<Map<String, String>> _athletes = [];

  @override
  void initState() {
    super.initState();
    _loadPatients();
  }

  @override
  void didUpdateWidget(covariant ResearcherExportScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshTick >= 0 && widget.refreshTick != oldWidget.refreshTick) {
      _loadPatients();
    }
  }

  Future<void> _loadPatients() async {
    try {
      final res = await ApiClient.get('/api/v1/researcher/athletes');
      if (res.statusCode == 200) {
        final body = json.decode(res.body);
        final List<dynamic> list = body['data'] ?? [];
        if (mounted) {
          final parsed = <Map<String, String>>[];
          for (final p in list) {
            final id = p['id']?.toString() ?? p['_id']?.toString() ?? '';
            if (id.isEmpty) continue;
            final name = (p['name'] ?? p['full_name'] ?? 'Athlete').toString();
            final grp = (p['study_group'] ?? 'unassigned').toString();
            final wk = (p['recovery_week'] ?? 1).toString();
            parsed.add({
              'id': id,
              'name': name,
              'label': '$name ($grp • Week $wk)',
            });
          }
          setState(() {
            _athletes = parsed;
            if (parsed.isNotEmpty &&
                (_selectedAthleteId == null || !parsed.any((a) => a['id'] == _selectedAthleteId))) {
              _selectedAthleteId = parsed.first['id'];
            }
          });
        }
      }
    } catch (_) {}
  }

  Map<String, String>? get _currentAthlete {
    if (_selectedAthleteId == null || _athletes.isEmpty) return null;
    return _athletes.firstWhere(
      (a) => a['id'] == _selectedAthleteId,
      orElse: () => _athletes.first,
    );
  }

  Future<void> _exportFullStudyCsv() async {
    setState(() => _isExportingStudyCsv = true);
    ToastService.show(context, 'Generating consolidated study CSV dataset...', type: ToastType.info);
    try {
      await FileDownloadService.downloadAndShareStudyCsv();
      if (mounted) {
        ToastService.show(context, 'Study CSV dataset exported!', type: ToastType.success);
      }
    } catch (e) {
      if (mounted) {
        ToastService.show(context, ApiClient.formatError(e), type: ToastType.error);
      }
    } finally {
      if (mounted) setState(() => _isExportingStudyCsv = false);
    }
  }

  Future<void> _exportAllPatientsPdf() async {
    setState(() => _isExportingCohortPdf = true);
    ToastService.show(context, 'Generating combined PDF report for all participants...', type: ToastType.info);
    try {
      await FileDownloadService.downloadAndShareCaseloadPdf();
      if (mounted) {
        ToastService.show(context, 'Combined cohort PDF exported!', type: ToastType.success);
      }
    } catch (e) {
      if (mounted) {
        ToastService.show(context, ApiClient.formatError(e), type: ToastType.error);
      }
    } finally {
      if (mounted) setState(() => _isExportingCohortPdf = false);
    }
  }

  Future<void> _exportAthleteSensorCsv() async {
    final target = _currentAthlete;
    if (target == null) {
      ToastService.show(context, 'No enrolled athletes available to export.', type: ToastType.error);
      return;
    }
    setState(() => _isExportingSensorCsv = true);
    ToastService.show(context, 'Exporting raw BLE sensor CSV for ${target['name']}...', type: ToastType.info);
    try {
      await FileDownloadService.downloadAndShareSensorCsv(
        target['id']!,
        patientName: target['name'],
      );
      if (mounted) {
        ToastService.show(context, 'Sensor CSV exported for ${target['name']}!', type: ToastType.success);
      }
    } catch (e) {
      if (mounted) {
        ToastService.show(context, ApiClient.formatError(e), type: ToastType.error);
      }
    } finally {
      if (mounted) setState(() => _isExportingSensorCsv = false);
    }
  }

  Future<void> _exportAthletePdf() async {
    final target = _currentAthlete;
    if (target == null) {
      ToastService.show(context, 'No enrolled athletes available to export.', type: ToastType.error);
      return;
    }
    setState(() => _isExportingAthletePdf = true);
    ToastService.show(context, 'Generating clinical & sensor PDF for ${target['name']}...', type: ToastType.info);
    try {
      await FileDownloadService.downloadAndSharePdf(
        target['id']!,
        patientName: target['name'],
      );
      if (mounted) {
        ToastService.show(context, 'PDF dossier exported for ${target['name']}!', type: ToastType.success);
      }
    } catch (e) {
      if (mounted) {
        ToastService.show(context, ApiClient.formatError(e), type: ToastType.error);
      }
    } finally {
      if (mounted) setState(() => _isExportingAthletePdf = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: RefreshIndicator(
          color: const Color(0xFF0D9488),
          onRefresh: _loadPatients,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                  'Download complete sensor ratings, gait speeds, limb angles, pain severity, and adherence values in CSV & PDF formats for independent statistical calculation.',
                  style: TextStyle(color: Color(0xFF64748B), fontSize: 13, height: 1.35),
                ),

                const SizedBox(height: 22),

                // Card 1: Full Cohort Exports (CSV + All-Patients PDF)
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
                                  'All Participants Cohort Export',
                                  style: TextStyle(
                                    color: Color(0xFF072436),
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'CSV (SPSS / Excel / Python) & Combined PDF',
                                  style: TextStyle(color: Color(0xFF64748B), fontSize: 11.5),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Includes every enrolled athlete with demographics, mean & peak gait speed (m/s), stride length (m), limb posture angle (deg), steps, pain severity/regions, exercise adherence %, recovery % done vs remaining, and clinical scores.',
                        style: TextStyle(color: Color(0xFF475569), fontSize: 12.5, height: 1.4),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _buildDataChip('avg_gait_speed'),
                          _buildDataChip('max_gait_speed'),
                          _buildDataChip('avg_stride_length'),
                          _buildDataChip('avg_posture_angle'),
                          _buildDataChip('max_step_count'),
                          _buildDataChip('pain_severity'),
                          _buildDataChip('adherence_rate'),
                          _buildDataChip('recovery_progress_pct'),
                        ],
                      ),
                      const SizedBox(height: 18),

                      // Export Full Study CSV Button
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton.icon(
                          onPressed: _isExportingStudyCsv ? null : _exportFullStudyCsv,
                          icon: _isExportingStudyCsv
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                )
                              : const Icon(Icons.file_download_rounded, size: 20),
                          label: Text(
                            _isExportingStudyCsv ? 'Preparing CSV Dataset...' : 'Download Full Study Dataset (CSV)',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0D9488),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Export Combined All-Patients PDF Button
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton.icon(
                          onPressed: _isExportingCohortPdf ? null : _exportAllPatientsPdf,
                          icon: _isExportingCohortPdf
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                )
                              : const Icon(Icons.picture_as_pdf_rounded, size: 19),
                          label: Text(
                            _isExportingCohortPdf ? 'Generating Cohort PDF...' : 'Download All Participants Report (PDF)',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF072436),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 22),

                // Card 2: Individual Participant Raw Sensor CSV & Clinical PDF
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
                                  'Individual Participant Telemetry',
                                  style: TextStyle(
                                    color: Color(0xFF072436),
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Raw BLE Sensor Stream (CSV) & Patient Dossier (PDF)',
                                  style: TextStyle(color: Color(0xFF64748B), fontSize: 11.5),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Select any participant to download their raw timestamped BLE sensor packets (gs, sc, sl, pa, hr, emg) or complete PDF clinical dossier.',
                        style: TextStyle(color: Color(0xFF64748B), fontSize: 12.5, height: 1.35),
                      ),
                      const SizedBox(height: 14),

                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _selectedAthleteId,
                            hint: const Text('No enrolled athletes yet'),
                            isExpanded: true,
                            style: const TextStyle(color: Color(0xFF072436), fontSize: 13, fontWeight: FontWeight.w600),
                            icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF64748B)),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() => _selectedAthleteId = val);
                              }
                            },
                            items: _athletes.map((a) {
                              return DropdownMenuItem<String>(
                                value: a['id'],
                                child: Text(a['label'] ?? '', overflow: TextOverflow.ellipsis),
                              );
                            }).toList(),
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),

                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: OutlinedButton.icon(
                          onPressed: _isExportingSensorCsv ? null : _exportAthleteSensorCsv,
                          icon: _isExportingSensorCsv
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(color: Color(0xFF072436), strokeWidth: 2),
                                )
                              : const Icon(Icons.download_rounded, size: 20, color: Color(0xFF072436)),
                          label: Text(
                            _isExportingSensorCsv ? 'Streaming Sensor CSV...' : 'Download Raw Sensor Stream (CSV)',
                            style: const TextStyle(
                              color: Color(0xFF072436),
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: OutlinedButton.icon(
                          onPressed: _isExportingAthletePdf ? null : _exportAthletePdf,
                          icon: _isExportingAthletePdf
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(color: Color(0xFF0D9488), strokeWidth: 2),
                                )
                              : const Icon(Icons.picture_as_pdf_outlined, size: 20, color: Color(0xFF0D9488)),
                          label: Text(
                            _isExportingAthletePdf ? 'Downloading PDF...' : 'Download Participant Dossier (PDF)',
                            style: const TextStyle(
                              color: Color(0xFF0D9488),
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: const Color(0xFFE8F6F3),
                            side: const BorderSide(color: Color(0xFFC7EBDD)),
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
