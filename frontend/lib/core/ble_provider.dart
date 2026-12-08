import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'ble/ble_service.dart';
import 'ble/gait_metrics_calculator.dart';

/// ChangeNotifier bridging the low-level [BleService] to the Flutter UI tree.
/// Provides reactive updates for sensor connection status, live gait telemetry,
/// and peripheral discovery.
class BleProvider extends ChangeNotifier {
  final BleService _service = BleService();

  StreamSubscription<BluetoothConnectionState>? _stateSub;
  StreamSubscription<GaitSample>? _gaitSub;
  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<bool>? _isScanningSub;
  StreamSubscription<String?>? _errorSub;

  List<ScanResult> _scanResults = [];
  bool _isScanning = false;
  String? _lastError;
  final List<double> _liveGaitHistory = [];
  DateTime? _lastHistorySampleAt;

  BleProvider() {
    _initSubscriptions();
  }

  void _initSubscriptions() {
    _stateSub = _service.connectionStateStream.listen((state) {
      notifyListeners();
    });

    _gaitSub = _service.gaitStream.listen((sample) {
      final now = DateTime.now();
      if (_lastHistorySampleAt == null ||
          now.difference(_lastHistorySampleAt!).inMilliseconds >= 800) {
        _lastHistorySampleAt = now;
        _liveGaitHistory.add(double.parse(sample.gs.toStringAsFixed(2)));
        if (_liveGaitHistory.length > 7) {
          _liveGaitHistory.removeAt(0);
        }
      }
      notifyListeners();
    });

    _scanSub = _service.scanResultsStream.listen((results) {
      _scanResults = results;
      notifyListeners();
    });

    _isScanningSub = FlutterBluePlus.isScanning.listen((scanning) {
      _isScanning = scanning;
      notifyListeners();
    });

    _errorSub = _service.errorStream.listen((err) {
      _lastError = err;
      notifyListeners();
    });
  }

  // ── Getters ────────────────────────────────────────────────────────────────
  bool get isConnected => _service.isConnected;
  String get deviceName => _service.connectedDeviceName;
  String? get deviceId => _service.connectedDeviceId;
  int get batteryLevel => _service.batteryLevel;
  BluetoothConnectionState get connectionState => _service.connectionState;
  String? get lastError => _lastError ?? _service.lastError;

  bool get isScanning => _isScanning;
  List<ScanResult> get scanResults => _scanResults;

  // Live gait telemetry
  int get stepCount => _service.latestSample?.sc ?? _service.gaitCalculator.stepCount;
  double get postureAngle => _service.latestSample?.pa ?? 0.0;
  double get gaitSpeed => _service.latestSample?.gs ?? 0.0;
  double get strideLength =>
      _service.latestSample?.sl ?? _service.gaitCalculator.estimatedStrideLength;
  List<double> get liveGaitHistory => List.unmodifiable(_liveGaitHistory);

  // ── Actions ────────────────────────────────────────────────────────────────

  /// Start scanning for nearby BLE peripherals.
  Future<void> startScan({Duration timeout = const Duration(seconds: 15)}) async {
    _scanResults = [];
    notifyListeners();
    await _service.startScan(timeout: timeout);
  }

  /// Stop an active scan.
  Future<void> stopScan() async {
    await _service.stopScan();
  }

  /// Connect to a discovered [BluetoothDevice].
  Future<bool> connectToDevice(BluetoothDevice device) async {
    final success = await _service.connect(device);
    notifyListeners();
    return success;
  }

  /// Legacy helper for mock or string-based connection.
  void connectDevice(String name) {
    // If device is in scan results, connect to it
    for (final result in _scanResults) {
      if (result.device.platformName == name || result.advertisementData.advName == name) {
        connectToDevice(result.device);
        return;
      }
    }
    notifyListeners();
  }

  /// Disconnect from the current sensor.
  Future<void> disconnect() async {
    await _service.disconnect();
    notifyListeners();
  }

  /// Legacy toggle helper.
  void toggleConnection() {
    if (isConnected) {
      disconnect();
    } else {
      startScan();
    }
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _gaitSub?.cancel();
    _scanSub?.cancel();
    _isScanningSub?.cancel();
    _errorSub?.cancel();
    super.dispose();
  }
}
