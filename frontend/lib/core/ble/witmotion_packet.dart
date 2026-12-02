import 'package:flutter/foundation.dart';

/// Typed representation of a decoded WitMotion WT901BLECL motion packet (Flag 0x61).
///
/// Values are in physical units:
/// - Acceleration: g (±16g range)
/// - Gyroscope: deg/s (±2000 deg/s range)
/// - Euler Angles: degrees (±180° range)
class WitMotionPacket {
  /// Acceleration X (g)
  final double accelX;

  /// Acceleration Y (g)
  final double accelY;

  /// Acceleration Z (g)
  final double accelZ;

  /// Angular velocity X (deg/s)
  final double gyroX;

  /// Angular velocity Y (deg/s)
  final double gyroY;

  /// Angular velocity Z (deg/s)
  final double gyroZ;

  /// Angle X / Roll (degrees)
  final double roll;

  /// Angle Y / Pitch (degrees)
  final double pitch;

  /// Angle Z / Yaw (degrees)
  final double yaw;

  /// Capture timestamp
  final DateTime timestamp;

  const WitMotionPacket({
    required this.accelX,
    required this.accelY,
    required this.accelZ,
    required this.gyroX,
    required this.gyroY,
    required this.gyroZ,
    required this.roll,
    required this.pitch,
    required this.yaw,
    required this.timestamp,
  });

  /// Total acceleration magnitude: sqrt(ax^2 + ay^2 + az^2)
  double get accelerationMagnitude =>
      accelX * accelX + accelY * accelY + accelZ * accelZ > 0
          ? (accelX * accelX + accelY * accelY + accelZ * accelZ).clamp(0.0, double.infinity)
          : 0.0;

  @override
  String toString() {
    return 'WitMotionPacket(a=[${accelX.toStringAsFixed(2)}, ${accelY.toStringAsFixed(2)}, ${accelZ.toStringAsFixed(2)}]g, '
        'g=[${gyroX.toStringAsFixed(1)}, ${gyroY.toStringAsFixed(1)}, ${gyroZ.toStringAsFixed(1)}]°/s, '
        'ang=[r:${roll.toStringAsFixed(1)}, p:${pitch.toStringAsFixed(1)}, y:${yaw.toStringAsFixed(1)}]°)';
  }
}

/// Parser for WitMotion WT901BLECL 20-byte BLE notification packets.
///
/// Protocol specification per WitMotion datasheet:
/// Byte 0:     0x55 (Packet header)
/// Byte 1:     Flag (0x61 = Accel + Gyro + Angle bundle; 0x71 = Magnetic / Register response)
/// Bytes 2-3:  AxL, AxH (Acceleration X, signed 16-bit LE, scale: raw / 32768 * 16 g)
/// Bytes 4-5:  AyL, AyH (Acceleration Y)
/// Bytes 6-7:  AzL, AzH (Acceleration Z)
/// Bytes 8-9:  GxL, GxH (Gyro X, signed 16-bit LE, scale: raw / 32768 * 2000 deg/s)
/// Bytes 10-11: GyL, GyH (Gyro Y)
/// Bytes 12-13: GzL, GzH (Gyro Z)
/// Bytes 14-15: RollL, RollH (Roll / Angle X, signed 16-bit LE, scale: raw / 32768 * 180 deg)
/// Bytes 16-17: PitchL, PitchH (Pitch / Angle Y)
/// Bytes 18-19: YawL, YawH (Yaw / Angle Z)
class WitMotionParser {
  static const int headerByte = 0x55;
  static const int flagMotionData = 0x61;
  static const int flagRegisterResponse = 0x71;
  static const int packetLength = 20;

  /// Decode a 16-bit little-endian signed two's complement integer.
  static int decodeInt16LE(List<int> bytes, int offset) {
    final int low = bytes[offset];
    final int high = bytes[offset + 1];
    int raw = (high << 8) | low;
    if (raw > 32767) {
      raw -= 65536;
    }
    return raw;
  }

  /// Parses a single standalone 20-byte buffer into a [WitMotionPacket].
  ///
  /// Returns null if:
  /// - The buffer is shorter than 20 bytes.
  /// - The packet does not begin with 0x55 (framing error).
  /// - Flag is 0x71 (register/magnetic field packet, safely ignored).
  /// - Parsing throws an unexpected format exception.
  static WitMotionPacket? parsePacket(List<int> bytes, [DateTime? timestamp]) {
    try {
      if (bytes.length < packetLength) {
        return null;
      }

      // Check header
      if (bytes[0] != headerByte) {
        return null;
      }

      final int flag = bytes[1];
      if (flag == flagRegisterResponse) {
        // Flag 0x71: Safely ignore magnetic/register packets per spec
        return null;
      }

      if (flag != flagMotionData) {
        // Unknown flag: discard safely
        return null;
      }

      final ts = timestamp ?? DateTime.now();

      // Decode 9 signed 16-bit little-endian channels
      final int rawAx = decodeInt16LE(bytes, 2);
      final int rawAy = decodeInt16LE(bytes, 4);
      final int rawAz = decodeInt16LE(bytes, 6);

      final int rawGx = decodeInt16LE(bytes, 8);
      final int rawGy = decodeInt16LE(bytes, 10);
      final int rawGz = decodeInt16LE(bytes, 12);

      final int rawRoll = decodeInt16LE(bytes, 14);
      final int rawPitch = decodeInt16LE(bytes, 16);
      final int rawYaw = decodeInt16LE(bytes, 18);

      // Convert to physical units using datasheet formulas
      final double accelX = (rawAx / 32768.0) * 16.0;
      final double accelY = (rawAy / 32768.0) * 16.0;
      final double accelZ = (rawAz / 32768.0) * 16.0;

      final double gyroX = (rawGx / 32768.0) * 2000.0;
      final double gyroY = (rawGy / 32768.0) * 2000.0;
      final double gyroZ = (rawGz / 32768.0) * 2000.0;

      final double roll = (rawRoll / 32768.0) * 180.0;
      final double pitch = (rawPitch / 32768.0) * 180.0;
      final double yaw = (rawYaw / 32768.0) * 180.0;

      return WitMotionPacket(
        accelX: accelX,
        accelY: accelY,
        accelZ: accelZ,
        gyroX: gyroX,
        gyroY: gyroY,
        gyroZ: gyroZ,
        roll: roll,
        pitch: pitch,
        yaw: yaw,
        timestamp: ts,
      );
    } catch (e, stack) {
      debugPrint('WitMotionParser: Error decoding packet: $e\n$stack');
      return null;
    }
  }

  /// Scans a byte buffer for valid 20-byte packets, automatically recovering
  /// from framing errors (resyncing on the next 0x55 byte) and returning all
  /// successfully decoded packets.
  static List<WitMotionPacket> parseBuffer(List<int> buffer, [DateTime? timestamp]) {
    final List<WitMotionPacket> packets = [];
    int cursor = 0;
    final int len = buffer.length;

    while (cursor + packetLength <= len) {
      // Find header byte 0x55
      if (buffer[cursor] != headerByte) {
        cursor++;
        continue;
      }

      final int flag = buffer[cursor + 1];
      if (flag == flagMotionData) {
        final slice = buffer.sublist(cursor, cursor + packetLength);
        final packet = parsePacket(slice, timestamp);
        if (packet != null) {
          packets.add(packet);
        }
        cursor += packetLength;
      } else if (flag == flagRegisterResponse) {
        // Skip register packet
        cursor += packetLength;
      } else {
        // Unrecognized flag after 0x55, advance by 1 to re-sync
        cursor++;
      }
    }

    return packets;
  }
}

/// Accumulating stream buffer that handles chunked / fragmented BLE notifications
/// and produces a stream of decoded [WitMotionPacket]s.
class WitMotionStreamBuffer {
  final List<int> _buffer = [];

  /// Feed incoming raw byte chunks from BLE notification.
  List<WitMotionPacket> push(Uint8List incomingChunk) {
    _buffer.addAll(incomingChunk);
    final List<WitMotionPacket> packets = [];

    while (_buffer.length >= WitMotionParser.packetLength) {
      // Find index of first 0x55
      final headerIdx = _buffer.indexOf(WitMotionParser.headerByte);
      if (headerIdx == -1) {
        // No header in entire buffer, drop all
        _buffer.clear();
        break;
      }

      if (headerIdx > 0) {
        // Drop preceding framing garbage bytes
        _buffer.removeRange(0, headerIdx);
      }

      if (_buffer.length < WitMotionParser.packetLength) {
        // Need more bytes to complete full 20-byte packet
        break;
      }

      final flag = _buffer[1];
      if (flag == WitMotionParser.flagMotionData) {
        final slice = _buffer.sublist(0, WitMotionParser.packetLength);
        final packet = WitMotionParser.parsePacket(slice);
        if (packet != null) {
          packets.add(packet);
        }
        _buffer.removeRange(0, WitMotionParser.packetLength);
      } else if (flag == WitMotionParser.flagRegisterResponse) {
        // Safely discard 20 bytes for 0x71 register packet
        _buffer.removeRange(0, WitMotionParser.packetLength);
      } else {
        // Invalid flag after 0x55: discard this 0x55 and re-sync
        _buffer.removeAt(0);
      }
    }

    // Safety guard to avoid unbounded buffer growth if stream is corrupted
    if (_buffer.length > 512) {
      _buffer.removeRange(0, _buffer.length - 128);
    }

    return packets;
  }

  void clear() {
    _buffer.clear();
  }
}
