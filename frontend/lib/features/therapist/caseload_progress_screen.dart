import 'dart:convert';

import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../core/file_download_service.dart';
import '../../core/toast_service.dart';
import '../../models/patient_model.dart';
import '../../widgets/status_badge.dart';

class CaseloadProgressScreen extends StatefulWidget {
  const CaseloadProgressScreen({super.key});

  @override
  State<CaseloadProgressScreen> createState() => _CaseloadProgressScreenState();
}

class _CaseloadProgressScreenState extends State<CaseloadProgressScreen> {
  List<PatientModel> _patients = [];
  bool _isLoading = true;
  bool _isDownloadingPdf = false;

  @override
  void initState() {
    super.initState();
    _loadCaseload();
  }

  Future<void> _loadCaseload() async {
    try {
      final response = await ApiClient.get('/api/v1/therapist/patients');
      if (response.statusCode == 200) {
        final body = json.decode(response.body);
        final List<dynamic> data = body['data'] ?? [];
        if (mounted) {
          setState(() {
            _patients = data.map((p) => PatientModel.fromJson(p)).toList();
            _isLoading = false;
          });
        }
        return;
      }
    } catch (_) {}
    if (mounted) {
      setState(() {
        _patients = [];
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
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Title
              const Text(
                'Analytics',
                style: TextStyle(
                  color: Color(0xFF072436),
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 16),

              // 4 Summary Cards (2x2 Grid)
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                childAspectRatio: 1.15,
                children: [
                  // 1. Active Athletes
                  _buildMetricTile(
                    icon: Icons.groups_outlined,
                    value: activeCount,
                    label: 'Active Athletes',
                    bgColor: const Color(0xFFE8F6F3),
                    borderColor: const Color(0xFFC7EBDD),
                    iconColor: const Color(0xFF0D9488),
                    valueColor: const Color(0xFF072436),
                  ),

                  // 2. Near Recovery
                  _buildMetricTile(
                    icon: Icons.verified_outlined,
                    value: nearRecoveryCount,
                    label: 'Near Recovery',
                    bgColor: const Color(0xFFE8F6F3),
                    borderColor: const Color(0xFFC7EBDD),
                    iconColor: const Color(0xFF0D9488),
                    valueColor: const Color(0xFF072436),
                  ),

                  // 3. Protocol Compliance
                  _buildMetricTile(
                    icon: Icons.workspace_premium_outlined,
                    value: complianceAvg,
                    label: 'Protocol Compliance',
                    bgColor: const Color(0xFFE8F6F3),
                    borderColor: const Color(0xFFC7EBDD),
                    iconColor: const Color(0xFF0D9488),
                    valueColor: const Color(0xFF072436),
                  ),

                  // 4. Needs Attention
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

              // Athlete Adherence Comparison Section Card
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
                      'Athlete Adherence Comparison',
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
                    else
                      Column(
                        children: patients
                            .where((p) => p.status != StatusVariant.needsAttention)
                            .map((p) => Padding(
                                  padding: const EdgeInsets.only(bottom: 16.0),
                                  child: _buildAdherenceRow(p.name, '${p.adherencePercent}%'),
                                ))
                            .toList(),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Clinical PDF Reports Card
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
                      'Clinical PDF Summary',
                      style: TextStyle(
                        color: Color(0xFF072436),
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Generate comprehensive patient recovery dossiers with sensor analytics, assessments, and pain trends.',
                      style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton.icon(
                        onPressed: _isDownloadingPdf
                            ? null
                            : () async {
                                if (_patients.isEmpty) {
                                  ToastService.show(context, 'No patient records to export', type: ToastType.info);
                                  return;
                                }
                                setState(() => _isDownloadingPdf = true);
                                ToastService.show(
                                  context,
                                  'Generating clinical PDF report from backend...',
                                  type: ToastType.info,
                                );
                                try {
                                  final athleteId = _patients.first.id;
                                  await FileDownloadService.downloadAndSharePdf(athleteId);
                                  if (context.mounted) {
                                    ToastService.show(
                                      context,
                                      'Caseload PDF report exported successfully!',
                                      type: ToastType.success,
                                    );
                                  }
                                } catch (e) {
                                  if (context.mounted) {
                                    ToastService.show(context, 'Export error: $e', type: ToastType.error);
                                  }
                                } finally {
                                  if (mounted) setState(() => _isDownloadingPdf = false);
                                }
                              },
                        icon: _isDownloadingPdf
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.picture_as_pdf_rounded, size: 18),
                        label: Text(_isDownloadingPdf ? 'Exporting...' : 'Export Caseload PDF Report',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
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
              const SizedBox(height: 24),
            ],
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

  Widget _buildAdherenceRow(String name, String percentageStr) {
    final val = double.tryParse(percentageStr.replaceAll('%', '')) ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              name,
              style: const TextStyle(
                color: Color(0xFF072436),
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              percentageStr,
              style: const TextStyle(
                color: Color(0xFF0D9488),
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: LinearProgressIndicator(
            value: val / 100,
            minHeight: 10,
            backgroundColor: const Color(0xFFF1F5F9),
            color: const Color(0xFF0D9488),
          ),
        ),
      ],
    );
  }
}
