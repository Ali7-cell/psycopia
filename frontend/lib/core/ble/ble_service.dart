import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../api_client.dart';
import 'gait_metrics_calculator.dart';
import 'witmotion_packet.dart';

/// Service managing Bluetooth Low Energy communication with the WitMotion WT901BLECL
/// IMU sensor, real-time packet parsing, gait algorithm processing, and 5-second
/// batched telemetry uploads to the backend.
class BleService {
  // ── Singleton instance ──────────────────────────────────────────────────────
  static final BleService _instance = BleService._internal();
  factory BleService() => _instance;
  BleService._internal() {
    _initBatchUploadTimer();
  }

  // ── Dependencies & Helpers ──────────────────────────────────────────────────
  final WitMotionStreamBuffer _streamBuffer = WitMotionStreamBuffer();
  final GaitMetricsCalculator _gaitCalculator = GaitMetricsCalculator();

  // ── Known WitMotion GATT UUID patterns ──────────────────────────────────────
  // Common service UUIDs: 0000ffe5-0000-1000-8000-00805f9a34fb, 0xffe5, 0xffe4, 0xfff0
  // Common notify characteristic UUIDs: 0000ffe4-0000-1000-8000-00805f9a34fb, 0xffe4, 0xffe9
  static final List<String> _knownNotifyUuids = [
    '0000ffe4-0000-1000-8000-00805f9a34fb',
    'ffe4',
    '0000ffe9-0000-1000-8000-00805f9a34fb',
    'ffe9',
    '0000fff4-0000-1000-8000-00805f9a34fb',
    'fff4',
  ];

  // ── BLE State ──────────────────────────────────────────────────────────────
  BluetoothDevice? _connectedDevice;
  BluetoothCharacteristic? _notifyCharacteristic;
  StreamSubscription<BluetoothConnectionState>? _connectionStateSub;
  StreamSubscription<List<int>>? _charNotificationSub;
  StreamSubscription<List<ScanResult>>? _scanSub;

  bool _isUserDisconnect = false;
  int _reconnectAttempts = 0;
  Timer? _reconnectTimer;

  // Telemetry state
  GaitSample? _latestSample;
  int _batteryLevel = 95;

  // 5-second batch upload buffer
  final List<Map<String, dynamic>> _uploadBuffer = [];
  Timer? _uploadTimer;
  bool _isUploading = false;

  // ── Public Streams & Getters ────────────────────────────────────────────────
  final _gaitStreamController = StreamController<GaitSample>.broadcast();
  Stream<GaitSample> get gaitStream => _gaitStreamController.stream;

  final _connectionStateController =
      StreamController<BluetoothConnectionState>.broadcast();
  Stream<BluetoothConnectionState> get connectionStateStream =>
      _connectionStateController.stream;

  final _scanResultsController = StreamController<List<ScanResult>>.broadcast();
  Stream<List<ScanResult>> get scanResultsStream =>
      _scanResultsController.stream;

  final _errorController = StreamController<String?>.broadcast();
  Stream<String?> get errorStream => _errorController.stream;
  String? _lastError;
  String? get lastError => _lastError;

  void _setError(String? msg) {
    _lastError = msg;
    _errorController.add(msg);
  }

  /// Request required Android/iOS Bluetooth runtime permissions before scan/connect.
  Future<bool> _ensureBlePermissions() async {
    if (kIsWeb) return true;
    if (Platform.isAndroid) {
      final statuses = await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.locationWhenInUse,
      ].request();

      final scanOk = statuses[Permission.bluetoothScan]?.isGranted == true ||
          statuses[Permission.locationWhenInUse]?.isGranted == true;
      final connectOk = statuses[Permission.bluetoothConnect]?.isGranted == true ||
          statuses[Permission.bluetoothConnect]?.isRestricted == false;

      if (!scanOk || !connectOk) {
        _setError(
          'Bluetooth permission denied. Allow Nearby Devices / Bluetooth in Android Settings.',
        );
        return false;
      }
    }
    return true;
  }

  bool get isConnected =>
      _connectedDevice != null &&
      _lastKnownState == BluetoothConnectionState.connected;

  BluetoothConnectionState _lastKnownState =
      BluetoothConnectionState.disconnected;
  BluetoothConnectionState get connectionState => _lastKnownState;

  String get connectedDeviceName =>
      _connectedDevice?.platformName.isNotEmpty == true
          ? _connectedDevice!.platformName
          : (_connectedDevice?.remoteId.str ?? 'No Sensor Connected');

  String? get connectedDeviceId => _connectedDevice?.remoteId.str;
  int get batteryLevel => _batteryLevel;
  GaitSample? get latestSample => _latestSample;
  GaitMetricsCalculator get gaitCalculator => _gaitCalculator;

  // ── Scanning ───────────────────────────────────────────────────────────────

  /// Scans for BLE peripherals advertising in the area.
  /// Logs all discovered devices, remote IDs, RSSI, and advertised services.
  Future<void> startScan({Duration timeout = const Duration(seconds: 15)}) async {
    _setError(null);
    try {
      if (!await FlutterBluePlus.isSupported) {
        _setError('Bluetooth Low Energy is not supported on this device.');
        return;
      }

      if (!await _ensureBlePermissions()) {
        return;
      }

      var adapterState = await FlutterBluePlus.adapterState.first;
      if (adapterState != BluetoothAdapterState.on) {
        if (!kIsWeb && Platform.isAndroid) {
          try {
            await FlutterBluePlus.turnOn();
            adapterState = await FlutterBluePlus.adapterState
                .firstWhere((s) => s == BluetoothAdapterState.on)
                .timeout(const Duration(seconds: 6));
          } catch (_) {
            _setError('Please turn on Bluetooth to scan for WT901BLECL sensors.');
            return;
          }
        } else {
          _setError('Please turn on Bluetooth to scan for sensors.');
          return;
        }
      }

      await stopScan();

      _scanSub = FlutterBluePlus.scanResults.listen((results) {
        _scanResultsController.add(results);
        for (final r in results) {
          final name = r.device.platformName.isNotEmpty
              ? r.device.platformName
              : r.advertisementData.advName;
          debugPrint(
            'BLE Scan Discovered: "$name" [${r.device.remoteId}] '
            'RSSI: ${r.rssi} dBm, Services: ${r.advertisementData.serviceUuids}',
          );
        }
      });

      debugPrint('BLE: Starting BLE scan (timeout: ${timeout.inSeconds}s)...');
      await FlutterBluePlus.startScan(
        timeout: timeout,
        androidUsesFineLocation: false,
      );
    } catch (e, stack) {
      debugPrint('BLE: Error during scan start: $e\n$stack');
      _setError('Unable to scan for Bluetooth devices. Check Bluetooth & Nearby Devices permission.');
    }
  }

  /// Cancels an active scan.
  Future<void> stopScan() async {
    try {
      if (FlutterBluePlus.isScanningNow) {
        await FlutterBluePlus.stopScan();
      }
      await _scanSub?.cancel();
      _scanSub = null;
    } catch (e) {
      debugPrint('BLE: Error stopping scan: $e');
    }
  }

  // ── Connection & GATT Service Discovery ────────────────────────────────────

  /// Connects to a target [BluetoothDevice], discovers GATT services,
  /// logs all UUIDs, and subscribes to the WitMotion notification characteristic.
  Future<bool> connect(BluetoothDevice device) async {
    _setError(null);
    _isUserDisconnect = false;
    _reconnectTimer?.cancel();
    await stopScan();

    if (!await _ensureBlePermissions()) {
      return false;
    }

    try {
      debugPrint('BLE: Connecting to ${device.platformName} [${device.remoteId}]...');

      bool hasConnected = false;

      // Listen for connection status transitions
      await _connectionStateSub?.cancel();
      _connectionStateSub = device.connectionState.listen((state) {
        debugPrint('BLE: Device ${device.remoteId} state changed -> $state');

        if (state == BluetoothConnectionState.connected) {
          hasConnected = true;
          _connectedDevice = device;
          _reconnectAttempts = 0;
          _updateConnectionState(state);
        } else if (state == BluetoothConnectionState.disconnected && hasConnected) {
          _cleanupOnDisconnect();
          if (!_isUserDisconnect) {
            _scheduleReconnect(device);
          }
        }
      });

      // Perform connection with 15s timeout
      await device.connect(
        autoConnect: false,
        timeout: const Duration(seconds: 15),
      );
      hasConnected = true;
      _connectedDevice = device;
      _updateConnectionState(BluetoothConnectionState.connected);

      if (!kIsWeb && Platform.isAndroid) {
        try {
          await device.requestMtu(247);
        } catch (_) {}
      }

      // Perform GATT discovery
      final success = await _discoverGattAndSubscribe(device);
      if (!success) {
        _setError('Connected but no WitMotion telemetry characteristic was found.');
        debugPrint('BLE: Failed to subscribe to notify characteristic. Disconnecting...');
        await disconnect();
        return false;
      }

      return true;
    } catch (e, stack) {
      debugPrint('BLE: Connection failed to ${device.remoteId}: $e\n$stack');
      _setError('Could not connect to sensor. Make sure it is powered on and nearby.');
      _cleanupOnDisconnect();
      return false;
    }
  }

  /// Discovers GATT services and characteristics, logs all discovered UUIDs,
  /// and binds to the sensor stream characteristic.
  Future<bool> _discoverGattAndSubscribe(BluetoothDevice device) async {
    try {
      debugPrint('BLE: Discovering GATT services for ${device.remoteId}...');
      final services = await device.discoverServices();

      // Log complete GATT tree per spec
      debugPrint('═══════════════════════════════════════════════════════════════════════');
      debugPrint('GATT SERVICE DISCOVERY: ${device.platformName} [${device.remoteId}]');
      debugPrint('═══════════════════════════════════════════════════════════════════════');
      for (final s in services) {
        debugPrint('SERVICE UUID: ${s.uuid}');
        for (final c in s.characteristics) {
          debugPrint(
            '  └─ CHAR UUID: ${c.uuid} '
            '[Read: ${c.properties.read}, Write: ${c.properties.write || c.properties.writeWithoutResponse}, '
            'Notify: ${c.properties.notify}, Indicate: ${c.properties.indicate}]',
          );
        }
      }
      debugPrint('═══════════════════════════════════════════════════════════════════════');

      // 1. Check for standard battery service (0x180F) if present
      for (final s in services) {
        if (s.uuid.str128.contains('180f')) {
          for (final c in s.characteristics) {
            if (c.uuid.str128.contains('2a19') && c.properties.read) {
              try {
                final val = await c.read();
                if (val.isNotEmpty) {
                  _batteryLevel = val.first;
                  debugPrint('BLE: Read battery level: $_batteryLevel%');
                }
              } catch (_) {}
            }
          }
        }
      }

      // 2. Find streaming notify characteristic
      BluetoothCharacteristic? targetChar;

      // Strategy A: Check known WitMotion notification UUIDs
      for (final s in services) {
        for (final c in s.characteristics) {
          final cUuid = c.uuid.str128.toLowerCase();
          for (final known in _knownNotifyUuids) {
            if (cUuid.contains(known.toLowerCase()) &&
                (c.properties.notify || c.properties.indicate)) {
              targetChar = c;
              debugPrint('BLE: Matched known WitMotion notify characteristic: ${c.uuid}');
              break;
            }
          }
          if (targetChar != null) break;
        }
        if (targetChar != null) break;
      }

      // Strategy B: Fallback to any characteristic with notify/indicate enabled
      if (targetChar == null) {
        for (final s in services) {
          for (final c in s.characteristics) {
            if (c.properties.notify || c.properties.indicate) {
              targetChar = c;
              debugPrint('BLE: Fallback to available notify characteristic: ${c.uuid} in service ${s.uuid}');
              break;
            }
          }
          if (targetChar != null) break;
        }
      }

      if (targetChar == null) {
        debugPrint('BLE: No suitable notify characteristic found on device ${device.remoteId}');
        return false;
      }

      _notifyCharacteristic = targetChar;

      // Enable notifications
      debugPrint('BLE: Enabling notifications on characteristic ${targetChar.uuid}...');
      await targetChar.setNotifyValue(true);

      // Listen for streaming incoming packet bytes
      await _charNotificationSub?.cancel();
      _charNotificationSub = targetChar.onValueReceived.listen(
        _handleIncomingBytes,
        onError: (err) => debugPrint('BLE: Notification stream error: $err'),
      );

      debugPrint('BLE: Successfully subscribed to notification stream from ${device.remoteId}');
      return true;
    } catch (e, stack) {
      debugPrint('BLE: Error during GATT service discovery: $e\n$stack');
      return false;
    }
  }

  // ── Packet Stream Processing ────────────────────────────────────────────────

  /// Processes raw incoming byte notifications from the BLE characteristic.
  void _handleIncomingBytes(List<int> bytes) {
    if (bytes.isEmpty) return;

    try {
      final packets = _streamBuffer.push(Uint8List.fromList(bytes));

      for (final packet in packets) {
        // Derive gait metrics from raw IMU packet
        final sample = _gaitCalculator.processPacket(packet);
        _latestSample = sample;

        // Broadcast to live UI subscribers
        _gaitStreamController.add(sample);

        // Queue in 5-second upload buffer
        _uploadBuffer.add(sample.toJson());

        // Trim buffer if too large (prevent memory explosion during long offline periods)
        if (_uploadBuffer.length > 500) {
          _uploadBuffer.removeRange(0, _uploadBuffer.length - 400);
        }
      }
    } catch (e, stack) {
      debugPrint('BLE: Error handling incoming bytes: $e\n$stack');
    }
  }

  // ── Disconnect & Reconnect Logic ───────────────────────────────────────────

  /// Disconnects cleanly from the current device.
  Future<void> disconnect() async {
    _isUserDisconnect = true;
    _reconnectTimer?.cancel();
    _reconnectAttempts = 0;

    try {
      if (_notifyCharacteristic != null) {
        try {
          await _notifyCharacteristic?.setNotifyValue(false);
        } catch (_) {}
      }
      if (_connectedDevice != null) {
        await _connectedDevice?.disconnect();
      }
    } catch (e) {
      debugPrint('BLE: Error during disconnect: $e');
    } finally {
      _cleanupOnDisconnect();
    }
  }

  void _cleanupOnDisconnect() {
    _charNotificationSub?.cancel();
    _charNotificationSub = null;
    _notifyCharacteristic = null;
    _connectedDevice = null;
    _streamBuffer.clear();
    _updateConnectionState(BluetoothConnectionState.disconnected);
  }

  void _updateConnectionState(BluetoothConnectionState state) {
    _lastKnownState = state;
    _connectionStateController.add(state);
  }

  /// Automatically attempts to reconnect with bounded exponential backoff.
  void _scheduleReconnect(BluetoothDevice device) {
    if (_isUserDisconnect) return;

    _reconnectAttempts++;
    if (_reconnectAttempts > 6) {
      debugPrint('BLE: Reconnection limit reached (6 attempts). Halting auto-reconnect.');
      return;
    }

    // Exponential backoff: 2s, 4s, 8s, 16s, max 30s
    final delaySeconds = (_reconnectAttempts * 2).clamp(2, 30);
    debugPrint(
      'BLE: Unexpected disconnect. Scheduling reconnect attempt #$_reconnectAttempts '
      'in ${delaySeconds}s...',
    );

    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: delaySeconds), () async {
      if (_isUserDisconnect || isConnected) return;
      debugPrint('BLE: Executing auto-reconnect attempt #$_reconnectAttempts...');
      await connect(device);
    });
  }

  // ── Batched Telemetry Upload ───────────────────────────────────────────────

  void _initBatchUploadTimer() {
    _uploadTimer?.cancel();
    _uploadTimer = Timer.periodic(const Duration(seconds: 5), (_) => flushUploadBatch());
  }

  /// Flushes buffered sensor samples to POST /api/v1/sensors/upload.
  Future<void> flushUploadBatch() async {
    if (_isUploading || _uploadBuffer.isEmpty) return;

    // Check if user is authenticated
    if (!await ApiClient.hasTokens()) {
      return;
    }

    _isUploading = true;

    // Take a snapshot batch (up to 100 samples)
    final int batchSize = _uploadBuffer.length > 100 ? 100 : _uploadBuffer.length;
    final List<Map<String, dynamic>> batch = _uploadBuffer.sublist(0, batchSize);

    try {
      final response = await ApiClient.post(
        '/api/v1/sensors/upload',
        body: {'packets': batch},
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        // Upload successful: remove uploaded items from buffer safely
        final removeCount = batchSize.clamp(0, _uploadBuffer.length);
        _uploadBuffer.removeRange(0, removeCount);
        debugPrint('BLE Upload: Successfully uploaded batch of $removeCount sensor packets');
      } else {
        debugPrint(
          'BLE Upload: Server responded with HTTP ${response.statusCode}. '
          'Retaining $batchSize packets in buffer for retry.',
        );
      }
    } catch (e) {
      debugPrint('BLE Upload: Network error during sensor batch upload: $e. Retrying next cycle.');
    } finally {
      _isUploading = false;
    }
  }

  // ── Disposal ───────────────────────────────────────────────────────────────

  void dispose() {
    _uploadTimer?.cancel();
    _reconnectTimer?.cancel();
    _connectionStateSub?.cancel();
    _charNotificationSub?.cancel();
    _scanSub?.cancel();
    _gaitStreamController.close();
    _connectionStateController.close();
    _scanResultsController.close();
  }
}
