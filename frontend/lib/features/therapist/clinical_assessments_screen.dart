import 'dart:convert';

import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../core/toast_service.dart';
import '../../models/assessment_model.dart';

class ClinicalAssessmentsScreen extends StatefulWidget {
  final int refreshTick;

  const ClinicalAssessmentsScreen({super.key, this.refreshTick = 0});

  @override
  State<ClinicalAssessmentsScreen> createState() => _ClinicalAssessmentsScreenState();
}

class _ClinicalAssessmentsScreenState extends State<ClinicalAssessmentsScreen> {
  late List<AssessmentInstrumentModel> _instruments;

  final _scoreController = TextEditingController(text: '85');
  final _notesController = TextEditingController();
  String? _selectedPatient;

  List<String> _patients = [];
  List<Map<String, dynamic>> _patientList = [];

  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _instruments = AssessmentInstrumentModel.getDefaultList();
    _loadData();
  }

  @override
  void didUpdateWidget(covariant ClinicalAssessmentsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshTick >= 0 && widget.refreshTick != oldWidget.refreshTick) {
      _loadData();
    }
  }

  @override
  void dispose() {
    _scoreController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      final instRes = await ApiClient.get('/api/v1/assessments/instrument-types');
      if (instRes.statusCode == 200) {
        final List<dynamic> list = json.decode(instRes.body);
        if (list.isNotEmpty && mounted) {
          setState(() {
            _instruments = list.map((e) => AssessmentInstrumentModel.fromJson(e)).toList();
          });
        }
      }
    } catch (_) {}

    try {
      final patRes = await ApiClient.get('/api/v1/therapist/patients');
      if (patRes.statusCode == 200) {
        final body = json.decode(patRes.body);
        final List<dynamic> list = body['data'] ?? [];
        if (list.isNotEmpty && mounted) {
          final pStrings = <String>[];
          final pList = <Map<String, dynamic>>[];
          for (final p in list) {
            final name = p['name'] ?? p['full_name'] ?? 'Athlete';
            final proto = p['protocol'] ?? p['sport'] ?? 'Rehabilitation';
            pStrings.add('$name ($proto)');
            pList.add({
              'id': p['id']?.toString() ?? p['_id']?.toString() ?? '',
              'label': '$name ($proto)',
            });
          }
          setState(() {
            _patientList = pList;
            _patients = pStrings;
            if (pStrings.isNotEmpty) {
              _selectedPatient = pStrings.first;
            }
          });
        }
      }
    } catch (_) {}
  }

  // LEFS 20 items template
  static const List<String> _lefsQuestions = [
    'Any of your usual work, housework, or school activities',
    'Your usual hobbies, recreational or sporting activities',
    'Getting into or out of the bath',
    'Walking between rooms',
    'Putting on your shoes or socks',
    'Squatting',
    'Lifting an object, like a bag of groceries from the floor',
    'Performing light activities around your home',
    'Performing heavy activities around your home',
    'Getting into or out of a car',
    'Walking 2 blocks',
    'Walking a mile',
    'Going up or down 10 stairs (about 1 flight of stairs)',
    'Standing for 1 hour',
    'Sitting for 1 hour',
    'Running on even ground',
    'Running on uneven ground',
    'Making sharp turns while running fast',
    'Hopping',
    'Rolling over in bed',
  ];

  void _showRecordAssessmentModal(AssessmentInstrumentModel instrument) {
    // Initial defaults per instrument
    if (instrument.type == 'mmt' || instrument.id.contains('mmt')) {
      _scoreController.text = '4';
    } else if (instrument.type == 'lefs' || instrument.id.contains('lefs')) {
      _scoreController.text = '68';
    } else if (instrument.type == 'y_balance' || instrument.id.contains('y-balance')) {
      _scoreController.text = '92';
    } else {
      _scoreController.text = '85';
    }
    _notesController.clear();

    // LEFS item ratings (0-4) default
    List<int> lefsScores = List.filled(20, 3);
    if (instrument.type == 'lefs' || instrument.id.contains('lefs')) {
      int sum = lefsScores.reduce((a, b) => a + b);
      _scoreController.text = sum.toString();
    }

    // Y-Balance reach distances (cm)
    double anterior = 62.0;
    double posteromedial = 88.0;
    double posterolateral = 84.0;
    double limbLength = 85.0;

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
                  // Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              instrument.title,
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                              style: const TextStyle(
                                color: Color(0xFF072436),
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'Record Clinical Scores & Notes',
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
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => Navigator.of(ctx).pop(),
                        borderRadius: BorderRadius.circular(20),
                        child: const Padding(
                          padding: EdgeInsets.all(6.0),
                          child: Icon(
                            Icons.close_rounded,
                            color: Color(0xFF94A3B8),
                            size: 20,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // Select Patient Dropdown
                  const Text(
                    'Select Patient for Assessment',
                    style: TextStyle(
                      color: Color(0xFF072436),
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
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
                        isExpanded: true,
                        style: const TextStyle(color: Color(0xFF072436), fontSize: 13, fontWeight: FontWeight.w600),
                        icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF64748B)),
                        onChanged: (val) {
                          if (val != null) {
                            setModalState(() => _selectedPatient = val);
                          }
                        },
                        items: _patients.map((p) {
                          return DropdownMenuItem<String>(
                            value: p,
                            child: Text(
                              p,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // ── MMT Grade Selector ─────────────────────
                  if (instrument.type == 'mmt' || instrument.id.contains('mmt')) ...[
                    const Text(
                      'Manual Muscle Testing Grade (0–5)',
                      style: TextStyle(
                        color: Color(0xFF072436),
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [0, 1, 2, 3, 4, 5].map((grade) {
                        final isSelected = _scoreController.text == grade.toString();
                        return ChoiceChip(
                          label: Text(
                            'Grade $grade',
                            style: TextStyle(
                              color: isSelected ? Colors.white : const Color(0xFF072436),
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                          selected: isSelected,
                          selectedColor: const Color(0xFF0D9488),
                          backgroundColor: const Color(0xFFF1F5F9),
                          onSelected: (selected) {
                            if (selected) {
                              setModalState(() => _scoreController.text = grade.toString());
                            }
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // ── Y-Balance Reach Calculator ─────────────
                  if (instrument.type == 'y_balance' || instrument.id.contains('y-balance')) ...[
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
                            'Y-Balance Reach Distances (cm)',
                            style: TextStyle(color: Color(0xFF065F46), fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  initialValue: anterior.toStringAsFixed(0),
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(labelText: 'Anterior (cm)', isDense: true),
                                  onChanged: (v) {
                                    anterior = double.tryParse(v) ?? anterior;
                                    double comp = ((anterior + posteromedial + posterolateral) / (3 * limbLength)) * 100;
                                    setModalState(() => _scoreController.text = comp.clamp(0, 100).toStringAsFixed(1));
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextFormField(
                                  initialValue: posteromedial.toStringAsFixed(0),
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(labelText: 'PM (cm)', isDense: true),
                                  onChanged: (v) {
                                    posteromedial = double.tryParse(v) ?? posteromedial;
                                    double comp = ((anterior + posteromedial + posterolateral) / (3 * limbLength)) * 100;
                                    setModalState(() => _scoreController.text = comp.clamp(0, 100).toStringAsFixed(1));
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextFormField(
                                  initialValue: posterolateral.toStringAsFixed(0),
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(labelText: 'PL (cm)', isDense: true),
                                  onChanged: (v) {
                                    posterolateral = double.tryParse(v) ?? posterolateral;
                                    double comp = ((anterior + posteromedial + posterolateral) / (3 * limbLength)) * 100;
                                    setModalState(() => _scoreController.text = comp.clamp(0, 100).toStringAsFixed(1));
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // ── LEFS 20-Item Calculator ────────────────
                  if (instrument.type == 'lefs' || instrument.id.contains('lefs')) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                '20-Item LEFS Questionnaire',
                                style: TextStyle(color: Color(0xFF072436), fontWeight: FontWeight.bold, fontSize: 12),
                              ),
                              Text(
                                'Total: ${_scoreController.text}/80',
                                style: const TextStyle(color: Color(0xFF0D9488), fontWeight: FontWeight.bold, fontSize: 12),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Scale: 0 = Extreme difficulty, 4 = No difficulty',
                            style: TextStyle(color: Color(0xFF64748B), fontSize: 11),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            height: 160,
                            child: ListView.separated(
                              shrinkWrap: true,
                              itemCount: _lefsQuestions.length,
                              separatorBuilder: (_, __) => const Divider(height: 12),
                              itemBuilder: (context, idx) {
                                return Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${idx + 1}. ${_lefsQuestions[idx]}',
                                        style: const TextStyle(fontSize: 11, color: Color(0xFF334155)),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    DropdownButton<int>(
                                      value: lefsScores[idx],
                                      isDense: true,
                                      underline: const SizedBox.shrink(),
                                      items: [0, 1, 2, 3, 4].map((s) {
                                        return DropdownMenuItem(value: s, child: Text('$s pts', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)));
                                      }).toList(),
                                      onChanged: (val) {
                                        if (val != null) {
                                          lefsScores[idx] = val;
                                          int newSum = lefsScores.reduce((a, b) => a + b);
                                          setModalState(() => _scoreController.text = newSum.toString());
                                        }
                                      },
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Score Row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Total Assessment Score / Grade',
                        style: TextStyle(
                          color: Color(0xFF072436),
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Scale: ${instrument.scoreRange}',
                        style: const TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _scoreController,
                    style: const TextStyle(fontSize: 14, color: Color(0xFF072436), fontWeight: FontWeight.bold),
                    decoration: InputDecoration(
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
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: Color(0xFF0D9488)),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Clinical Observations
                  const Text(
                    'Clinical Observations',
                    style: TextStyle(
                      color: Color(0xFF072436),
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _notesController,
                    maxLines: 3,
                    style: const TextStyle(fontSize: 13, color: Color(0xFF072436)),
                    decoration: InputDecoration(
                      hintText: 'Notes on limb symmetry, pain reproduction, or functional compensations...',
                      hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.all(14),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: Color(0xFF0D9488)),
                      ),
                    ),
                  ),

                const SizedBox(height: 24),

                // Action Buttons Row
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFFE2E8F0)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                          child: const Text(
                            'Cancel',
                            style: TextStyle(
                              color: Color(0xFF475569),
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: ElevatedButton(
                          onPressed: _isSubmitting
                              ? null
                              : () async {
                                  setModalState(() => _isSubmitting = true);
                                  try {
                                    String athleteId = '';
                                    for (final p in _patientList) {
                                      if (p['label'] == _selectedPatient) {
                                        athleteId = p['id'] ?? '';
                                        break;
                                      }
                                    }
                                    if (athleteId.isEmpty && _patientList.isNotEmpty) {
                                      athleteId = _patientList.first['id'] ?? '';
                                    }
                                    if (athleteId.isEmpty) {
                                      setModalState(() => _isSubmitting = false);
                                      ToastService.show(
                                        context,
                                        'No assigned athlete selected.',
                                        type: ToastType.error,
                                      );
                                      return;
                                    }

                                    final body = {
                                      'athlete_id': athleteId,
                                      'assessment_type': instrument.type.toLowerCase().replaceAll('-', '_'),
                                      'score': double.tryParse(_scoreController.text.trim()) ?? 0.0,
                                      'notes': _notesController.text.trim().isNotEmpty ? _notesController.text.trim() : null,
                                    };

                                    final res = await ApiClient.post('/api/v1/assessments/', body: body);
                                    if (res.statusCode != 200 && res.statusCode != 201) {
                                      throw ApiException.fromResponse(res);
                                    }
                                    if (ctx.mounted) {
                                      setModalState(() => _isSubmitting = false);
                                      Navigator.of(ctx).pop();
                                    }
                                    if (mounted) {
                                      ToastService.show(
                                        this.context,
                                        'Assessment score recorded!',
                                        type: ToastType.success,
                                      );
                                    }
                                  } catch (e) {
                                    if (ctx.mounted) {
                                      setModalState(() => _isSubmitting = false);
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
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                          child: _isSubmitting
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                )
                              : const Text(
                                  'Submit Assessment',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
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
              // Top Action Row with Assessments Title and Add Assessment Button
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Assessments',
                    style: TextStyle(
                      color: Color(0xFF072436),
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: () {
                      if (_instruments.isNotEmpty) {
                        _showRecordAssessmentModal(_instruments.first);
                      }
                    },
                    icon: const Icon(Icons.add_rounded, color: Colors.white, size: 16),
                    label: const Text(
                      'Add Assessment',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0D9488),
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      minimumSize: const Size(0, 34),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(17),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 28),

              // Section Title Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Assessment Instruments',
                    style: TextStyle(
                      color: Color(0xFF072436),
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    '${_instruments.length} Protocols',
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // Instrument Cards List
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _instruments.length,
                separatorBuilder: (_, __) => const SizedBox(height: 14),
                itemBuilder: (context, index) {
                  final instrument = _instruments[index];

                  return GestureDetector(
                    onTap: () => _showRecordAssessmentModal(instrument),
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
                          // Card Top Row
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFF1F5F9),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.assignment_outlined,
                                  color: Color(0xFF072436),
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      instrument.title,
                                      style: const TextStyle(
                                        color: Color(0xFF072436),
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    // Status Badge Tag
                                    _buildStatusBadge(instrument.statusText),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right_rounded,
                                color: Color(0xFF94A3B8),
                                size: 20,
                              ),
                            ],
                          ),

                          const SizedBox(height: 14),

                          // Description
                          Text(
                            instrument.description,
                            style: const TextStyle(
                              color: Color(0xFF475569),
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),

                          const SizedBox(height: 14),
                          const Divider(height: 1, color: Color(0xFFF1F5F9)),
                          const SizedBox(height: 12),

                          // Footer Info Row
                          Row(
                            children: [
                              const Icon(Icons.access_time_rounded, color: Color(0xFF94A3B8), size: 15),
                              const SizedBox(width: 6),
                              Text(
                                instrument.durationText,
                                style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
                              ),
                              const SizedBox(width: 12),
                              Container(width: 3, height: 3, decoration: const BoxDecoration(color: Color(0xFF94A3B8), shape: BoxShape.circle)),
                              const SizedBox(width: 12),
                              Text(
                                'Range: ${instrument.scoreRange}',
                                style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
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
    );
  }

  Widget _buildStatusBadge(String statusText) {
    Color bg;
    Color dot;
    Color text;

    if (statusText.contains('Pending')) {
      bg = const Color(0xFFFEF2F2);
      dot = const Color(0xFFEF4444);
      text = const Color(0xFFDC2626);
    } else if (statusText.contains('Completed')) {
      bg = const Color(0xFFDCFCE7);
      dot = const Color(0xFF10B981);
      text = const Color(0xFF047857);
    } else {
      bg = const Color(0xFFF1F5F9);
      dot = const Color(0xFF475569);
      text = const Color(0xFF334155);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 6, height: 6, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(
            statusText,
            style: TextStyle(color: text, fontSize: 11.5, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}
