import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sixam_mart/common/controllers/theme_controller.dart';

/// Shown while the app waits for a GPS fix good enough to prove the
/// specialist is at the store (Ali, CTG case 2026-12-04): instead of
/// rejecting on the first weak reading, it shows the live accuracy and
/// lets the fix improve up to the target.
class LocationAccuracyWaitDialog extends StatelessWidget {
  final ValueNotifier<double?> accuracy;
  final int targetMeters;
  final VoidCallback onCancel;

  const LocationAccuracyWaitDialog({
    super.key,
    required this.accuracy,
    required this.targetMeters,
    required this.onCancel,
  });

  static const Color _primaryGreen = Color(0xFF30913F);

  @override
  Widget build(BuildContext context) {
    final bool isDark = Get.isRegistered<ThemeController>() && Get.find<ThemeController>().darkTheme;
    final Color cardBg = isDark ? const Color(0xFF1C2028) : Colors.white;
    final Color darkText = isDark ? Colors.white : const Color(0xFF111B18);
    final Color subText = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);
    final Color warnColor = isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);

    return PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
          child: ValueListenableBuilder<double?>(
            valueListenable: accuracy,
            builder: (context, acc, _) {
              final bool good = acc != null && acc <= targetMeters;
              final Color accColor = acc == null ? subText : (good ? _primaryGreen : warnColor);
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.gps_fixed_rounded, size: 40, color: accColor),
                  const SizedBox(height: 12),
                  Text(
                    'improving_location_accuracy'.tr,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Tajawal', fontSize: 16, fontWeight: FontWeight.w700, color: darkText),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    acc == null
                        ? 'location_accuracy_searching'.tr
                        : 'location_accuracy_now'.trParams({'accuracy': acc.round().toString()}),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Tajawal', fontSize: 22, fontWeight: FontWeight.w800, color: accColor),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'location_accuracy_target'.trParams({'target': '$targetMeters'}),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Tajawal', fontSize: 13, color: subText),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'location_accuracy_tips'.tr,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Tajawal', fontSize: 12, color: subText, height: 1.5),
                  ),
                  const SizedBox(height: 14),
                  const LinearProgressIndicator(color: _primaryGreen, minHeight: 3),
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: onCancel,
                    child: Text('cancel'.tr, style: TextStyle(fontFamily: 'Tajawal', color: subText)),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
