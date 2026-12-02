import '../widgets/status_badge.dart';

class AssessmentInstrumentModel {
  final String id;
  final String type;
  final String name;
  final String description;
  final String durationEstimate;
  final StatusVariant status;
  final String? lastCompletedDate;
  final String scoreRange;
  final double maxScore;
  final int? itemsCount;

  AssessmentInstrumentModel({
    required this.id,
    required this.type,
    required this.name,
    required this.description,
    required this.durationEstimate,
    required this.status,
    this.lastCompletedDate,
    required this.scoreRange,
    required this.maxScore,
    this.itemsCount,
  });

  String get title => name;
  String get durationText => durationEstimate;

  String get statusText {
    if (lastCompletedDate != null) {
      return 'Completed ($lastCompletedDate)';
    }
    if (status == StatusVariant.warning) {
      return 'Pending Today';
    }
    if (id == 'inst-single-leg-hop' || id == 'inst-2') return 'Due in 3 days';
    if (id == 'inst-y-balance' || id == 'inst-4') return 'Due in 5 days';
    return 'Pending Today';
  }

  factory AssessmentInstrumentModel.fromJson(Map<String, dynamic> json) {
    StatusVariant variant = StatusVariant.neutral;
    final id = json['id']?.toString() ?? '';
    if (id.contains('lefs') || id.contains('mmt') || id.contains('lysholm')) {
      variant = StatusVariant.warning;
    } else if (id.contains('ikdc')) {
      variant = StatusVariant.success;
    }

    return AssessmentInstrumentModel(
      id: json['id']?.toString() ?? '',
      type: json['type']?.toString() ?? json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      durationEstimate: json['duration_estimate']?.toString() ?? '5–10 mins',
      status: variant,
      lastCompletedDate: id.contains('ikdc') ? 'Yesterday' : null,
      scoreRange: json['score_range']?.toString() ?? '0–100',
      maxScore: (json['max_score'] as num?)?.toDouble() ?? 100.0,
      itemsCount: json['items_count'] as int?,
    );
  }

  static List<AssessmentInstrumentModel> getDefaultList() {
    return [
      AssessmentInstrumentModel(
        id: 'inst-lysholm',
        type: 'lysholm',
        name: 'Lysholm Knee Scoring Scale',
        description: 'Evaluates limp, support, locking, instability, pain, swelling, stair climbing, & squatting.',
        durationEstimate: '5–8 mins',
        status: StatusVariant.warning,
        scoreRange: '0–100 points',
        maxScore: 100.0,
        itemsCount: 8,
      ),
      AssessmentInstrumentModel(
        id: 'inst-single-leg-hop',
        type: 'single_leg_hop',
        name: 'Single-Leg Hop Test',
        description: 'Limb symmetry index comparison for single hop, triple hop, & crossover hop distance.',
        durationEstimate: '10–12 mins',
        status: StatusVariant.neutral,
        scoreRange: '0–100% LSI',
        maxScore: 100.0,
        itemsCount: 3,
      ),
      AssessmentInstrumentModel(
        id: 'inst-ikdc',
        type: 'ikdc',
        name: 'IKDC Subjective Knee Evaluation',
        description: 'Standardized questionnaire for symptoms, sports activities, & function.',
        durationEstimate: '8–10 mins',
        status: StatusVariant.success,
        lastCompletedDate: 'Yesterday',
        scoreRange: '0–100 score',
        maxScore: 100.0,
        itemsCount: 10,
      ),
      AssessmentInstrumentModel(
        id: 'inst-y-balance',
        type: 'y_balance',
        name: 'Y-Balance Lower Quarter Test',
        description: 'Dynamic neuromuscular control & anterior/posteromedial reach distance asymmetry.',
        durationEstimate: '10–15 mins',
        status: StatusVariant.neutral,
        scoreRange: 'Composite %',
        maxScore: 100.0,
        itemsCount: 3,
      ),
      AssessmentInstrumentModel(
        id: 'inst-mmt',
        type: 'mmt',
        name: 'Manual Muscle Testing (MMT)',
        description: 'Clinical grade assessment of knee flexors, extension strength & hip abductors.',
        durationEstimate: '5–7 mins',
        status: StatusVariant.warning,
        scoreRange: 'Grade 0–5',
        maxScore: 5.0,
        itemsCount: 3,
      ),
      AssessmentInstrumentModel(
        id: 'inst-lefs',
        type: 'lefs',
        name: 'Lower Extremity Functional Scale (LEFS)',
        description: '20-item patient-reported questionnaire evaluating functional limitations in daily activities.',
        durationEstimate: '5–8 mins',
        status: StatusVariant.warning,
        scoreRange: '0–80 points',
        maxScore: 80.0,
        itemsCount: 20,
      ),
    ];
  }
}
