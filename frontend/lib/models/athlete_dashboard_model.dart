class AthleteDashboardData {
  final String id;
  final String name;
  final String condition;
  final int recoveryWeek;
  final int recoveryScore;
  final int planAdherence;
  final int painRating;
  final double gaitSpeed;
  final double strideLength;
  final double postureAngle;
  final int? heartRate;
  final double? emgActivation;

  AthleteDashboardData({
    required this.id,
    required this.name,
    required this.condition,
    required this.recoveryWeek,
    required this.recoveryScore,
    required this.planAdherence,
    required this.painRating,
    required this.gaitSpeed,
    required this.strideLength,
    required this.postureAngle,
    this.heartRate,
    this.emgActivation,
  });

  /// Construct from an API profile JSON map.
  /// Falls back to defaults for fields the API may not return yet.
  factory AthleteDashboardData.fromJson(Map<String, dynamic> json) {
    return AthleteDashboardData(
      id: json['_id']?.toString() ?? json['user_id']?.toString() ?? '',
      name: json['full_name'] ?? 'Athlete',
      condition: json['condition'] ?? json['injury_type'] ?? 'N/A',
      recoveryWeek: json['recovery_week'] ?? 0,
      recoveryScore: json['recovery_score'] ?? 0,
      planAdherence: json['plan_adherence'] ?? 0,
      painRating: json['pain_rating'] ?? 0,
      gaitSpeed: (json['gait_speed'] ?? 0).toDouble(),
      strideLength: (json['stride_length'] ?? 0).toDouble(),
      postureAngle: (json['posture_angle'] ?? 0).toDouble(),
      heartRate: json['heart_rate'],
      emgActivation: json['emg_activation']?.toDouble(),
    );
  }
}
