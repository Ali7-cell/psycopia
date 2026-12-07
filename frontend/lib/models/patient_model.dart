import '../widgets/status_badge.dart';

enum PatientStatus { all, nearRecovery, inProgress, needsAttention }

class PatientModel {
  final String id;
  final String name;
  final String email;
  final String? phone;
  final int? age;
  final StatusVariant status;
  final String protocol;
  final int week;
  final int progressPercent;
  final int remainingPercent;
  final int painRating;
  final String? painLocation;
  final int adherencePercent;
  final int completedExercises;
  final int totalExercises;
  final String? dietPlan;
  final String? studyGroup;
  final double? latestGaitSpeed;
  final double? latestStrideLength;
  final double? latestPostureAngle;
  final int? latestSteps;
  final String? activePlanTitle;
  final String? activePlanNotes;
  final List<Map<String, dynamic>> activeExercises;

  PatientModel({
    required this.id,
    required this.name,
    required this.email,
    this.phone,
    this.age,
    required this.status,
    required this.protocol,
    required this.week,
    required this.progressPercent,
    required this.remainingPercent,
    required this.painRating,
    this.painLocation,
    required this.adherencePercent,
    this.completedExercises = 0,
    this.totalExercises = 0,
    this.dietPlan,
    this.studyGroup,
    this.latestGaitSpeed,
    this.latestStrideLength,
    this.latestPostureAngle,
    this.latestSteps,
    this.activePlanTitle,
    this.activePlanNotes,
    this.activeExercises = const [],
  });

  String get injuryCondition => protocol;
  int get recoveryWeek => week;
  int get trajectoryPercent => progressPercent;
  int get painScore => painRating;

  String get statusText {
    switch (status) {
      case StatusVariant.nearRecovery:
      case StatusVariant.success:
        return 'Near Recovery';
      case StatusVariant.needsAttention:
      case StatusVariant.warning:
        return 'Needs Attention';
      default:
        return 'In Progress';
    }
  }

  factory PatientModel.fromJson(Map<String, dynamic> json) {
    StatusVariant resolveStatus() {
      if (json['needs_attention'] == true) return StatusVariant.needsAttention;
      final st = json['status']?.toString().toLowerCase();
      if (st == 'nearrecovery' || st == 'near_recovery') return StatusVariant.nearRecovery;
      if (st == 'needsattention' || st == 'needs_attention') return StatusVariant.needsAttention;
      return StatusVariant.onTrack;
    }

    int parseIntField(dynamic val, [int fallback = 0]) {
      if (val is int) return val;
      if (val is num) return val.round();
      return int.tryParse(val?.toString() ?? '') ?? fallback;
    }

    final prog = parseIntField(json['progress_percent'] ?? json['progressPercent'], 0).clamp(0, 100);
    final rem = parseIntField(json['remaining_percent'] ?? json['remainingPercent'], 100 - prog).clamp(0, 100);

    final rawEx = json['active_exercises'];
    final List<Map<String, dynamic>> parsedEx = [];
    if (rawEx is List) {
      for (final item in rawEx) {
        if (item is Map) {
          parsedEx.add(Map<String, dynamic>.from(item));
        }
      }
    }

    return PatientModel(
      id: json['id']?.toString() ?? json['_id']?.toString() ?? '',
      name: json['name']?.toString() ??
          json['full_name']?.toString() ??
          (json['sport'] != null ? '${json['sport']} Athlete' : 'Patient'),
      email: json['email']?.toString() ?? '',
      phone: json['phone']?.toString(),
      age: json['age'] != null ? parseIntField(json['age'], 0) : null,
      status: resolveStatus(),
      protocol: json['protocol']?.toString() ??
          json['sport']?.toString() ??
          'ACL Rehabilitation',
      week: parseIntField(json['week'] ?? json['recovery_week'], 1).clamp(1, 104),
      progressPercent: prog,
      remainingPercent: rem,
      painRating: parseIntField(
        json['pain_severity'] ?? json['pain_score'] ?? json['painRating'],
        0,
      ),
      painLocation: json['pain_locations']?.toString() ?? json['pain_location']?.toString(),
      adherencePercent: parseIntField(
        json['adherence_percent'] ?? json['adherencePercent'],
        0,
      ),
      completedExercises: parseIntField(json['completed_exercises'], 0),
      totalExercises: parseIntField(json['total_exercises'], parsedEx.length),
      dietPlan: json['diet_plan']?.toString(),
      studyGroup: json['study_group']?.toString(),
      latestGaitSpeed: (json['latest_gs'] as num?)?.toDouble(),
      latestStrideLength: (json['latest_sl'] as num?)?.toDouble(),
      latestPostureAngle: (json['latest_pa'] as num?)?.toDouble(),
      latestSteps: (json['latest_sc'] as num?)?.toInt(),
      activePlanTitle: json['active_plan_title']?.toString(),
      activePlanNotes: json['active_plan_notes']?.toString(),
      activeExercises: parsedEx,
    );
  }
}
