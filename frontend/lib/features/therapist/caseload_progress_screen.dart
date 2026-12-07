import 'dart:convert';

import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../core/file_download_service.dart';
import '../../core/toast_service.dart';
import '../../models/patient_model.dart';
import '../../widgets/status_badge.dart';

class CaseloadProgressScreen extends StatefulWidget {
  final int refreshTick;

  const CaseloadProgressScreen({
    super.key,
    this.refreshTick = 0,
  });

  @override
  State<CaseloadProgressScreen> createState() => _CaseloadProgressScreenState();
}

class _CaseloadProgressScreenState extends State<CaseloadProgressScreen> {
  List<PatientModel> _patients = [];
  String? _selectedPatientId;
  bool _isLoading = true;
  bool _isDownloadingCombinedPdf = false;
  bool _isDownloadingSinglePdf = false;

  @override
  void initState() {
    super.initState();
    _loadCaseload();
  }

  @override
  void didUpdateWidget(covariant CaseloadProgressScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshTick >= 0 && widget.refreshTick != oldWidget.refreshTick) {
      _loadCaseload();
    }
  }

  Future<void> _loadCaseload() async {
    try {
      final response = await ApiClient.get('/api/v1/therapist/patients');
      if (response.statusCode == 200) {
        final body = json.decode(response.body);
        final List<dynamic> data = body['data'] ?? [];
        final loaded = data.map((p) => PatientModel.fromJson(p as Map<String, dynamic>)).toList();
        if (mounted) {
          setState(() {
            _patients = loaded;
            if (loaded.isNotEmpty &&
                (_selectedPatientId == null || !loaded.any((p) => p.id == _selectedPatientId))) {
              _selectedPatientId = loaded.first.id;
            }
            _isLoading = false;
          });
        }
        return;
      }
    } catch (_) {}
    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final patients = _patients;
    final activeCount = _patients.length.toString();
    final nearRecoveryCount = _patients.where((p) => p.status == StatusVariant.nearRecovery).length.toString();
    final complianceAvg = _patients.isEmpty
        ? '0%'
        : '${(_patients.fold<int>(0, (sum, p) => sum + p.adherencePercent) / _patients.length).round()}%';
    final needsAttentionCount = _patients.where((p) => p.status == StatusVariant.needsAttention).length.toString();

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: RefreshIndicator(
          color: const Color(0xFF072436),
          onRefresh: _loadCaseload,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Analytics',
                  style: TextStyle(
                    color: Color(0xFF072436),
                    fontSize: 24,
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
                    _buildMetricTile(
                      icon: Icons.groups_outlined,
                      value: activeCount,
                      label: 'Active Athletes',
                      bgColor: const Color(0xFFE8F6F3),
                      borderColor: const Color(0xFFC7EBDD),
                      iconColor: const Color(0xFF0D9488),
                      valueColor: const Color(0xFF072436),
                    ),
                    _buildMetricTile(
                      icon: Icons.verified_outlined,
                      value: nearRecoveryCount,
                      label: 'Near Recovery',
                      bgColor: const Color(0xFFE8F6F3),
                      borderColor: const Color(0xFFC7EBDD),
                      iconColor: const Color(0xFF0D9488),
                      valueColor: const Color(0xFF072436),
                    ),
                    _buildMetricTile(
                      icon: Icons.workspace_premium_outlined,
                      value: complianceAvg,
                      label: 'Protocol Compliance',
                      bgColor: const Color(0xFFE8F6F3),
                      borderColor: const Color(0xFFC7EBDD),
                      iconColor: const Color(0xFF0D9488),
                      valueColor: const Color(0xFF072436),
                    ),
                    _buildMetricTile(
                      icon: Icons.warning_amber_rounded,
                      value: needsAttentionCount,
                      label: 'Needs Attention',
                      bgColor: const Color(0xFFFEF2F2),
                      borderColor: const Color(0xFFFCA5A5),
                      iconColor: const Color(0xFFEF4444),
                      valueColor: const Color(0xFFEF4444),
                    ),
                  ],
                ),

                const SizedBox(height: 28),

                // Athlete Recovery & Adherence Comparison Card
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
                      const Text(
                        'Patient Recovery & Exercise Adherence',
                        style: TextStyle(
                          color: Color(0xFF072436),
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 20),
                      if (_isLoading)
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24.0),
                            child: CircularProgressIndicator(),
                          ),
                        )
                      else if (patients.isEmpty)
                        const Text(
                          'No patient records available yet.',
                          style: TextStyle(color: Color(0xFF64748B), fontSize: 13.5),
                        )
                      else
                        Column(
                          children: patients
                              .map((p) => Padding(
                                    padding: const EdgeInsets.only(bottom: 16.0),
                                    child: _buildAdherenceRow(
                                      p.name,
                                      p.progressPercent,
                                      p.remainingPercent,
                                      p.adherencePercent,
                                    ),
                                  ))
                              .toList(),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Clinical PDF Reports Card (Combined All-Patients + Single-Patient)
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
                      const Text(
                        'Clinical PDF Dossiers',
                        style: TextStyle(
                          color: Color(0xFF072436),
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Download all patients together in one combined clinical report, or select an individual athlete below.',
                        style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
                      ),
                      const SizedBox(height: 14),

                      // Combined All-Patients PDF Button
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: ElevatedButton.icon(
                          onPressed: _isDownloadingCombinedPdf
                              ? null
                              : () async {
                                  if (_patients.isEmpty) {
                                    ToastService.show(context, 'No patient records to export', type: ToastType.info);
                                    return;
                                  }
                                  setState(() => _isDownloadingCombinedPdf = true);
                                  ToastService.show(
                                    context,
                                    'Generating combined PDF for all ${_patients.length} patients...',
                                    type: ToastType.info,
                                  );
                                  try {
                                    await FileDownloadService.downloadAndShareCaseloadPdf();
                                    if (context.mounted) {
                                      ToastService.show(
                                        context,
                                        'All-patients combined PDF exported!',
                                        type: ToastType.success,
                                      );
                                    }
                                  } catch (e) {
                                    if (context.mounted) {
                                      ToastService.show(
                                        context,
                                        ApiClient.formatError(e),
                                        type: ToastType.error,
                                      );
                                    }
                                  } finally {
                                    if (mounted) setState(() => _isDownloadingCombinedPdf = false);
                                  }
                                },
                          icon: _isDownloadingCombinedPdf
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.picture_as_pdf_rounded, size: 18),
                          label: Text(
                            _isDownloadingCombinedPdf
                                ? 'Exporting Combined PDF...'
                                : 'Download All Patients Combined (PDF)',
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

                      if (_patients.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        const Divider(height: 1, color: Color(0xFFE2E8F0)),
                        const SizedBox(height: 14),
                        const Text(
                          'Individual Patient PDF Report',
                          style: TextStyle(color: Color(0xFF072436), fontSize: 13.5, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: _selectedPatientId,
                              isExpanded: true,
                              style: const TextStyle(color: Color(0xFF072436), fontSize: 13, fontWeight: FontWeight.w600),
                              onChanged: (val) => setState(() => _selectedPatientId = val),
                              items: _patients.map((p) {
                                return DropdownMenuItem<String>(
                                  value: p.id,
                                  child: Text(
                                    '${p.name} (Week ${p.recoveryWeek} • ${p.progressPercent}% Recovered)',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          height: 46,
                          child: OutlinedButton.icon(
                            onPressed: _isDownloadingSinglePdf || _selectedPatientId == null
                                ? null
                                : () async {
                                    final target = _patients.firstWhere(
                                      (p) => p.id == _selectedPatientId,
                                      orElse: () => _patients.first,
                                    );
                                    setState(() => _isDownloadingSinglePdf = true);
                                    ToastService.show(
                                      context,
                                      'Generating PDF for ${target.name}...',
                                      type: ToastType.info,
                                    );
                                    try {
                                      await FileDownloadService.downloadAndSharePdf(
                                        target.id,
                                        patientName: target.name,
                                      );
                                      if (context.mounted) {
                                        ToastService.show(
                                          context,
                                          'PDF exported for ${target.name}!',
                                          type: ToastType.success,
                                        );
                                      }
                                    } catch (e) {
                                      if (context.mounted) {
                                        ToastService.show(
                                          context,
                                          ApiClient.formatError(e),
                                          type: ToastType.error,
                                        );
                                      }
                                    } finally {
                                      if (mounted) setState(() => _isDownloadingSinglePdf = false);
                                    }
                                  },
                            icon: _isDownloadingSinglePdf
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0D9488)),
                                  )
                                : const Icon(Icons.person_pin_outlined, color: Color(0xFF0D9488), size: 19),
                            label: Text(
                              _isDownloadingSinglePdf ? 'Downloading...' : 'Download Selected Patient (PDF)',
                              style: const TextStyle(color: Color(0xFF0D9488), fontWeight: FontWeight.bold, fontSize: 13.5),
                            ),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: const Color(0xFFE8F6F3),
                              side: const BorderSide(color: Color(0xFFC7EBDD)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                            ),
                          ),
                        ),
                      ],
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

  Widget _buildMetricTile({
    required IconData icon,
    required String value,
    required String label,
    required Color bgColor,
    required Color borderColor,
    required Color iconColor,
    required Color valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: borderColor),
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
            child: Icon(icon, color: iconColor, size: 20),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: TextStyle(
                  color: valueColor,
                  fontSize: 26,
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

  Widget _buildAdherenceRow(
    String name,
    int progressPct,
    int remainingPct,
    int adherencePct,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF072436),
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$progressPct% Recovered • $remainingPct% Left (Adh $adherencePct%)',
              style: const TextStyle(
                color: Color(0xFF0D9488),
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: LinearProgressIndicator(
            value: (progressPct / 100).clamp(0.0, 1.0),
            minHeight: 10,
            backgroundColor: const Color(0xFFF1F5F9),
            color: const Color(0xFF0D9488),
          ),
        ),
      ],
    );
  }
}
