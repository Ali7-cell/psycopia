import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/app_colors.dart';
import '../../core/file_download_service.dart';
import '../../core/toast_service.dart';
import '../../models/patient_model.dart';
import '../../widgets/status_badge.dart';

class TherapistDashboardScreen extends StatefulWidget {
  final int refreshTick;
  final VoidCallback? onRosterUpdated;

  const TherapistDashboardScreen({
    super.key,
    this.refreshTick = 0,
    this.onRosterUpdated,
  });

  @override
  State<TherapistDashboardScreen> createState() => _TherapistDashboardScreenState();
}

class _TherapistDashboardScreenState extends State<TherapistDashboardScreen> {
  List<PatientModel> _patients = [];
  String _filter = 'All';
  bool _isLoading = true;
  bool _isExportingAllPdf = false;
  String? _errorMessage;

  final _inviteEmailController = TextEditingController();
  bool _isSendingInvite = false;

  @override
  void initState() {
    super.initState();
    _loadPatients();
  }

  @override
  void didUpdateWidget(covariant TherapistDashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshTick >= 0 && widget.refreshTick != oldWidget.refreshTick) {
      _loadPatients(silent: true);
    }
  }

  @override
  void dispose() {
    _inviteEmailController.dispose();
    super.dispose();
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return 'P';
    return parts.take(2).map((e) => e[0].toUpperCase()).join();
  }

  Future<void> _loadPatients({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }
    try {
      final response = await ApiClient.get('/api/v1/therapist/patients');
      if (response.statusCode == 200) {
        final body = json.decode(response.body);
        final List<dynamic> data = body['data'] ?? [];
        if (mounted) {
          setState(() {
            _patients = data.map((p) => PatientModel.fromJson(p as Map<String, dynamic>)).toList();
            _errorMessage = null;
            _isLoading = false;
          });
        }
        return;
      }
      final err = ApiException.fromResponse(response);
      if (mounted) {
        setState(() {
          _patients = [];
          _errorMessage = err.message;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _patients = [];
          _errorMessage = ApiClient.formatError(e);
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _exportAllPatientsPdf() async {
    if (_patients.isEmpty) {
      ToastService.show(context, 'No patients available to export yet.', type: ToastType.info);
      return;
    }
    setState(() => _isExportingAllPdf = true);
    ToastService.show(context, 'Generating combined PDF for all patients...', type: ToastType.info);
    try {
      await FileDownloadService.downloadAndShareCaseloadPdf();
      if (mounted) {
        ToastService.show(context, 'Combined all-patients PDF exported!', type: ToastType.success);
      }
    } catch (e) {
      if (mounted) {
        ToastService.show(context, ApiClient.formatError(e), type: ToastType.error);
      }
    } finally {
      if (mounted) setState(() => _isExportingAllPdf = false);
    }
  }

  void _showInviteModal() {
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: const BoxDecoration(
                                color: Color(0xFF07374A),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.person_add_outlined,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Invite Athlete to Clinic',
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                    style: TextStyle(
                                      color: Color(0xFF072436),
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'Auto-link patient upon registration',
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                    style: TextStyle(
                                      color: Color(0xFF64748B),
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      InkWell(
                        onTap: () => Navigator.of(ctx).pop(),
                        borderRadius: BorderRadius.circular(20),
                        child: const Padding(
                          padding: EdgeInsets.all(6.0),
                          child: Icon(Icons.close_rounded, color: Color(0xFF94A3B8), size: 20),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Athlete Email Address',
                    style: TextStyle(color: Color(0xFF072436), fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _inviteEmailController,
                    keyboardType: TextInputType.emailAddress,
                    style: const TextStyle(fontSize: 14, color: Color(0xFF072436)),
                    decoration: InputDecoration(
                      hintText: 'athlete@example.com',
                      prefixIcon: const Icon(Icons.email_outlined, color: Color(0xFF94A3B8), size: 18),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFF1F5F9)),
                    ),
                    child: const Text(
                      'Note: Self-registered athletes also appear automatically in your clinic roster.',
                      style: TextStyle(color: Color(0xFF64748B), fontSize: 12.5, height: 1.4),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: OutlinedButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Color(0xFFE2E8F0)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                            ),
                            child: const Text(
                              'Close',
                              style: TextStyle(color: Color(0xFF475569), fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            onPressed: _isSendingInvite
                                ? null
                                : () async {
                                    final email = _inviteEmailController.text.trim();
                                    if (email.isEmpty) return;
                                    setModalState(() => _isSendingInvite = true);
                                    try {
                                      final response = await ApiClient.post(
                                        '/api/v1/therapist/invites',
                                        body: {'email': email},
                                      );
                                      if (ctx.mounted) {
                                        setModalState(() => _isSendingInvite = false);
                                        Navigator.of(ctx).pop();
                                      }
                                      if (mounted) {
                                        if (response.statusCode == 201) {
                                          _inviteEmailController.clear();
                                          ToastService.show(this.context, 'Invitation created!', type: ToastType.success);
                                        } else {
                                          final err = ApiException.fromResponse(response);
                                          ToastService.show(this.context, err.message, type: ToastType.error);
                                        }
                                      }
                                    } catch (e) {
                                      if (ctx.mounted) {
                                        setModalState(() => _isSendingInvite = false);
                                        Navigator.of(ctx).pop();
                                      }
                                      if (mounted) {
                                        ToastService.show(this.context, ApiClient.formatError(e), type: ToastType.error);
                                      }
                                    }
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF07374A),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                            ),
                            child: _isSendingInvite
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                  )
                                : const Text('Send Invite', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showPatientConditionModal(PatientModel patient) {
    bool isDownloadingSinglePdf = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header Row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: const BoxDecoration(
                                color: Color(0xFFC7EBDD),
                                shape: BoxShape.circle,
                              ),
                              child: Center(
                                child: Text(
                                  _initials(patient.name),
                                  style: const TextStyle(
                                    color: Color(0xFF0D9488),
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    patient.age != null && patient.age! > 0
                                        ? '${patient.name} (${patient.age} yrs)'
                                        : patient.name,
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                    style: const TextStyle(
                                      color: Color(0xFF072436),
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    patient.email,
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                    style: const TextStyle(
                                      color: Color(0xFF64748B),
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      InkWell(
                        onTap: () => Navigator.of(ctx).pop(),
                        borderRadius: BorderRadius.circular(20),
                        child: const Padding(
                          padding: EdgeInsets.all(6.0),
                          child: Icon(Icons.close_rounded, color: Color(0xFF94A3B8), size: 20),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // Protocol & Stage Box
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'CONDITION / PLAN',
                                style: TextStyle(
                                  color: Color(0xFF94A3B8),
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                patient.activePlanTitle ?? patient.injuryCondition,
                                style: const TextStyle(
                                  color: Color(0xFF072436),
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const Text(
                                'RECOVERY STAGE',
                                style: TextStyle(
                                  color: Color(0xFF94A3B8),
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Week ${patient.recoveryWeek}',
                                style: const TextStyle(
                                  color: Color(0xFF0D9488),
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Recovery Completed vs Remaining + Pain + Sensor Stats
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      children: [
                        _statRow(
                          'Recovery Completed / Remaining:',
                          '${patient.progressPercent}% Done • ${patient.remainingPercent}% Left',
                          const Color(0xFF10B981),
                        ),
                        const SizedBox(height: 10),
                        _statRow(
                          'Exercise Plan Adherence:',
                          '${patient.adherencePercent}% (${patient.completedExercises}/${patient.totalExercises})',
                          const Color(0xFF07374A),
                        ),
                        const SizedBox(height: 10),
                        _statRow(
                          'Pain Severity & Area:',
                          patient.painLocation != null && patient.painLocation!.isNotEmpty
                              ? '${patient.painScore}/10 (${patient.painLocation})'
                              : '${patient.painScore}/10',
                          const Color(0xFFD97706),
                        ),
                        if (patient.latestGaitSpeed != null || patient.latestPostureAngle != null) ...[
                          const SizedBox(height: 10),
                          _statRow(
                            'Latest BLE Sensor:',
                            '${(patient.latestGaitSpeed ?? 0).toStringAsFixed(2)} m/s • ${(patient.latestPostureAngle ?? 0).toStringAsFixed(1)}° • ${patient.latestSteps ?? 0} stp',
                            const Color(0xFF0D9488),
                          ),
                        ],
                      ],
                    ),
                  ),

                  if (patient.dietPlan != null && patient.dietPlan!.trim().isNotEmpty) ...[
                    const SizedBox(height: 12),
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
                            'Assigned Diet & Nutrition Plan',
                            style: TextStyle(color: Color(0xFF065F46), fontSize: 11.5, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            patient.dietPlan!,
                            style: const TextStyle(color: Color(0xFF064E3B), fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (patient.activeExercises.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    const Text(
                      'Athlete Exercise Checklist (Live Status)',
                      style: TextStyle(color: Color(0xFF072436), fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    ...patient.activeExercises.map((ex) {
                      final done = ex['completed'] == true;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            Icon(
                              done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                              color: done ? const Color(0xFF10B981) : const Color(0xFF94A3B8),
                              size: 17,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${ex['name'] ?? 'Exercise'} (${ex['sets'] ?? 3}×${ex['reps'] ?? 10})',
                                style: TextStyle(
                                  color: done ? const Color(0xFF065F46) : const Color(0xFF334155),
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              done ? 'Done' : 'Pending',
                              style: TextStyle(
                                color: done ? const Color(0xFF10B981) : const Color(0xFF94A3B8),
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],

                  const SizedBox(height: 18),

                  // Action 1: Prescribe Exercise / Diet / Care Plan
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _showPrescribePlanModal(patient);
                      },
                      icon: const Icon(Icons.edit_note_rounded, size: 20),
                      label: const Text(
                        'Prescribe Exercise / Diet Plan',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0D9488),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(23)),
                      ),
                    ),
                  ),

                  const SizedBox(height: 10),

                  // Action 2: Download Single Patient PDF + Close
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 46,
                          child: OutlinedButton.icon(
                            onPressed: isDownloadingSinglePdf
                                ? null
                                : () async {
                                    setModalState(() => isDownloadingSinglePdf = true);
                                    try {
                                      await FileDownloadService.downloadAndSharePdf(
                                        patient.id,
                                        patientName: patient.name,
                                      );
                                      if (mounted) {
                                        ToastService.show(
                                          this.context,
                                          'PDF report exported for ${patient.name}!',
                                          type: ToastType.success,
                                        );
                                      }
                                    } catch (e) {
                                      if (mounted) {
                                        ToastService.show(
                                          this.context,
                                          ApiClient.formatError(e),
                                          type: ToastType.error,
                                        );
                                      }
                                    } finally {
                                      if (ctx.mounted) {
                                        setModalState(() => isDownloadingSinglePdf = false);
                                      }
                                    }
                                  },
                            icon: isDownloadingSinglePdf
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF07374A)),
                                  )
                                : const Icon(Icons.picture_as_pdf_outlined, size: 18, color: Color(0xFF07374A)),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Patient PDF',
                                style: TextStyle(color: Color(0xFF07374A), fontWeight: FontWeight.bold),
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Color(0xFFCBD5E1)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(23)),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SizedBox(
                          height: 46,
                          child: ElevatedButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF07374A),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(23)),
                            ),
                            child: const Text(
                              'Close',
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _statRow(String label, String value, Color valColor) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          flex: 2,
          child: Text(
            label,
            style: const TextStyle(color: Color(0xFF64748B), fontSize: 12.5),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          flex: 3,
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(color: valColor, fontSize: 12.5, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }

  void _showPrescribePlanModal(PatientModel patient) {
    final titleCtrl = TextEditingController(
      text: patient.activePlanTitle ?? 'Week ${patient.recoveryWeek} Custom Rehab Plan',
    );
    final weekCtrl = TextEditingController(text: patient.recoveryWeek.toString());
    final dietCtrl = TextEditingController(text: patient.dietPlan ?? '');
    final notesCtrl = TextEditingController(text: patient.activePlanNotes ?? '');

    final exNameCtrl = TextEditingController();
    final exSetsCtrl = TextEditingController(text: '3');
    final exRepsCtrl = TextEditingController(text: '12');
    final exInstructionsCtrl = TextEditingController();

    String selectedArm = (patient.studyGroup == 'intervention' || patient.studyGroup == 'control')
        ? patient.studyGroup!
        : 'intervention';
    bool isSubmittingPlan = false;

    final List<Map<String, dynamic>> draftExercises = patient.activeExercises
        .map((e) => {
              'name': (e['name'] ?? 'Exercise').toString(),
              'sets': (e['sets'] ?? 3) is int ? e['sets'] : (int.tryParse('${e['sets']}') ?? 3),
              'reps': (e['reps'] ?? 10) is int ? e['reps'] : (int.tryParse('${e['reps']}') ?? 10),
              'duration_minutes': 10,
              'purpose': (e['purpose'] ?? 'Physiotherapist target').toString(),
              'instructions': (e['instructions'] ?? e['notes'] ?? 'Controlled pain-free execution').toString(),
              'completed': e['completed'] == true,
            })
        .toList();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Prescribe Plan: ${patient.name}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF072436),
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () => Navigator.of(ctx).pop(),
                        child: const Icon(Icons.close_rounded, color: Color(0xFF94A3B8)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Updates sync directly to the athlete\'s Rehab Plan & pop-up alert.',
                    style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
                  ),
                  const SizedBox(height: 14),

                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextFormField(
                          controller: titleCtrl,
                          style: const TextStyle(fontSize: 13),
                          decoration: _modalInputDeco('Plan Title'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 1,
                        child: TextFormField(
                          controller: weekCtrl,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                          decoration: _modalInputDeco('Week'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // RCT Study Arm selector
                  DropdownButtonFormField<String>(
                    initialValue: selectedArm,
                    decoration: _modalInputDeco('Study Arm Assignment'),
                    items: const [
                      DropdownMenuItem(value: 'intervention', child: Text('Intervention (Sensor-Adaptive)', style: TextStyle(fontSize: 13))),
                      DropdownMenuItem(value: 'control', child: Text('Control (Standard Protocol)', style: TextStyle(fontSize: 13))),
                    ],
                    onChanged: (v) {
                      if (v != null) setModalState(() => selectedArm = v);
                    },
                  ),
                  const SizedBox(height: 10),

                  TextFormField(
                    controller: dietCtrl,
                    maxLines: 2,
                    style: const TextStyle(fontSize: 13),
                    decoration: _modalInputDeco('Diet & Nutrition Plan (e.g. High protein, hydration, anti-inflammatory)'),
                  ),
                  const SizedBox(height: 10),

                  TextFormField(
                    controller: notesCtrl,
                    maxLines: 2,
                    style: const TextStyle(fontSize: 13),
                    decoration: _modalInputDeco('Clinical Precautions / Exercise Notes'),
                  ),

                  const SizedBox(height: 14),
                  const Divider(height: 1),
                  const SizedBox(height: 12),

                  const Text(
                    'Exercises in Plan',
                    style: TextStyle(color: Color(0xFF072436), fontSize: 13.5, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),

                  if (draftExercises.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text(
                        'No exercises in list yet — add specific exercises below.',
                        style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                      ),
                    )
                  else
                    ...draftExercises.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final item = entry.value;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${item['name']} (${item['sets']} × ${item['reps']})',
                                style: const TextStyle(color: Color(0xFF072436), fontSize: 12.5, fontWeight: FontWeight.w600),
                              ),
                            ),
                            InkWell(
                              onTap: () => setModalState(() => draftExercises.removeAt(idx)),
                              child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFEF4444), size: 18),
                            ),
                          ],
                        ),
                      );
                    }),

                  const SizedBox(height: 8),

                  // Add New Specific Exercise Box
                  Container(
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
                          'Add Specific Exercise',
                          style: TextStyle(color: Color(0xFF065F46), fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: exNameCtrl,
                          style: const TextStyle(fontSize: 13),
                          decoration: _modalInputDeco('Exercise Name (e.g. Straight Leg Raise)'),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: exSetsCtrl,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(fontSize: 13),
                                decoration: _modalInputDeco('Sets'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextFormField(
                                controller: exRepsCtrl,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(fontSize: 13),
                                decoration: _modalInputDeco('Reps'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: exInstructionsCtrl,
                          style: const TextStyle(fontSize: 13),
                          decoration: _modalInputDeco('Instructions / Target Angle'),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          height: 38,
                          child: OutlinedButton.icon(
                            onPressed: () {
                              final name = exNameCtrl.text.trim();
                              if (name.isEmpty) {
                                ToastService.show(context, 'Enter exercise name first.', type: ToastType.info);
                                return;
                              }
                              setModalState(() {
                                draftExercises.add({
                                  'name': name,
                                  'sets': (int.tryParse(exSetsCtrl.text.trim()) ?? 3).clamp(1, 20),
                                  'reps': (int.tryParse(exRepsCtrl.text.trim()) ?? 10).clamp(1, 100),
                                  'duration_minutes': 10,
                                  'purpose': exInstructionsCtrl.text.trim().isEmpty
                                      ? 'Physiotherapist prescribed'
                                      : exInstructionsCtrl.text.trim(),
                                  'instructions': exInstructionsCtrl.text.trim().isEmpty
                                      ? 'Perform smoothly through pain-free range.'
                                      : exInstructionsCtrl.text.trim(),
                                  'completed': false,
                                });
                                exNameCtrl.clear();
                                exInstructionsCtrl.clear();
                              });
                            },
                            icon: const Icon(Icons.add_circle_outline, size: 16, color: Color(0xFF0D9488)),
                            label: const Text(
                              'Add Exercise to Plan',
                              style: TextStyle(color: Color(0xFF0D9488), fontWeight: FontWeight.bold, fontSize: 12.5),
                            ),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: Colors.white,
                              side: const BorderSide(color: Color(0xFF0D9488)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 46,
                          child: OutlinedButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Color(0xFFCBD5E1)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(23)),
                            ),
                            child: const Text('Cancel', style: TextStyle(color: Color(0xFF475569), fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: SizedBox(
                          height: 46,
                          child: ElevatedButton(
                            onPressed: isSubmittingPlan
                                ? null
                                : () async {
                                    // Auto-include typed exercise if user didn't tap "+ Add Exercise"
                                    if (exNameCtrl.text.trim().isNotEmpty) {
                                      draftExercises.add({
                                        'name': exNameCtrl.text.trim(),
                                        'sets': (int.tryParse(exSetsCtrl.text.trim()) ?? 3).clamp(1, 20),
                                        'reps': (int.tryParse(exRepsCtrl.text.trim()) ?? 10).clamp(1, 100),
                                        'duration_minutes': 10,
                                        'purpose': exInstructionsCtrl.text.trim().isEmpty
                                            ? 'Physiotherapist prescribed'
                                            : exInstructionsCtrl.text.trim(),
                                        'instructions': exInstructionsCtrl.text.trim().isEmpty
                                            ? 'Perform smoothly through pain-free range.'
                                            : exInstructionsCtrl.text.trim(),
                                        'completed': false,
                                      });
                                    }

                                    setModalState(() => isSubmittingPlan = true);
                                    try {
                                      final payload = {
                                        'plan_title': titleCtrl.text.trim().isEmpty
                                            ? 'Physiotherapist Rehab Plan'
                                            : titleCtrl.text.trim(),
                                        'recovery_week': (int.tryParse(weekCtrl.text.trim()) ?? patient.recoveryWeek).clamp(1, 104),
                                        'study_group': selectedArm,
                                        'diet_plan': dietCtrl.text.trim(),
                                        'clinical_notes': notesCtrl.text.trim(),
                                        'replace_existing_exercises': true,
                                        'exercises': draftExercises,
                                      };
                                      final res = await ApiClient.post(
                                        '/api/v1/therapist/patients/${patient.id}/prescribe',
                                        body: payload,
                                      );
                                      if (res.statusCode != 200 && res.statusCode != 201) {
                                        throw ApiException.fromResponse(res);
                                      }
                                      if (ctx.mounted) {
                                        Navigator.of(ctx).pop();
                                      }
                                      await _loadPatients(silent: true);
                                      widget.onRosterUpdated?.call();
                                      if (mounted) {
                                        ToastService.show(
                                          this.context,
                                          'Plan & diet sent to ${patient.name}!',
                                          type: ToastType.success,
                                        );
                                      }
                                    } catch (e) {
                                      if (ctx.mounted) {
                                        setModalState(() => isSubmittingPlan = false);
                                      }
                                      if (mounted) {
                                        ToastService.show(
                                          this.context,
                                          ApiClient.formatError(e),
                                          type: ToastType.error,
                                        );
                                      }
                                    }
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0D9488),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(23)),
                            ),
                            child: isSubmittingPlan
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                  )
                                : const Text(
                                    'Save & Send to Athlete',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _modalInputDeco(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
      isDense: true,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filteredPatients = _patients.where((p) {
      if (_filter == 'Near Recovery') return p.status == StatusVariant.nearRecovery;
      if (_filter == 'Needs Attention') return p.status == StatusVariant.needsAttention;
      if (_filter == 'In Progress') {
        return p.status != StatusVariant.nearRecovery && p.status != StatusVariant.needsAttention;
      }
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: RefreshIndicator(
          color: const Color(0xFF07374A),
          onRefresh: () => _loadPatients(silent: true),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Header Row with Logo, Dashboard Title, and All-Patients PDF Quick Action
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
                    OutlinedButton.icon(
                      onPressed: _isExportingAllPdf ? null : _exportAllPatientsPdf,
                      icon: _isExportingAllPdf
                          ? const SizedBox(
                              width: 13,
                              height: 13,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0D9488)),
                            )
                          : const Icon(Icons.picture_as_pdf_rounded, size: 15, color: Color(0xFF0D9488)),
                      label: const Text(
                        'All PDF',
                        style: TextStyle(color: Color(0xFF0D9488), fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: const Color(0xFFE8F6F3),
                        side: const BorderSide(color: Color(0xFFC7EBDD)),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        minimumSize: const Size(0, 34),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // 3 Summary Cards Side-by-Side
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: const BoxDecoration(
                                color: Color(0xFFE2E8F0),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.groups_outlined, color: Color(0xFF072436), size: 20),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              '${_patients.length}',
                              style: const TextStyle(color: Color(0xFF072436), fontSize: 24, fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Total Enrolled',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Color(0xFF64748B), fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE8F6F3),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: const Color(0xFFC7EBDD)),
                        ),
                        child: Column(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                              child: const Icon(Icons.verified_outlined, color: Color(0xFF10B981), size: 20),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              '${_patients.where((p) => p.status == StatusVariant.nearRecovery).length}',
                              style: const TextStyle(color: Color(0xFF072436), fontSize: 24, fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Near Recovery',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Color(0xFF047857), fontSize: 11, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: const Color(0xFFFCA5A5)),
                        ),
                        child: Column(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                              child: const Icon(Icons.warning_amber_rounded, color: Color(0xFFEF4444), size: 20),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              '${_patients.where((p) => p.status == StatusVariant.needsAttention).length}',
                              style: const TextStyle(color: Color(0xFFEF4444), fontSize: 24, fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Needs\nAttention',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Color(0xFFEF4444), fontSize: 11, fontWeight: FontWeight.bold, height: 1.1),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 24),

                // Filter Bar
                Row(
                  children: [
                    const Icon(Icons.filter_alt_outlined, color: Color(0xFF64748B), size: 18),
                    const SizedBox(width: 6),
                    const Text(
                      'Filter:',
                      style: TextStyle(color: Color(0xFF64748B), fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _buildFilterChip('All (${_patients.length})', 'All'),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                              'Near Recovery (${_patients.where((p) => p.status == StatusVariant.nearRecovery).length})',
                              'Near Recovery',
                            ),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                              'In Progress (${_patients.where((p) => p.status == StatusVariant.onTrack).length})',
                              'In Progress',
                            ),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                              'Needs Attention (${_patients.where((p) => p.status == StatusVariant.needsAttention).length})',
                              'Needs Attention',
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 24),

                // Roster Title Row with Invite Athlete Action
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'Athlete Roster',
                          style: TextStyle(color: Color(0xFF072436), fontSize: 19, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: _showInviteModal,
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: const BoxDecoration(
                              color: Color(0xFFE6F4F8),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.person_add_alt_1_rounded, color: Color(0xFF2C849B), size: 16),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'Showing ${filteredPatients.length} patients',
                      style: const TextStyle(color: Color(0xFF64748B), fontSize: 12.5),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                if (_isLoading)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 40.0),
                      child: CircularProgressIndicator(),
                    ),
                  )
                else if (_errorMessage != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: const Color(0xFFFCA5A5)),
                    ),
                    child: Column(
                      children: [
                        Text(
                          _errorMessage!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Color(0xFFEF4444), fontSize: 13.5),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton(onPressed: _loadPatients, child: const Text('Retry')),
                      ],
                    ),
                  )
                else if (filteredPatients.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(32),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: const Center(
                      child: Text(
                        'No registered athletes match this filter yet.',
                        style: TextStyle(color: Color(0xFF64748B), fontSize: 14, fontWeight: FontWeight.w500),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: filteredPatients.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 14),
                    itemBuilder: (context, index) {
                      final patient = filteredPatients[index];

                      return GestureDetector(
                        onTap: () => _showPatientConditionModal(patient),
                        child: Container(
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
                                    width: 48,
                                    height: 48,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFDCFCE7),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Center(
                                      child: Text(
                                        _initials(patient.name),
                                        style: const TextStyle(
                                          color: Color(0xFF0D9488),
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          patient.age != null && patient.age! > 0
                                              ? '${patient.name} • ${patient.age}y'
                                              : patient.name,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Color(0xFF072436),
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          patient.email,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Color(0xFF0D9488),
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),

                              // Status & Pain Region Tags
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: patient.status == StatusVariant.nearRecovery
                                          ? const Color(0xFFDCFCE7)
                                          : patient.status == StatusVariant.needsAttention
                                              ? const Color(0xFFFEF2F2)
                                              : const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 6,
                                          height: 6,
                                          decoration: BoxDecoration(
                                            color: patient.status == StatusVariant.nearRecovery
                                                ? const Color(0xFF10B981)
                                                : patient.status == StatusVariant.needsAttention
                                                    ? const Color(0xFFEF4444)
                                                    : const Color(0xFF07374A),
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          patient.statusText,
                                          style: TextStyle(
                                            color: patient.status == StatusVariant.nearRecovery
                                                ? const Color(0xFF047857)
                                                : patient.status == StatusVariant.needsAttention
                                                    ? const Color(0xFFEF4444)
                                                    : const Color(0xFF07374A),
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (patient.painLocation != null && patient.painLocation!.isNotEmpty)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFEFCE8),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(color: const Color(0xFFFDE68A)),
                                      ),
                                      child: Text(
                                        patient.painLocation!.split(',').first.trim(),
                                        style: const TextStyle(
                                          color: Color(0xFF854D0E),
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                ],
                              ),

                              const SizedBox(height: 14),

                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${patient.injuryCondition} • Week ${patient.recoveryWeek}',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Color(0xFF475569),
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${patient.progressPercent}% Done • ${patient.remainingPercent}% Left',
                                    style: const TextStyle(
                                      color: Color(0xFF0D9488),
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),

                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: LinearProgressIndicator(
                                  value: patient.progressPercent / 100,
                                  minHeight: 8,
                                  backgroundColor: const Color(0xFFF1F5F9),
                                  color: const Color(0xFF0D9488),
                                ),
                              ),

                              const SizedBox(height: 16),
                              const Divider(height: 1, color: Color(0xFFF1F5F9)),
                              const SizedBox(height: 14),

                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(
                                    child: SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: Row(
                                        children: [
                                          RichText(
                                            text: TextSpan(
                                              children: [
                                                const TextSpan(
                                                  text: 'Pain: ',
                                                  style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
                                                ),
                                                TextSpan(
                                                  text: '${patient.painScore}/10',
                                                  style: const TextStyle(color: Color(0xFF072436), fontSize: 12.5, fontWeight: FontWeight.bold),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Container(
                                            width: 3,
                                            height: 3,
                                            decoration: const BoxDecoration(color: Color(0xFFCBD5E1), shape: BoxShape.circle),
                                          ),
                                          const SizedBox(width: 10),
                                          RichText(
                                            text: TextSpan(
                                              children: [
                                                const TextSpan(
                                                  text: 'Exercises: ',
                                                  style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
                                                ),
                                                TextSpan(
                                                  text: '${patient.adherencePercent}% (${patient.completedExercises}/${patient.totalExercises})',
                                                  style: const TextStyle(color: Color(0xFF0D9488), fontSize: 12.5, fontWeight: FontWeight.bold),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Prescribe / File',
                                        style: TextStyle(
                                          color: Color(0xFF0D9488),
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      SizedBox(width: 2),
                                      Icon(Icons.chevron_right_rounded, color: Color(0xFF0D9488), size: 16),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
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

  Widget _buildFilterChip(String label, String value) {
    final isSelected = _filter == value;
    return GestureDetector(
      onTap: () => setState(() => _filter = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF0D9488) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : const Color(0xFF475569),
            fontSize: 12.5,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
