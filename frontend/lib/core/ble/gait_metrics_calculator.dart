import 'dart:collection';
import 'dart:math' as math;
import 'witmotion_packet.dart';

/// Configurable axis for sagittal plane posture angle mapping.
enum SagittalAxis {
  pitch,
  roll,
}

/// A computed gait telemetry sample formatted for the backend sensor upload schema.
class GaitSample {
  /// Gait speed in meters per second (clamped 0.0 – 10.0 m/s)
  final double gs;

  /// Cumulative step count
  final int sc;

  /// Estimated stride length in meters (0.0 – 3.0 m)
  final double sl;

  /// Posture angle in degrees (-180.0° to 180.0°)
  final double pa;

  /// Device Unix timestamp in seconds
  final int ts;

  const GaitSample({
    required this.gs,
    required this.sc,
    required this.sl,
    required this.pa,
    required this.ts,
  });

  /// Serializes into the exact JSON schema required by POST /api/v1/sensors/upload.
  Map<String, dynamic> toJson() => {
        'gs': double.parse(gs.toStringAsFixed(2)),
        'sc': sc,
        'sl': double.parse(sl.toStringAsFixed(2)),
        'pa': double.parse(pa.toStringAsFixed(1)),
        'ts': ts,
      };

  @override
  String toString() =>
      'GaitSample(gs: ${gs.toStringAsFixed(2)}m/s, sc: $sc, sl: ${sl.toStringAsFixed(2)}m, pa: ${pa.toStringAsFixed(1)}°, ts: $ts)';
}

/// Pure, deterministic calculation engine that processes raw IMU kinematics
/// and derives gait metrics: Step Count (sc), Stride Length (sl), Gait Speed (gs),
/// and Posture Angle (pa).
///
/// NOTE (PhD Research & Clinical Transparency):
/// The step count, stride length, and gait speed computed here are algorithmic
/// approximations based on kinematic peak detection and biomechanical height ratios,
/// NOT direct hardware sensor measurements. These starting thresholds must be
/// empirically calibrated against ground-truth measurements (e.g., manual step counting
/// over a measured track) once physical hardware arrives.
class GaitMetricsCalculator {
  /// Acceleration threshold (in g) required to arm the step detection trigger.
  final double upperThreshold;

  /// Acceleration threshold (in g) required to complete the step cycle (hysteresis).
  final double lowerThreshold;

  /// Minimum refractory interval between steps to prevent false rebound triggers.
  final int minPeakIntervalMs;

  /// Moving average filter window size to smooth high-frequency accelerometer noise.
  final int filterWindowSize;

  /// Athlete height in meters used for the biomechanics stride-length approximation.
  final double athleteHeightMeters;

  /// Biomechanical stride length to height ratio (default: ~0.8 for normal human gait).
  final double heightRatio;

  /// Sensor axis mapped to the sagittal plane posture angle (pitch vs roll).
  final SagittalAxis sagittalAxis;

  /// Inactivity duration after which gait speed decays to 0.0 m/s.
  final int stationaryTimeoutMs;

  // ── Stateful tracking ──────────────────────────────────────────────────────
  int _stepCount = 0;
  bool _isArmed = false;
  DateTime? _lastStepTime;
  final Queue<double> _filterQueue = Queue<double>();
  double _filterSum = 0.0;

  // Step timestamps within sliding window for cadence derivation
  final List<DateTime> _recentStepTimes = [];
  static const int _cadenceWindowSeconds = 5;

  GaitMetricsCalculator({
    this.upperThreshold = 1.20,
    this.lowerThreshold = 0.80,
    this.minPeakIntervalMs = 250,
    this.filterWindowSize = 8,
    this.athleteHeightMeters = 1.75,
    this.heightRatio = 0.80,
    this.sagittalAxis = SagittalAxis.pitch,
    this.stationaryTimeoutMs = 2500,
  });

  /// Current cumulative step count.
  int get stepCount => _stepCount;

  /// Resets step count and filter state.
  void reset() {
    _stepCount = 0;
    _isArmed = false;
    _lastStepTime = null;
    _filterQueue.clear();
    _filterSum = 0.0;
    _recentStepTimes.clear();
  }

  /// Updates athlete height for stride length approximation.
  double get estimatedStrideLength {
    final rawSl = athleteHeightMeters * heightRatio;
    return rawSl.clamp(0.2, 3.0);
  }

  /// Processes a single raw [WitMotionPacket] and outputs the derived [GaitSample].
  GaitSample processPacket(WitMotionPacket packet) {
    final now = packet.timestamp;

    // 1. Acceleration Magnitude: sqrt(ax^2 + ay^2 + az^2)
    final rawMag = math.sqrt(
      packet.accelX * packet.accelX +
      packet.accelY * packet.accelY +
      packet.accelZ * packet.accelZ,
    );

    // 2. Moving-Average Low-Pass Filter
    _filterQueue.addLast(rawMag);
    _filterSum += rawMag;
    if (_filterQueue.length > filterWindowSize) {
      _filterSum -= _filterQueue.removeFirst();
    }
    final filteredMag = _filterSum / _filterQueue.length;

    // 3. Peak Detection with Hysteresis & Refractory Period
    if (!_isArmed) {
      if (filteredMag >= upperThreshold) {
        _isArmed = true;
      }
    } else {
      if (filteredMag <= lowerThreshold) {
        final elapsedSinceLast = _lastStepTime == null
            ? minPeakIntervalMs + 1
            : now.difference(_lastStepTime!).inMilliseconds;

        if (elapsedSinceLast >= minPeakIntervalMs) {
          _stepCount++;
          _lastStepTime = now;
          _recentStepTimes.add(now);
        }
        _isArmed = false;
      }
    }

    // 4. Cadence & Gait Speed Calculation
    // Remove step timestamps outside sliding window
    final cutoff = now.subtract(const Duration(seconds: _cadenceWindowSeconds));
    _recentStepTimes.removeWhere((t) => t.isBefore(cutoff));

    double gaitSpeed = 0.0;
    final isStationary = _lastStepTime == null ||
        now.difference(_lastStepTime!).inMilliseconds > stationaryTimeoutMs;

    if (!isStationary && _recentStepTimes.length >= 2) {
      final windowDuration = _recentStepTimes.last
              .difference(_recentStepTimes.first)
              .inMilliseconds /
          1000.0;

      if (windowDuration > 0.4) {
        // Step cadence = (number of step intervals) / total seconds
        final cadence = (_recentStepTimes.length - 1) / windowDuration;
        gaitSpeed = estimatedStrideLength * cadence;
      }
    }

    // Physiological limits clamped for backend schema compliance
    final clampedGs = gaitSpeed.clamp(0.0, 10.0);

    // 5. Posture Angle (Sagittal Plane Mapping)
    final double rawPa = sagittalAxis == SagittalAxis.pitch ? packet.pitch : packet.roll;
    final clampedPa = rawPa.clamp(-180.0, 180.0);

    // 6. Unix Epoch Timestamp
    final int ts = now.millisecondsSinceEpoch ~/ 1000;

    return GaitSample(
      gs: clampedGs,
      sc: _stepCount,
      sl: estimatedStrideLength,
      pa: clampedPa,
      ts: ts,
    );
  }
}
