import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/app_colors.dart';
import '../core/ble_provider.dart';
import '../core/toast_service.dart';

class BleModal extends StatefulWidget {
  const BleModal({super.key});

  @override
  State<BleModal> createState() => _BleModalState();
}

class _BleModalState extends State<BleModal> {
  bool _isConnecting = false;

  Future<void> _startScan(BleProvider ble) async {
    ToastService.show(context, 'Scanning for nearby BLE sensors...', type: ToastType.info);
    await ble.startScan();
    if (mounted && ble.lastError != null) {
      ToastService.show(context, ble.lastError!, type: ToastType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ble = Provider.of<BleProvider>(context);
    final scanResults = ble.scanResults;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(18.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.tealTint,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.bluetooth, color: AppColors.teal, size: 20),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'WT901BLECL IMU Sensor',
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                                style: TextStyle(
                                  color: AppColors.navy,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Pair & stream 9-axis motion telemetry',
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: () => Navigator.of(context).pop(),
                    borderRadius: BorderRadius.circular(20),
                    child: const Padding(
                      padding: EdgeInsets.all(6.0),
                      child: Icon(Icons.close_rounded, color: AppColors.textMuted, size: 20),
                    ),
                  ),
                ],
              ),
              const Divider(height: 20),

              // Current Status Card
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: ble.isConnected ? AppColors.tealTint : AppColors.greyCard,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: ble.isConnected ? AppColors.tealBorder : AppColors.borderLight,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      ble.isConnected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                      color: ble.isConnected ? AppColors.teal : AppColors.textMuted,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ble.isConnected ? ble.deviceName : 'No Sensor Connected',
                            style: const TextStyle(
                              color: AppColors.navy,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            ble.isConnected
                                ? 'Steps: ${ble.stepCount} • Angle: ${ble.postureAngle.toStringAsFixed(1)}° • ${ble.gaitSpeed.toStringAsFixed(2)} m/s'
                                : 'Scan to discover WT901BLECL hardware',
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (ble.isConnected)
                      TextButton(
                        onPressed: () async {
                          await ble.disconnect();
                          if (context.mounted) {
                            ToastService.show(context, 'Disconnected BLE sensor', type: ToastType.info);
                          }
                        },
                        child: const Text(
                          'Disconnect',
                          style: TextStyle(
                            color: AppColors.redText,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Scan Action Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Available BLE Devices',
                    style: TextStyle(color: AppColors.navy, fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  TextButton.icon(
                    onPressed: ble.isScanning ? null : () => _startScan(ble),
                    icon: ble.isScanning
                        ? const SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.teal),
                          )
                        : const Icon(Icons.refresh, size: 14, color: AppColors.teal),
                    label: Text(
                      ble.isScanning ? 'Scanning...' : 'Scan Devices',
                      style: const TextStyle(color: AppColors.teal, fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Device List
              if (scanResults.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                  decoration: BoxDecoration(
                    color: AppColors.greyBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.borderLight),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        ble.isScanning ? Icons.radar : Icons.bluetooth_searching,
                        color: AppColors.textMuted,
                        size: 32,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        ble.isScanning
                            ? 'Scanning for WitMotion WT901BLECL...'
                            : 'No BLE devices found yet.',
                        style: const TextStyle(
                          color: AppColors.navy,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Ensure device is powered on and within Bluetooth range.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.textMuted, fontSize: 10),
                      ),
                    ],
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: scanResults.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final result = scanResults[index];
                    final rawName = result.device.platformName.isNotEmpty
                        ? result.device.platformName
                        : result.advertisementData.advName;
                    final displayName = rawName.isNotEmpty ? rawName : 'Unknown Peripheral';
                    final isCurrent = ble.isConnected && ble.deviceId == result.device.remoteId.str;
                    final isWitMotion = displayName.toLowerCase().contains('wt') ||
                        displayName.toLowerCase().contains('wit');

                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? AppColors.tealTint.withValues(alpha: 0.5)
                            : (isWitMotion ? Colors.teal.withValues(alpha: 0.04) : Colors.white),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isCurrent
                              ? AppColors.tealBorder
                              : (isWitMotion ? AppColors.teal.withValues(alpha: 0.3) : AppColors.borderLight),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isWitMotion ? Icons.directions_walk_rounded : Icons.sensors,
                            color: AppColors.teal,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        displayName,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: AppColors.navy,
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    if (isWitMotion) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                        decoration: BoxDecoration(
                                          color: AppColors.tealTint,
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: const Text(
                                          'IMU',
                                          style: TextStyle(
                                            color: AppColors.teal,
                                            fontSize: 9,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                Text(
                                  'RSSI: ${result.rssi} dBm • ${result.device.remoteId.str}',
                                  style: const TextStyle(color: AppColors.textMuted, fontSize: 10),
                                ),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            onPressed: _isConnecting || isCurrent
                                ? null
                                : () async {
                                    setState(() => _isConnecting = true);
                                    final success = await ble.connectToDevice(result.device);
                                    if (!context.mounted) return;
                                    setState(() => _isConnecting = false);
                                    if (success) {
                                      ToastService.show(
                                        context,
                                        'Connected to $displayName',
                                        type: ToastType.success,
                                      );
                                      Navigator.of(context).pop();
                                    } else {
                                      ToastService.show(
                                        context,
                                        'Failed to connect to $displayName',
                                        type: ToastType.error,
                                      );
                                    }
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isCurrent ? Colors.white : AppColors.teal,
                              foregroundColor: isCurrent ? AppColors.teal : Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                                side: isCurrent ? const BorderSide(color: AppColors.tealBorder) : BorderSide.none,
                              ),
                            ),
                            child: Text(
                              isCurrent
                                  ? 'Connected'
                                  : (_isConnecting ? 'Connecting...' : 'Connect'),
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
