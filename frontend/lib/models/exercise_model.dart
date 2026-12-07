class ExerciseModel {
  final String id;
  final String logId;
  final int itemIndex;
  final String name;
  final int sets;
  final int reps;
  final String purpose;
  final int durationMinutes;
  bool completed;
  final String instructions;

  ExerciseModel({
    required this.id,
    this.logId = '',
    this.itemIndex = 0,
    required this.name,
    required this.sets,
    required this.reps,
    required this.purpose,
    required this.durationMinutes,
    this.completed = false,
    required this.instructions,
  });

  factory ExerciseModel.fromJson(
    Map<String, dynamic> json, {
    String parentLogId = '',
    int index = 0,
    bool fallbackCompleted = false,
  }) {
    final resolvedLogId = parentLogId.isNotEmpty
        ? parentLogId
        : (json['log_id']?.toString() ?? json['id']?.toString() ?? json['_id']?.toString() ?? '');
    final durationSec = json['duration_seconds'];
    int resolvedMinutes = 10;
    if (json['durationMinutes'] is int) {
      resolvedMinutes = json['durationMinutes'] as int;
    } else if (json['duration_minutes'] is int) {
      resolvedMinutes = json['duration_minutes'] as int;
    } else if (durationSec is num && durationSec > 0) {
      resolvedMinutes = (durationSec / 60).round().clamp(1, 180);
    }

    final bool isDone = json.containsKey('completed')
        ? json['completed'] == true
        : fallbackCompleted;

    return ExerciseModel(
      id: '$resolvedLogId:$index',
      logId: resolvedLogId,
      itemIndex: index,
      name: json['name']?.toString() ?? 'Exercise',
      sets: (json['sets'] ?? 3) is int
          ? (json['sets'] ?? 3) as int
          : int.tryParse(json['sets']?.toString() ?? '3') ?? 3,
      reps: (json['reps'] ?? 10) is int
          ? (json['reps'] ?? 10) as int
          : int.tryParse(json['reps']?.toString() ?? '10') ?? 10,
      purpose: json['purpose']?.toString() ?? json['notes']?.toString() ?? 'Rehabilitation target',
      durationMinutes: resolvedMinutes,
      completed: isDone,
      instructions: json['instructions']?.toString() ??
          json['notes']?.toString() ??
          'Perform smoothly within pain-free range of motion.',
    );
  }
}
