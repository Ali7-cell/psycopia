import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:psycopia_app/core/ble/witmotion_packet.dart';

void main() {
  group('WitMotion WT901BLECL Parser Unit Tests', () {
    test('Hand-verified Test 1: Stationary upright on table (+1g on Z, zero motion)', () {
      // 0x55 0x61
      // Ax=0, Ay=0, Az=+1g (raw=2048, LE: 0x00, 0x08)
      // Gx=0, Gy=0, Gz=0
      // Roll=0, Pitch=0, Yaw=0
      final bytes = Uint8List.fromList([
        0x55, 0x61, // Header & Flag
        0x00, 0x00, // Ax = 0.0g
        0x00, 0x00, // Ay = 0.0g
        0x00, 0x08, // Az = +1.0g (0x0800 = 2048 -> 2048/32768*16 = 1.0)
        0x00, 0x00, // Gx = 0.0 deg/s
        0x00, 0x00, // Gy = 0.0 deg/s
        0x00, 0x00, // Gz = 0.0 deg/s
        0x00, 0x00, // Roll = 0.0°
        0x00, 0x00, // Pitch = 0.0°
        0x00, 0x00, // Yaw = 0.0°
      ]);

      expect(bytes.length, equals(20));
      final packet = WitMotionParser.parsePacket(bytes);
      expect(packet, isNotNull);

      expect(packet!.accelX, closeTo(0.0, 0.001));
      expect(packet.accelY, closeTo(0.0, 0.001));
      expect(packet.accelZ, closeTo(1.0, 0.001));

      expect(packet.gyroX, closeTo(0.0, 0.001));
      expect(packet.gyroY, closeTo(0.0, 0.001));
      expect(packet.gyroZ, closeTo(0.0, 0.001));

      expect(packet.roll, closeTo(0.0, 0.001));
      expect(packet.pitch, closeTo(0.0, 0.001));
      expect(packet.yaw, closeTo(0.0, 0.001));
    });

    test('Hand-verified Test 2: Dynamic motion with negative two\'s complement', () {
      // Ax = -0.5g -> raw = -1024 -> 0xFC00 (LE: 0x00, 0xFC)
      // Ay = +2.0g -> raw = +4096 -> 0x1000 (LE: 0x00, 0x10)
      // Az = -1.0g -> raw = -2048 -> 0xF800 (LE: 0x00, 0xF8)
      // Gx = +500.0 deg/s -> raw = 8192 -> 0x2000 (LE: 0x00, 0x20)
      // Gy = -250.0 deg/s -> raw = -4096 -> 0xF000 (LE: 0x00, 0xF0)
      // Gz = ~100.0 deg/s -> raw = 1638 -> 0x0666 (LE: 0x66, 0x06)
      // Roll = +90.0° -> raw = 16384 -> 0x4000 (LE: 0x00, 0x40)
      // Pitch = -45.0° -> raw = -8192 -> 0xE000 (LE: 0x00, 0xE0)
      // Yaw = -180.0° -> raw = -32768 -> 0x8000 (LE: 0x00, 0x80)
      final bytes = Uint8List.fromList([
        0x55, 0x61, // Header & Flag
        0x00, 0xFC, // Ax = -0.5g
        0x00, 0x10, // Ay = +2.0g
        0x00, 0xF8, // Az = -1.0g
        0x00, 0x20, // Gx = +500.0 deg/s
        0x00, 0xF0, // Gy = -250.0 deg/s
        0x66, 0x06, // Gz = +99.98 deg/s
        0x00, 0x40, // Roll = +90.0°
        0x00, 0xE0, // Pitch = -45.0°
        0x00, 0x80, // Yaw = -180.0°
      ]);

      final packet = WitMotionParser.parsePacket(bytes);
      expect(packet, isNotNull);

      expect(packet!.accelX, closeTo(-0.5, 0.005));
      expect(packet.accelY, closeTo(2.0, 0.005));
      expect(packet.accelZ, closeTo(-1.0, 0.005));

      expect(packet.gyroX, closeTo(500.0, 0.1));
      expect(packet.gyroY, closeTo(-250.0, 0.1));
      expect(packet.gyroZ, closeTo(100.0, 0.1));

      expect(packet.roll, closeTo(90.0, 0.05));
      expect(packet.pitch, closeTo(-45.0, 0.05));
      expect(packet.yaw, closeTo(-180.0, 0.05));
    });

    test('Framing error recovery: stray leading garbage bytes resync to next 0x55 0x61', () {
      final garbageAndPacket = Uint8List.fromList([
        0xAA, 0xBB, 0x01, 0x23, // Garbage bytes before frame start
        0x55, 0x61, // Valid Header & Flag
        0x00, 0x00, 0x00, 0x00, 0x00, 0x08, // Az = +1.0g
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
      ]);

      final packets = WitMotionParser.parseBuffer(garbageAndPacket);
      expect(packets.length, equals(1));
      expect(packets.first.accelZ, closeTo(1.0, 0.001));
    });

    test('Stream buffer handles chunked bytes across multiple BLE notifications', () {
      final streamBuffer = WitMotionStreamBuffer();

      final part1 = Uint8List.fromList([0x55, 0x61, 0x00, 0x00, 0x00, 0x00, 0x00, 0x08]);
      final part2 = Uint8List.fromList([
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
      ]);

      // First chunk is incomplete (8 bytes) -> no packets yet
      final result1 = streamBuffer.push(part1);
      expect(result1.isEmpty, isTrue);

      // Second chunk completes the 20-byte packet
      final result2 = streamBuffer.push(part2);
      expect(result2.length, equals(1));
      expect(result2.first.accelZ, closeTo(1.0, 0.001));
    });

    test('Flag 0x71 (magnetic field / register response) is safely ignored', () {
      final regBytes = Uint8List.fromList([
        0x55, 0x71, // Register packet
        0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08,
        0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x0E, 0x0F, 0x10,
        0x11, 0x12,
      ]);

      final packet = WitMotionParser.parsePacket(regBytes);
      expect(packet, isNull);
    });

    test('Malformed / truncated packet is safely dropped without throwing', () {
      final truncated = Uint8List.fromList([0x55, 0x61, 0x01, 0x02]);
      expect(WitMotionParser.parsePacket(truncated), isNull);

      final wrongHeader = Uint8List.fromList(List.filled(20, 0x00));
      expect(WitMotionParser.parsePacket(wrongHeader), isNull);
    });
  });
}
