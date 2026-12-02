import 'package:flutter_test/flutter_test.dart';
import 'package:psycopia_app/core/ble/gait_metrics_calculator.dart';
import 'package:psycopia_app/core/ble/witmotion_packet.dart';

void main() {
  group('GaitMetricsCalculator Unit Tests', () {
    test('Posture angle mapping selects configured axis and clamps within ±180°', () {
      // Default axis is pitch
      final calcPitch = GaitMetricsCalculator(sagittalAxis: SagittalAxis.pitch);
      final packetPitch = WitMotionPacket(
        accelX: 0,
        accelY: 0,
        accelZ: 1.0,
        gyroX: 0,
        gyroY: 0,
        gyroZ: 0,
        roll: 15.0,
        pitch: -32.5,
        yaw: 0,
        timestamp: DateTime.now(),
      );

      final sample1 = calcPitch.processPacket(packetPitch);
      expect(sample1.pa, closeTo(-32.5, 0.01));

      // Configured axis is roll
      final calcRoll = GaitMetricsCalculator(sagittalAxis: SagittalAxis.roll);
      final sample2 = calcRoll.processPacket(packetPitch);
      expect(sample2.pa, closeTo(15.0, 0.01));
    });

    test('Stride length calculation uses height-ratio approximation', () {
      final calc1 = GaitMetricsCalculator(athleteHeightMeters: 1.75, heightRatio: 0.8);
      expect(calc1.estimatedStrideLength, closeTo(1.40, 0.01));

      final calc2 = GaitMetricsCalculator(athleteHeightMeters: 1.60, heightRatio: 0.8);
      expect(calc2.estimatedStrideLength, closeTo(1.28, 0.01));
    });

    test('Sub-threshold acceleration fluctuations do NOT trigger step increments', () {
      final calc = GaitMetricsCalculator(
        upperThreshold: 1.2,
        lowerThreshold: 0.8,
        filterWindowSize: 4,
      );

      final baseTime = DateTime(2026, 9, 16, 10, 0, 0);

      // Feed stationary baseline (~1.0g on Z)
      for (int i = 0; i < 20; i++) {
        final packet = WitMotionPacket(
          accelX: 0.05,
          accelY: 0.05,
          accelZ: 0.98, // mag ≈ 0.98g, well below 1.2g
          gyroX: 0,
          gyroY: 0,
          gyroZ: 0,
          roll: 0,
          pitch: 0,
          yaw: 0,
          timestamp: baseTime.add(Duration(milliseconds: i * 50)),
        );
        final sample = calc.processPacket(packet);
        expect(sample.sc, equals(0));
      }
    });

    test('Step detection triggers when magnitude crosses upper then lower threshold', () {
      final calc = GaitMetricsCalculator(
        upperThreshold: 1.2,
        lowerThreshold: 0.8,
        minPeakIntervalMs: 200,
        filterWindowSize: 1, // Single sample filter to test raw state transitions
      );

      var time = DateTime(2026, 9, 16, 10, 0, 0);

      // Baseline resting: 1.0g -> no step
      var p1 = WitMotionPacket(
        accelX: 0, accelY: 0, accelZ: 1.0,
        gyroX: 0, gyroY: 0, gyroZ: 0,
        roll: 0, pitch: 0, yaw: 0,
        timestamp: time,
      );
      expect(calc.processPacket(p1).sc, equals(0));

      // Peak rise: 1.4g -> arms the detector, but step is not counted until drop
      time = time.add(const Duration(milliseconds: 100));
      var p2 = WitMotionPacket(
        accelX: 0, accelY: 0, accelZ: 1.4,
        gyroX: 0, gyroY: 0, gyroZ: 0,
        roll: 0, pitch: 0, yaw: 0,
        timestamp: time,
      );
      expect(calc.processPacket(p2).sc, equals(0));

      // Valley drop: 0.7g -> below lower threshold (0.8g), step completes!
      time = time.add(const Duration(milliseconds: 250));
      var p3 = WitMotionPacket(
        accelX: 0, accelY: 0, accelZ: 0.7,
        gyroX: 0, gyroY: 0, gyroZ: 0,
        roll: 0, pitch: 0, yaw: 0,
        timestamp: time,
      );
      expect(calc.processPacket(p3).sc, equals(1));

      // Second step: rise to 1.5g
      time = time.add(const Duration(milliseconds: 300));
      var p4 = WitMotionPacket(
        accelX: 0, accelY: 0, accelZ: 1.5,
        gyroX: 0, gyroY: 0, gyroZ: 0,
        roll: 0, pitch: 0, yaw: 0,
        timestamp: time,
      );
      expect(calc.processPacket(p4).sc, equals(1));

      // Second step: drop to 0.75g -> step count becomes 2
      time = time.add(const Duration(milliseconds: 260));
      var p5 = WitMotionPacket(
        accelX: 0, accelY: 0, accelZ: 0.75,
        gyroX: 0, gyroY: 0, gyroZ: 0,
        roll: 0, pitch: 0, yaw: 0,
        timestamp: time,
      );
      final sample = calc.processPacket(p5);
      expect(sample.sc, equals(2));
      // Stride length = 1.4m. Steps = 2 over ~0.56s -> positive gait speed
      expect(sample.gs, greaterThan(0.0));
      expect(sample.gs, lessThanOrEqualTo(10.0));
    });

    test('Refractory period rejects false double-counting on rebound impact', () {
      final calc = GaitMetricsCalculator(
        upperThreshold: 1.2,
        lowerThreshold: 0.8,
        minPeakIntervalMs: 250,
        filterWindowSize: 1,
      );

      var time = DateTime(2026, 9, 16, 10, 0, 0);

      // Step 1: Rise
      time = time.add(const Duration(milliseconds: 100));
      calc.processPacket(WitMotionPacket(
        accelX: 0, accelY: 0, accelZ: 1.3,
        gyroX: 0, gyroY: 0, gyroZ: 0,
        roll: 0, pitch: 0, yaw: 0,
        timestamp: time,
      ));

      // Step 1: Drop
      time = time.add(const Duration(milliseconds: 100));
      expect(calc.processPacket(WitMotionPacket(
        accelX: 0, accelY: 0, accelZ: 0.7,
        gyroX: 0, gyroY: 0, gyroZ: 0,
        roll: 0, pitch: 0, yaw: 0,
        timestamp: time,
      )).sc, equals(1));

      // Rapid rebound rise only 50ms later (< 250ms refractory period)
      time = time.add(const Duration(milliseconds: 50));
      calc.processPacket(WitMotionPacket(
        accelX: 0, accelY: 0, accelZ: 1.3,
        gyroX: 0, gyroY: 0, gyroZ: 0,
        roll: 0, pitch: 0, yaw: 0,
        timestamp: time,
      ));

      // Rapid rebound drop 50ms later (total 100ms < 250ms) -> Must NOT count
      time = time.add(const Duration(milliseconds: 50));
      final sampleRebound = calc.processPacket(WitMotionPacket(
        accelX: 0, accelY: 0, accelZ: 0.7,
        gyroX: 0, gyroY: 0, gyroZ: 0,
        roll: 0, pitch: 0, yaw: 0,
        timestamp: time,
      ));
      expect(sampleRebound.sc, equals(1)); // Still 1!
    });

    test('JSON serialization matches backend sensor upload schema', () {
      const sample = GaitSample(
        gs: 1.24,
        sc: 42,
        sl: 1.40,
        pa: 12.3,
        ts: 1726000000,
      );

      final json = sample.toJson();
      expect(json['gs'], equals(1.24));
      expect(json['sc'], equals(42));
      expect(json['sl'], equals(1.40));
      expect(json['pa'], equals(12.3));
      expect(json['ts'], equals(1726000000));
    });
  });
}
