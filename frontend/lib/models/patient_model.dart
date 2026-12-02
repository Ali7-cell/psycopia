import '../widgets/status_badge.dart';

enum PatientStatus { all, nearRecovery, inProgress, needsAttention }

class PatientModel {
  final String id;
  final String name;
  final String email;
  final StatusVariant status;
  final String protocol;
  final int week;
  final int progressPercent;
  final int painRating;
  final int adherencePercent;

  PatientModel({
    required this.id,
    required this.name,
    required this.email,
    required this.status,
    required this.protocol,
    required this.week,
    required this.progressPercent,
    required this.painRating,
    required this.adherencePercent,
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

    return PatientModel(
      id: json['id']?.toString() ?? json['_id']?.toString() ?? '',
      name: json['name']?.toString() ?? json['full_name']?.toString() ?? (json['sport'] != null ? '${json['sport']} Athlete' : 'Patient'),
      email: json['email']?.toString() ?? '',
      status: resolveStatus(),
      protocol: json['protocol']?.toString() ?? (json['sport'] != null ? '${json['sport']} Protocol' : 'Rehab Protocol'),
      week: (json['week'] ?? json['recovery_week'] ?? 1) is int
          ? (json['week'] ?? json['recovery_week'] ?? 1) as int
          : int.tryParse(json['week']?.toString() ?? json['recovery_week']?.toString() ?? '1') ?? 1,
      progressPercent: (json['progressPercent'] ?? json['progress_percent'] ?? 50) is int
          ? (json['progressPercent'] ?? json['progress_percent'] ?? 50) as int
          : int.tryParse(json['progressPercent']?.toString() ?? '50') ?? 50,
      painRating: (json['painRating'] ?? json['pain_score'] ?? 3) is int
          ? (json['painRating'] ?? json['pain_score'] ?? 3) as int
          : int.tryParse(json['painRating']?.toString() ?? '3') ?? 3,
      adherencePercent: (json['adherencePercent'] ?? json['adherence_percent'] ?? 80) is int
          ? (json['adherencePercent'] ?? json['adherence_percent'] ?? 80) as int
          : int.tryParse(json['adherencePercent']?.toString() ?? '80') ?? 80,
    );
  }

  static List<PatientModel> getMockRoster() {
    return [
      PatientModel(
        id: 'pat-1',
        name: 'Alex Morgan',
        email: 'alex.morgan@example.com',
        status: StatusVariant.nearRecovery,
        protocol: 'ACL Reconstruction (Hamstring)',
        week: 6,
        progressPercent: 88,
        painRating: 2,
        adherencePercent: 94,
      ),
      PatientModel(
        id: 'pat-2',
        name: 'Marcus Vance',
        email: 'marcus.vance@example.com',
        status: StatusVariant.onTrack,
        protocol: 'ACL Meniscus Repair',
        week: 4,
        progressPercent: 65,
        painRating: 4,
        adherencePercent: 88,
      ),
      PatientModel(
        id: 'pat-3',
        name: 'Elena Rostova',
        email: 'elena.rostova@example.com',
        status: StatusVariant.nearRecovery,
        protocol: 'Conservative ACL Rehab',
        week: 8,
        progressPercent: 92,
        painRating: 1,
        adherencePercent: 96,
      ),
      PatientModel(
        id: 'pat-4',
        name: 'David Kim',
        email: 'david.kim@example.com',
        status: StatusVariant.needsAttention,
        protocol: 'Quad Tendon Autograft',
        week: 2,
        progressPercent: 35,
        painRating: 7,
        adherencePercent: 50,
      ),
    ];
  }
}
