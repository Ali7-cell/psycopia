import 'package:flutter/material.dart';
import '../core/app_colors.dart';

enum StatusVariant {
  success,
  warning,
  alert,
  neutral,
  connected,
  disconnected,
  nearRecovery,
  onTrack,
  needsAttention,
}

class StatusBadge extends StatelessWidget {
  final StatusVariant variant;
  final String? label;
  final Widget? icon;

  const StatusBadge({
    super.key,
    this.variant = StatusVariant.neutral,
    this.label,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color border;
    Color text;
    String defaultText;

    switch (variant) {
      case StatusVariant.success:
      case StatusVariant.connected:
      case StatusVariant.nearRecovery:
        bg = AppColors.tealTint;
        border = AppColors.tealBorder;
        text = AppColors.teal;
        defaultText = variant == StatusVariant.connected
            ? 'Connected'
            : variant == StatusVariant.nearRecovery
                ? 'Near Recovery'
                : 'Completed';
        break;

      case StatusVariant.warning:
      case StatusVariant.onTrack:
        bg = AppColors.amberTint;
        border = AppColors.amberBorder;
        text = AppColors.amberText;
        defaultText = variant == StatusVariant.onTrack ? 'On Track' : 'Pending';
        break;

      case StatusVariant.alert:
      case StatusVariant.disconnected:
      case StatusVariant.needsAttention:
        bg = AppColors.redTint;
        border = AppColors.redBorder;
        text = AppColors.redText;
        defaultText = variant == StatusVariant.disconnected
            ? 'Disconnected'
            : variant == StatusVariant.needsAttention
                ? 'Needs Attention'
                : 'Alert';
        break;

      case StatusVariant.neutral:
        bg = Colors.grey.shade100;
        border = Colors.grey.shade300;
        text = Colors.grey.shade700;
        defaultText = 'Neutral';
        break;
    }

    final displayText = label ?? defaultText;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null)
            icon!
          else
            Container(
              width: 6,
              height: 6,
              margin: const EdgeInsets.only(right: 5),
              decoration: BoxDecoration(
                color: text,
                shape: BoxShape.circle,
              ),
            ),
          Text(
            displayText,
            style: TextStyle(
              color: text,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
