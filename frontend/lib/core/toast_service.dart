import 'package:flutter/material.dart';
import 'app_colors.dart';

enum ToastType { success, error, info }

class ToastService {
  static void show(BuildContext context, String message, {ToastType type = ToastType.info}) {
    final scaffold = ScaffoldMessenger.of(context);
    scaffold.hideCurrentSnackBar();

    Color bg;
    Color border;
    Color text;
    IconData icon;

    switch (type) {
      case ToastType.success:
        bg = AppColors.tealTint;
        border = AppColors.tealBorder;
        text = AppColors.teal;
        icon = Icons.check_circle_rounded;
        break;
      case ToastType.error:
        bg = AppColors.redTint;
        border = AppColors.redBorder;
        text = AppColors.redText;
        icon = Icons.error_outline_rounded;
        break;
      case ToastType.info:
        bg = AppColors.navy;
        border = AppColors.navyDark;
        text = Colors.white;
        icon = Icons.info_outline_rounded;
        break;
    }

    scaffold.showSnackBar(
      SnackBar(
        elevation: 4,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: border),
        ),
        backgroundColor: bg,
        content: Row(
          children: [
            Icon(icon, color: text, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: text,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }
}
