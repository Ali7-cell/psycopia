class ExerciseModel {
  final String id;
  final String name;
  final int sets;
  final int reps;
  final String purpose;
  final int durationMinutes;
  bool completed;
  final String instructions;

  ExerciseModel({
    required this.id,
    required this.name,
    required this.sets,
    required this.reps,
    required this.purpose,
    required this.durationMinutes,
    this.completed = false,
    required this.instructions,
  });

  factory ExerciseModel.fromJson(Map<String, dynamic> json) {
    return ExerciseModel(
      id: json['id']?.toString() ?? json['_id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Exercise',
      sets: (json['sets'] ?? 3) is int
          ? (json['sets'] ?? 3) as int
          : int.tryParse(json['sets']?.toString() ?? '3') ?? 3,
      reps: (json['reps'] ?? 10) is int
          ? (json['reps'] ?? 10) as int
          : int.tryParse(json['reps']?.toString() ?? '10') ?? 10,
      purpose: json['purpose']?.toString() ?? json['notes']?.toString() ?? 'Rehabilitation target',
      durationMinutes: (json['durationMinutes'] ?? (json['duration_seconds'] != null ? ((json['duration_seconds'] as num) / 60).round() : 10)) is int
          ? (json['durationMinutes'] ?? (json['duration_seconds'] != null ? ((json['duration_seconds'] as num) / 60).round() : 10)) as int
          : 10,
      completed: json['completed'] == true,
      instructions: json['instructions']?.toString() ?? json['notes']?.toString() ?? 'Perform carefully as advised.',
    );
  }

  static List<ExerciseModel> getMockList() {
    return [
      ExerciseModel(
        id: 'ex-1',
        name: 'Prone Passive Knee Extension',
        sets: 3,
        reps: 10,
        purpose: 'Terminal knee extension & graft protection',
        durationMinutes: 12,
        completed: true,
        instructions:
            'Lie prone with legs hanging over table edge. Allow gravity to passively extend the knee toward 0 degrees.',
      ),
      ExerciseModel(
        id: 'ex-2',
        name: 'Quad Sets with Towel Roll',
        sets: 4,
        reps: 15,
        purpose: 'VMO isometric activation',
        durationMinutes: 10,
        completed: true,
        instructions:
            'Place rolled towel behind knee. Contract quadriceps muscle pushing knee down into towel. Hold 5 seconds.',
      ),
      ExerciseModel(
        id: 'ex-3',
        name: 'Straight Leg Raises (SLR)',
        sets: 3,
        reps: 12,
        purpose: 'Hip flexor & quad strengthening without lag',
        durationMinutes: 15,
        completed: false,
        instructions:
            'Tighten quad completely before lifting leg 45 degrees. Lower slowly without letting knee flex.',
      ),
      ExerciseModel(
        id: 'ex-4',
        name: 'Seated Calf Presses (Band)',
        sets: 3,
        reps: 15,
        purpose: 'Gastrocnemius endurance & ankle stability',
        durationMinutes: 8,
        completed: false,
        instructions:
            'Loop resistance band around midfoot. Press ankle down against resistance slowly and return.',
      ),
    ];
  }
}
